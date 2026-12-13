BEGIN;
CREATE SCHEMA IF NOT EXISTS marketplace_internal;
REVOKE ALL ON SCHEMA marketplace_internal FROM PUBLIC,anon,authenticated;
CREATE TABLE marketplace_internal.receipts (
 actor uuid NOT NULL, command_id uuid NOT NULL, resource text NOT NULL, target uuid NOT NULL,
 version_at timestamptz NOT NULL, fingerprint text NOT NULL, result jsonb NOT NULL,
 PRIMARY KEY(actor,command_id)
);
CREATE INDEX receipts_target ON marketplace_internal.receipts(actor,resource,target,version_at DESC);
CREATE OR REPLACE FUNCTION public.push_market_commands(actor_id uuid, resource_name text, commands jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE
 cmd jsonb; ref uuid; dest uuid; op text; payload jsonb; stamp timestamptz;
 last_result marketplace_internal.receipts%ROWTYPE;
 output jsonb; parent_name text; present boolean;
 accepted jsonb:='[]'; older jsonb:='[]'; orphans jsonb:='[]'; conflicts jsonb:='[]';
 role_name text; actual uuid;
BEGIN
 IF jsonb_array_length(commands) NOT BETWEEN 1 AND 100 THEN RETURN NULL; END IF;
 PERFORM pg_advisory_xact_lock(105004);
 role_name:=public.market_role(actor_id);
 IF role_name IS NULL THEN RETURN NULL; END IF;
 FOR cmd IN SELECT value FROM jsonb_array_elements(commands) LOOP
   ref:=(cmd->>'uuid')::uuid; dest:=(cmd->>'target')::uuid; op:=cmd->>'action';
   payload:=cmd->'data'; stamp:=(cmd->>'updated_at')::timestamptz;
   output:=NULL; parent_name:=NULL; actual:=NULL;
   SELECT * INTO last_result FROM marketplace_internal.receipts WHERE actor=actor_id AND command_id=ref;
   IF FOUND THEN
     IF last_result.fingerprint=md5(cmd::text) AND last_result.resource=resource_name THEN
       older:=older||jsonb_build_array(last_result.result);
     ELSE conflicts:=conflicts||jsonb_build_array(ref); END IF;
     CONTINUE;
   END IF;
   SELECT * INTO last_result FROM marketplace_internal.receipts WHERE actor=actor_id AND resource=resource_name AND target=dest
     ORDER BY version_at DESC LIMIT 1;
   IF FOUND AND last_result.version_at>=stamp AND op IN ('consent','area','category','role','expiry','block','unblock','profile') THEN
     older:=older||jsonb_build_array(last_result.result); CONTINUE;
   END IF;
   parent_name:=CASE op WHEN 'send' THEN 'conversation' WHEN 'open' THEN 'conversation'
      WHEN 'confirm' THEN 'exchange' WHEN 'cancel' THEN 'exchange' WHEN 'review' THEN 'exchange'
      WHEN 'read' THEN 'message' WHEN 'accept' THEN 'policy' WHEN 'reply' THEN 'request'
      WHEN 'conversation' THEN 'offer' WHEN 'block' THEN 'account' WHEN 'unblock' THEN 'account'
      WHEN 'consent' THEN 'policy' END;
   IF parent_name IS NOT NULL THEN
     EXECUTE format('SELECT EXISTS(SELECT FROM public.%I WHERE uuid=$1)',parent_name) INTO present USING dest;
     IF NOT present THEN
       orphans:=orphans||jsonb_build_array(jsonb_build_object('uuid',ref,'missingParents',
         jsonb_build_array(jsonb_build_object('table',parent_name,'uuid',dest))));
       CONTINUE;
     END IF;
   END IF;
   IF op IN ('category','role','expiry','support','publish','backup','deletion','process') THEN
     output:=public.pilot_action(actor_id,op,dest,payload);
   ELSIF op IN ('block','unblock','report','claim','dismiss','remove','suspend','reinstate') THEN
     output:=public.market_action(actor_id,op,dest,payload);
   ELSIF op='area' AND role_name='administrator' THEN
     INSERT INTO public.pilot_area(uuid,name,is_active,created_by,updated_at)
      VALUES(dest,payload->>'name',(payload->>'active')::boolean,actor_id,stamp)
      ON CONFLICT(uuid) DO UPDATE SET name=excluded.name,is_active=excluded.is_active,updated_at=stamp
      WHERE pilot_area.archived_at IS NULL AND pilot_area.updated_at<stamp RETURNING uuid INTO actual;
   ELSIF role_name='contributor' THEN
     CASE op
      WHEN 'accept' THEN IF public.accept_marketplace_policy(actor_id,dest) THEN actual:=dest; END IF;
      WHEN 'conversation' THEN actual:=public.open_marketplace_conversation(actor_id,dest);
      WHEN 'send' THEN actual:=public.send_marketplace_message(actor_id,dest,ref,payload->>'body');
      WHEN 'read' THEN IF public.mark_marketplace_message_read(actor_id,dest) IS NOT NULL THEN actual:=dest; END IF;
      WHEN 'open','confirm','cancel' THEN output:=public.act_on_marketplace_exchange(actor_id,dest,op,ref);
      WHEN 'review' THEN actual:=public.submit_marketplace_review(actor_id,dest,(payload->>'rating')::smallint,payload->>'body');
      WHEN 'reply' THEN
        IF NOT EXISTS(SELECT FROM public.offer WHERE uuid=(payload->>'offerUuid')::uuid) THEN
          orphans:=orphans||jsonb_build_array(jsonb_build_object('uuid',ref,'missingParents',
            jsonb_build_array(jsonb_build_object('table','offer','uuid',payload->>'offerUuid')))); CONTINUE;
        END IF;
        actual:=public.link_marketplace_offer(actor_id,dest,(payload->>'offerUuid')::uuid);
      WHEN 'profile' THEN
        UPDATE public.account SET display_name=trim(payload->>'name'),updated_at=stamp
        WHERE uuid=actor_id AND uuid=dest AND updated_at<stamp RETURNING uuid INTO actual;
      WHEN 'consent' THEN
        INSERT INTO public.consent(uuid,account_uuid,purpose,granted,granted_at,revoked_at,policy_uuid,notice_version,created_by,updated_at)
        SELECT ref,actor_id,payload->>'purpose',(payload->>'active')::boolean,
          CASE WHEN (payload->>'active')::boolean THEN now() END,CASE WHEN NOT (payload->>'active')::boolean THEN now() END,
          uuid,version,actor_id,stamp FROM public.policy WHERE uuid=dest AND policy_type='privacy_notice'
          AND archived_at IS NULL AND published_at<=now() AND (effective_at IS NULL OR effective_at<=now())
        ON CONFLICT(account_uuid,purpose) WHERE archived_at IS NULL DO UPDATE SET granted=excluded.granted,
          granted_at=excluded.granted_at,revoked_at=excluded.revoked_at,policy_uuid=excluded.policy_uuid,
          notice_version=excluded.notice_version,updated_at=stamp WHERE consent.updated_at<stamp RETURNING uuid INTO actual;
      ELSE RETURN NULL;
     END CASE;
   END IF;
   IF actual IS NOT NULL THEN output:=jsonb_build_object('uuid',actual); END IF;
   IF output IS NULL THEN
     RAISE EXCEPTION 'denied' USING ERRCODE='42501';
   END IF;
   output:=output||jsonb_build_object('commandUuid',ref,'updated_at',stamp);
   INSERT INTO marketplace_internal.receipts VALUES(actor_id,ref,resource_name,dest,stamp,md5(cmd::text),output);
   accepted:=accepted||jsonb_build_array(output);
 END LOOP;
 RETURN jsonb_build_object('table',resource_name,'accepted',accepted,'older',older,'orphans',orphans,'conflicts',conflicts);
EXCEPTION WHEN insufficient_privilege OR unique_violation OR invalid_text_representation OR check_violation THEN RETURN NULL;
END;
$$;
REVOKE ALL ON FUNCTION public.push_market_commands(uuid,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.push_market_commands(uuid,text,jsonb) TO service_role;
COMMIT;
