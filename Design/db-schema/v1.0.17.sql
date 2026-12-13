BEGIN;
-- All commands derive the current role from the database, including queued work.
CREATE OR REPLACE FUNCTION public.market_role(actor uuid) RETURNS text
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog AS $$
 SELECT a.account_role::text FROM public.account a
 WHERE a.uuid=actor AND a.archived_at IS NULL AND a.account_status='active'
 AND ((a.account_role='contributor' AND a.eligibility='verified') OR
   EXISTS (SELECT FROM public.staff_role_assignment s WHERE s.account_uuid=a.uuid
     AND s.assigned_role=a.account_role AND s.revoked_at IS NULL AND s.archived_at IS NULL))
$$;
REVOKE ALL ON FUNCTION public.market_role(uuid) FROM PUBLIC,anon,authenticated;

CREATE OR REPLACE FUNCTION public.market_action(actor uuid, op text, target uuid, data jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE
 role_name text;
 stamp timestamptz:=clock_timestamp();
 kind text:=data->>'type';
 subject uuid;
 ticket public.report%ROWTYPE;
 reason_text text:=nullif(trim(data->>'reason'),'');
 result_id uuid:=target;
BEGIN
 PERFORM pg_advisory_xact_lock(105004);
 role_name:=public.market_role(actor);
 IF role_name='contributor' AND op='inbox' THEN
   RETURN (SELECT jsonb_build_object('threads',coalesce(jsonb_agg(t ORDER BY t.uuid),'[]'),
       'unread',coalesce(sum(t.unread),0),'pending',coalesce(sum(t.pending),0))
    FROM (SELECT c.uuid,
      (SELECT count(*) FROM public.message m WHERE m.conversation_uuid=c.uuid
       AND m.created_by<>actor AND m.read_at IS NULL AND m.archived_at IS NULL) unread,
      (SELECT count(*) FROM public.exchange e WHERE e.conversation_uuid=c.uuid AND e.status='pending'
       AND e.archived_at IS NULL AND NOT EXISTS (SELECT FROM public.exchange_confirmation f
       WHERE f.exchange_uuid=e.uuid AND f.participant_uuid=actor AND f.archived_at IS NULL)) pending
      FROM public.conversation c WHERE actor IN(c.owner_uuid,c.participant_uuid) AND c.archived_at IS NULL) t);
 ELSIF role_name='contributor' AND op='replies' THEN
   IF NOT EXISTS(SELECT FROM public.request WHERE uuid=target AND owner_uuid=actor AND archived_at IS NULL)
   THEN RETURN NULL; END IF;
   RETURN (SELECT coalesce(jsonb_agg(jsonb_build_object('uuid',r.uuid,'offerUuid',r.offer_uuid,
     'available',coalesce(o.status='active' AND o.expires_at>stamp AND o.archived_at IS NULL
      AND o.removed_at IS NULL AND a.account_status='active' AND a.archived_at IS NULL AND k.is_active
      AND k.archived_at IS NULL,false)) ORDER BY r.uuid),'[]')
     FROM public.request_reply r LEFT JOIN public.offer o ON o.uuid=r.offer_uuid AND o.owner_uuid=r.responder_uuid
     LEFT JOIN public.account a ON a.uuid=r.responder_uuid LEFT JOIN public.category k ON k.uuid=o.category_uuid
     WHERE r.request_uuid=target AND r.status='linked' AND r.archived_at IS NULL);
 ELSIF role_name='contributor' AND op IN ('block','unblock') THEN
   IF actor=target OR NOT EXISTS(SELECT FROM public.account WHERE uuid=target AND archived_at IS NULL
     AND account_role='contributor') THEN RETURN NULL; END IF;
   IF op='block' THEN
     INSERT INTO public.account_block(uuid,blocker_uuid,blocked_uuid,created_by)
       VALUES(gen_random_uuid(),actor,target,actor) ON CONFLICT DO NOTHING;
     UPDATE public.exchange e SET status='cancelled',cancelled_at=stamp,cancel_reason='blocked',updated_at=stamp
       FROM public.conversation c WHERE e.conversation_uuid=c.uuid AND e.status='pending'
       AND actor IN(c.owner_uuid,c.participant_uuid) AND target IN(c.owner_uuid,c.participant_uuid);
   ELSE
     UPDATE public.account_block SET archived_at=stamp,updated_at=stamp
       WHERE blocker_uuid=actor AND blocked_uuid=target AND archived_at IS NULL;
   END IF;
 ELSIF role_name='contributor' AND op='report' THEN
   IF reason_text IS NULL OR NOT (CASE kind
     WHEN 'account' THEN EXISTS(SELECT FROM public.account WHERE uuid=target AND uuid<>actor AND archived_at IS NULL)
     WHEN 'message' THEN EXISTS(SELECT FROM public.message m JOIN public.conversation c ON c.uuid=m.conversation_uuid
       WHERE m.uuid=target AND m.created_by<>actor AND actor IN(c.owner_uuid,c.participant_uuid) AND m.archived_at IS NULL)
     WHEN 'offer' THEN EXISTS(SELECT FROM public.offer WHERE uuid=target AND owner_uuid<>actor AND archived_at IS NULL)
     WHEN 'request' THEN EXISTS(SELECT FROM public.request WHERE uuid=target AND owner_uuid<>actor AND archived_at IS NULL)
     WHEN 'request_reply' THEN EXISTS(SELECT FROM public.request_reply r JOIN public.request q ON q.uuid=r.request_uuid
       WHERE r.uuid=target AND q.owner_uuid=actor AND r.archived_at IS NULL)
     WHEN 'review' THEN EXISTS(SELECT FROM public.review WHERE uuid=target AND reviewer_uuid<>actor AND archived_at IS NULL AND published_at<=stamp)
     WHEN 'photo' THEN EXISTS(SELECT FROM public.photo p JOIN public.offer o ON o.uuid=p.offer_uuid
       WHERE p.uuid=target AND o.owner_uuid<>actor AND p.archived_at IS NULL)
     ELSE false END) THEN RETURN NULL; END IF;
   result_id:=(data->>'uuid')::uuid;
   INSERT INTO public.report(uuid,reporter_uuid,target_type,target_uuid,reason_code,details,created_by)
    VALUES(result_id,actor,kind::public.content_type,target,reason_text::public.report_reason,data->>'details',actor)
    ON CONFLICT DO NOTHING;
   IF NOT EXISTS(SELECT FROM public.report WHERE uuid=result_id AND reporter_uuid=actor AND target_uuid=target
     AND target_type::text=kind AND reason_code::text=reason_text AND details IS NOT DISTINCT FROM (data->>'details'))
   THEN RETURN NULL; END IF;
 ELSIF role_name='moderator' AND op IN ('claim','evidence','dismiss','remove','suspend','reinstate') THEN
   IF op='reinstate' THEN
     subject:=target; kind:='account';
   ELSE
     SELECT * INTO ticket FROM public.report WHERE uuid=target AND archived_at IS NULL FOR UPDATE;
     IF NOT FOUND OR ticket.status<>'open' THEN RETURN NULL; END IF;
     IF op='claim' AND (ticket.assigned_to IS NULL OR ticket.assigned_to=actor
        OR public.market_role(ticket.assigned_to) IS DISTINCT FROM 'moderator') THEN
       UPDATE public.report SET assigned_to=actor,updated_at=stamp WHERE uuid=target;
       RETURN jsonb_build_object('uuid',target);
     END IF;
     IF ticket.assigned_to IS DISTINCT FROM actor THEN RETURN NULL; END IF;
     subject:=ticket.target_uuid; kind:=ticket.target_type::text;
     IF op='evidence' AND kind='message' THEN
       RETURN (SELECT jsonb_build_object('uuid',uuid,'body',body) FROM public.message WHERE uuid=subject);
     END IF;
   END IF;
   IF reason_text IS NULL THEN RETURN NULL; END IF;
   IF op IN ('suspend','reinstate') AND kind='account' THEN
     UPDATE public.account SET account_status=(CASE WHEN op='suspend' THEN 'suspended' ELSE 'active' END)::public.account_status,
       suspended_at=CASE WHEN op='suspend' THEN stamp END,updated_at=stamp
       WHERE uuid=subject AND account_role='contributor' AND archived_at IS NULL AND (account_status='active')=(op='suspend');
     IF NOT FOUND THEN RETURN NULL; END IF;
     IF op='suspend' THEN
       UPDATE public.exchange e SET status='cancelled',cancelled_at=stamp,cancel_reason='suspended',updated_at=stamp
       FROM public.conversation c WHERE e.conversation_uuid=c.uuid AND e.status='pending'
       AND subject IN(c.owner_uuid,c.participant_uuid);
     END IF;
   ELSIF op='remove' AND kind IN ('offer','request','request_reply','message','review','photo') THEN
     IF kind IN ('offer','request','request_reply') THEN
       EXECUTE format('UPDATE public.%I SET status=''removed'',removed_at=$1,removed_by=$2,updated_at=greatest(updated_at+interval ''1 microsecond'',$1) WHERE uuid=$3 AND archived_at IS NULL',kind)
         USING stamp,actor,subject;
     ELSE
       EXECUTE format('UPDATE public.%I SET archived_at=$1,updated_at=$1 WHERE uuid=$2 AND archived_at IS NULL',kind)
         USING stamp,subject;
     END IF;
     IF kind='offer' THEN
       UPDATE public.exchange SET status='cancelled',cancelled_at=stamp,cancel_reason='removed',updated_at=stamp
        WHERE offer_uuid=subject AND status='pending';
     END IF;
   ELSIF op<>'dismiss' THEN RETURN NULL;
   END IF;
   INSERT INTO public.moderation_action(uuid,report_uuid,action_type,target_type,target_uuid,moderator_uuid,reason,created_by)
    VALUES(gen_random_uuid(),ticket.uuid,(CASE WHEN op='dismiss' THEN 'dismiss_report' ELSE op||'_'||kind END)::public.moderation_action_type,
      kind::public.content_type,subject,actor,reason_text,actor);
   UPDATE public.report SET status=(CASE WHEN op='dismiss' THEN 'dismissed' ELSE 'action_taken' END)::public.report_status,
     resolved_by=actor,resolved_at=stamp,resolution_note=reason_text,updated_at=stamp WHERE uuid=ticket.uuid;
 ELSE RETURN NULL;
 END IF;
 RETURN jsonb_build_object('uuid',result_id);
EXCEPTION WHEN invalid_text_representation OR unique_violation OR check_violation OR not_null_violation THEN RETURN NULL;
END;
$$;
REVOKE ALL ON FUNCTION public.market_action(uuid,text,uuid,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.market_action(uuid,text,uuid,jsonb) TO service_role;
COMMIT;
