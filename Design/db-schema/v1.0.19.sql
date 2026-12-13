BEGIN;
CREATE OR REPLACE FUNCTION public.pilot_pull(actor uuid, resource text, changed timestamptz, skip_rows int, take_rows int)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE
 access_role text:=public.market_role(actor);
 predicate text:='true';
 projection text:='to_jsonb(t)-''id''';
 answer jsonb;
BEGIN
 IF skip_rows<0 OR take_rows NOT BETWEEN 1 AND 100 OR resource NOT IN
 ('account','credential','consent','policy','policy_acceptance','pilot_area','staff_role_assignment',
 'category','setting','backup_run','account_deletion_request','photo','offer','request','request_reply',
 'conversation','message','exchange','exchange_confirmation','review','report','moderation_action','account_block')
 THEN RETURN NULL; END IF;
 IF access_role='system_administrator' THEN
   -- Operational metadata only. Reported text requires an assigned case.
   IF resource='message' THEN projection:=projection||'-''body'''; END IF;
   IF resource='credential' THEN projection:=projection||'-''provider_subject''-''email'''; END IF;
 ELSIF access_role='moderator' AND resource IN ('report','moderation_action') THEN
   IF resource='moderation_action' THEN predicate:='t.moderator_uuid=$1'; END IF;
 ELSIF access_role='administrator' AND resource IN ('category','policy','pilot_area','setting') THEN NULL;
 ELSIF access_role='administrator' AND resource='account_deletion_request' THEN
   predicate:='t.assigned_to=$1 AND EXISTS(SELECT FROM public.setting WHERE feature=''privacy'' AND name=''support_owner'' AND value=$1::text AND archived_at IS NULL)';
 ELSIF access_role='contributor' THEN
   CASE resource
    WHEN 'category','pilot_area' THEN NULL;
    WHEN 'policy' THEN predicate:='t.published_at<=now() AND (t.effective_at IS NULL OR t.effective_at<=now())';
    WHEN 'photo' THEN predicate:='EXISTS(SELECT FROM public.offer WHERE uuid=t.offer_uuid AND owner_uuid=$1)';
    WHEN 'review' THEN predicate:='t.reviewer_uuid=$1 OR (t.subject_uuid=$1 AND t.published_at<=now())';
    WHEN 'consent','account_deletion_request','policy_acceptance' THEN
      predicate:='t.account_uuid=$1'; projection:=projection||'-''resolution_note''-''assigned_to''-''processed_by''-''verified_by''';
    WHEN 'account_block' THEN predicate:='t.blocker_uuid=$1';
    WHEN 'request_reply' THEN predicate:='t.responder_uuid=$1 OR EXISTS(SELECT FROM public.request WHERE uuid=t.request_uuid AND owner_uuid=$1)';
    WHEN 'account' THEN predicate:='t.uuid=$1';
    ELSE RETURN NULL;
   END CASE;
 ELSE RETURN NULL;
 END IF;
 EXECUTE format('WITH scoped AS MATERIALIZED (
 SELECT %s AS item,t.updated_at,t.uuid FROM public.%I t WHERE (%s) AND ($2 IS NULL OR t.updated_at>$2)),
 page AS (SELECT * FROM scoped ORDER BY updated_at,uuid OFFSET $3 LIMIT $4)
 SELECT jsonb_build_object(''items'',coalesce((SELECT jsonb_agg(item ORDER BY updated_at,uuid) FROM page),''[]''::jsonb),
 ''total'',(SELECT count(*) FROM scoped))',projection,resource,predicate)
 INTO answer USING actor,changed,skip_rows,take_rows;
 RETURN answer;
END;
$$;
REVOKE ALL ON FUNCTION public.pilot_pull(uuid,text,timestamptz,int,int) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.pilot_pull(uuid,text,timestamptz,int,int) TO service_role;
COMMIT;
