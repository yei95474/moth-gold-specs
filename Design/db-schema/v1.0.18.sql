BEGIN;
CREATE OR REPLACE FUNCTION public.pilot_action(actor uuid, op text, target uuid, data jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE
 role_name text;
 stamp timestamptz:=clock_timestamp();
 new_role text:=data->>'role';
 owner_id uuid;
 person uuid;
 job public.account_deletion_request%ROWTYPE;
 state text:=data->>'status';
BEGIN
 PERFORM pg_advisory_xact_lock(105004);
 role_name:=public.market_role(actor);
 IF role_name='administrator' AND op='category' THEN
   INSERT INTO public.category(uuid,name,is_active,created_by)
    VALUES(target,trim(data->>'name'),(data->>'active')::boolean,actor)
    ON CONFLICT(uuid) DO UPDATE SET name=excluded.name,is_active=excluded.is_active,updated_at=stamp
    WHERE category.archived_at IS NULL;
   IF NOT FOUND THEN RETURN NULL; END IF;
 ELSIF role_name='administrator' AND op='expiry' AND (data->>'days')::int BETWEEN 1 AND 3650 THEN
   INSERT INTO public.setting(uuid,feature,name,value,updated_by,created_by)
   VALUES(gen_random_uuid(),'marketplace','listing_expiry_days',data->>'days',actor,actor)
   ON CONFLICT(feature,name) WHERE archived_at IS NULL DO UPDATE SET value=excluded.value,updated_by=actor,updated_at=stamp
   RETURNING uuid INTO target;
 ELSIF role_name='administrator' AND op='publish' THEN
   INSERT INTO public.policy(uuid,policy_type,title,body,version,published_at,effective_at,published_by,created_by)
   VALUES(target,(data->>'type')::public.policy_type,data->>'title',data->>'body',data->>'version',stamp,stamp,actor,actor);
 ELSIF role_name='system_administrator' AND op='role' AND target<>actor
    AND new_role IN ('contributor','moderator','administrator','system_administrator') THEN
   UPDATE public.account SET account_role=new_role::public.account_role,updated_at=stamp
    WHERE uuid=target AND account_status='active' AND archived_at IS NULL AND eligibility='verified';
   IF NOT FOUND THEN RETURN NULL; END IF;
   UPDATE public.staff_role_assignment SET revoked_at=stamp,updated_at=stamp
     WHERE account_uuid=target AND revoked_at IS NULL AND archived_at IS NULL AND assigned_role::text<>new_role;
   IF new_role<>'contributor' THEN
     INSERT INTO public.staff_role_assignment(uuid,account_uuid,assigned_role,assigned_by,created_by)
     VALUES(gen_random_uuid(),target,new_role::public.account_role,actor,actor) ON CONFLICT DO NOTHING;
   END IF;
 ELSIF role_name='system_administrator' AND op='support' AND public.market_role(target)='administrator' THEN
   INSERT INTO public.setting(uuid,feature,name,value,updated_by,created_by)
    VALUES(gen_random_uuid(),'privacy','support_owner',target::text,actor,actor)
    ON CONFLICT(feature,name) WHERE archived_at IS NULL DO UPDATE SET value=excluded.value,updated_at=stamp,updated_by=actor;
   UPDATE public.account_deletion_request SET assigned_to=target,updated_at=stamp WHERE status IN ('pending','verified','processing');
 ELSIF role_name='system_administrator' AND op='backup' AND state IN ('scheduled','running','failed','succeeded') THEN
   IF state='scheduled' THEN
     INSERT INTO public.backup_run(uuid,scheduled_at,scope,created_by) VALUES(target,(data->>'scheduledAt')::timestamptz,'records and photos',actor);
   ELSIF state='running' THEN
     UPDATE public.backup_run SET status='running',started_at=stamp,updated_at=stamp WHERE uuid=target AND status='scheduled';
   ELSE
     IF state='succeeded' AND (nullif(trim(data->>'reference'),'') IS NULL
        OR coalesce((data->>'records')::int,0)<1 OR coalesce((data->>'photos')::int,0)<1) THEN RETURN NULL; END IF;
     UPDATE public.backup_run SET status=state::public.backup_status,finished_at=stamp,updated_at=stamp,
       storage_ref=data->>'reference',records_checked=(data->>'records')::int,photos_checked=(data->>'photos')::int,
       verified_by=actor,verified_at=stamp,notes=data->>'notes' WHERE uuid=target AND status='running';
   END IF;
   IF NOT FOUND THEN RETURN NULL; END IF;
 ELSIF op IN ('deletion','process') THEN
   SELECT value::uuid INTO owner_id FROM public.setting WHERE feature='privacy' AND name='support_owner' AND archived_at IS NULL;
   IF op='deletion' AND EXISTS(SELECT FROM public.account WHERE uuid=actor AND account_role='contributor' AND archived_at IS NULL) THEN
     SELECT uuid INTO person FROM public.account_deletion_request WHERE account_uuid=actor AND status IN ('pending','verified','processing') AND archived_at IS NULL;
     IF FOUND THEN RETURN jsonb_build_object('uuid',person); END IF;
     INSERT INTO public.account_deletion_request(uuid,account_uuid,source,assigned_to,reason,created_by)
      VALUES(target,actor,(data->>'source')::public.deletion_request_source,owner_id,data->>'reason',actor);
   ELSIF role_name='administrator' AND owner_id=actor AND op='process' THEN
     SELECT * INTO job FROM public.account_deletion_request WHERE uuid=target AND assigned_to=actor AND archived_at IS NULL FOR UPDATE;
     IF NOT FOUND OR nullif(trim(data->>'note'),'') IS NULL THEN RETURN NULL; END IF;
     person:=job.account_uuid;
     IF state='verified' AND job.status='pending' THEN
       UPDATE public.account_deletion_request SET verified_by=actor,verified_at=stamp WHERE uuid=target;
     ELSIF state='processing' AND job.status='verified' AND (data->>'retentionUntil')::timestamptz>=stamp THEN
       UPDATE public.account_deletion_request SET retention_until=(data->>'retentionUntil')::timestamptz WHERE uuid=target;
     ELSIF state='completed' AND job.status='processing' THEN
       UPDATE public.account SET display_name='Deleted member',archived_at=stamp,updated_at=stamp,pilot_area_uuid=NULL
       WHERE uuid=person AND archived_at IS NULL AND account_role='contributor';
       IF NOT FOUND THEN RETURN NULL; END IF;
       UPDATE public.credential SET email=NULL,archived_at=stamp,updated_at=stamp WHERE account_uuid=person AND archived_at IS NULL;
       UPDATE public.consent SET granted=false,revoked_at=stamp,archived_at=stamp,updated_at=stamp WHERE account_uuid=person AND archived_at IS NULL;
       UPDATE public.photo SET archived_at=stamp,updated_at=stamp WHERE offer_uuid IN (SELECT uuid FROM public.offer WHERE owner_uuid=person) AND archived_at IS NULL;
       UPDATE public.offer SET archived_at=stamp,updated_at=greatest(stamp,updated_at+interval '1 microsecond') WHERE owner_uuid=person AND archived_at IS NULL;
       UPDATE public.request SET archived_at=stamp,updated_at=greatest(stamp,updated_at+interval '1 microsecond') WHERE owner_uuid=person AND archived_at IS NULL;
       UPDATE public.exchange e SET status='cancelled',cancelled_at=stamp,cancel_reason='deleted',updated_at=stamp
        FROM public.conversation c WHERE e.conversation_uuid=c.uuid AND e.status='pending' AND person IN(c.owner_uuid,c.participant_uuid);
     ELSIF state='rejected' AND job.status IN ('pending','verified') THEN NULL;
     ELSE RETURN NULL;
     END IF;
     UPDATE public.account_deletion_request SET status=state::public.deletion_request_status,updated_at=stamp,
       resolution_note=data->>'note',processed_by=actor,processed_at=stamp WHERE uuid=target;
   ELSE RETURN NULL; END IF;
 ELSE RETURN NULL;
 END IF;
 RETURN jsonb_build_object('uuid',target);
EXCEPTION WHEN invalid_text_representation OR unique_violation OR check_violation OR not_null_violation THEN RETURN NULL;
END;
$$;
REVOKE ALL ON FUNCTION public.pilot_action(uuid,text,uuid,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.pilot_action(uuid,text,uuid,jsonb) TO service_role;
COMMIT;
