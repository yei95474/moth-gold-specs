-- First pilot only. Supply approved values with SET LOCAL inside the transaction.
-- No default area, category, lifetime, staff assignment or policy publication.
BEGIN;
SET LOCAL lock_timeout = '5s';
-- INSERT APPROVED INPUT HERE
DO $setup$
DECLARE
  pilot text:=nullif(btrim(current_setting('sabai.pilot',true)),'');
  categories jsonb:=current_setting('sabai.categories',true)::jsonb;
  days integer:=current_setting('sabai.days',true)::integer;
  rule text:=nullif(btrim(current_setting('sabai.eligibility',true)),'');
BEGIN
  IF pilot IS NULL OR rule IS NULL OR days IS NULL OR days NOT BETWEEN 1 AND 3650
    OR categories IS NULL OR jsonb_typeof(categories)<>'array' OR jsonb_array_length(categories)=0
  THEN RAISE EXCEPTION 'Supply the approved pilot, eligibility rule, categories and expiry'; END IF;
  IF EXISTS(SELECT FROM jsonb_array_elements(categories) v WHERE jsonb_typeof(v)<>'string')
    OR (SELECT count(DISTINCT lower(nullif(btrim(value),''))) FROM jsonb_array_elements_text(categories))<>jsonb_array_length(categories)
  THEN RAISE EXCEPTION 'Category names must be unique, nonblank strings'; END IF;

  PERFORM pg_advisory_xact_lock(105004);
  IF EXISTS (SELECT FROM public.pilot_area WHERE archived_at IS NULL AND (name<>pilot OR NOT is_active))
    OR EXISTS (SELECT FROM public.category WHERE archived_at IS NULL AND
      (NOT is_active OR name NOT IN (SELECT btrim(value) FROM jsonb_array_elements_text(categories))))
    OR EXISTS (SELECT FROM public.setting WHERE archived_at IS NULL AND feature='marketplace' AND
      ((name='listing_expiry_days' AND value<>days::text) OR (name='pilot_eligibility' AND value<>rule)))
  THEN RAISE EXCEPTION 'Existing pilot configuration differs. Review before modifying it.'; END IF;

  INSERT INTO public.pilot_area(uuid,name,is_active) VALUES(gen_random_uuid(),pilot,true)
    ON CONFLICT(name) WHERE archived_at IS NULL DO NOTHING;
  INSERT INTO public.category(uuid,name,rank,is_active)
    SELECT gen_random_uuid(),btrim(value),ordinality::integer,true
    FROM jsonb_array_elements_text(categories) WITH ORDINALITY
    ON CONFLICT(name) WHERE archived_at IS NULL DO NOTHING;
  INSERT INTO public.setting(uuid,feature,name,value) VALUES
    (gen_random_uuid(),'marketplace','listing_expiry_days',days::text),
    (gen_random_uuid(),'marketplace','pilot_eligibility',rule)
    ON CONFLICT(feature,name) WHERE archived_at IS NULL DO NOTHING;
END $setup$;
COMMIT;
