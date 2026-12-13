BEGIN;
-- Share the safety lock with block, suspension, removal and deletion.
-- Ordinary marketplace writes still run concurrently with each other.
DO $migration$
DECLARE fn regprocedure; ddl text;
BEGIN
 FOREACH fn IN ARRAY ARRAY[
  'public.act_on_marketplace_exchange(uuid,uuid,text,uuid)'::regprocedure,
  'public.open_marketplace_conversation(uuid,uuid)'::regprocedure,
  'public.send_marketplace_message(uuid,uuid,uuid,text)'::regprocedure,
  'public.link_marketplace_offer(uuid,uuid,uuid)'::regprocedure,
  'public.sync_owned_listing_changes(text,uuid,jsonb)'::regprocedure
 ] LOOP
  ddl:=replace(pg_get_functiondef(fn),chr(13),'');
  IF position('pg_advisory_xact_lock_shared' in ddl)=0 THEN
    IF position(E'BEGIN\n' in ddl)=0 THEN RAISE EXCEPTION 'Unexpected function %',fn; END IF;
    EXECUTE replace(ddl,E'BEGIN\n',E'BEGIN\n  PERFORM pg_advisory_xact_lock_shared(105004);\n');
  END IF;
 END LOOP;
END $migration$;
COMMIT;
