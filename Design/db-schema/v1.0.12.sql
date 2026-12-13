BEGIN;

CREATE OR REPLACE FUNCTION public.pull_exchange_records(
  actor_uuid uuid, record_table text, changed_since timestamptz,
  row_offset integer, row_limit integer
) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog
AS $$
DECLARE
  projection text;
  links text;
  result jsonb;
BEGIN
  IF row_offset NOT BETWEEN 0 AND 5000 OR row_limit NOT BETWEEN 1 AND 100
    OR NOT EXISTS (
      SELECT 1 FROM public.account
      WHERE uuid = actor_uuid AND account_role = 'contributor'
        AND account_status = 'active' AND eligibility = 'verified' AND archived_at IS NULL
    )
  THEN
    RETURN NULL;
  END IF;

  CASE record_table
    WHEN 'message' THEN
      projection := 'r.uuid, r.conversation_uuid, r.body, r.created_by, r.read_at, r.edited_at';
      links := 'JOIN public.conversation c ON c.uuid = r.conversation_uuid';
    WHEN 'exchange' THEN
      projection := 'r.uuid, r.conversation_uuid, r.offer_uuid, r.offer_kind, r.status, r.opened_at, r.completed_at, r.cancelled_at, r.cancel_reason';
      links := 'JOIN public.conversation c ON c.uuid = r.conversation_uuid';
    WHEN 'exchange_confirmation' THEN
      projection := 'r.uuid, r.exchange_uuid, r.participant_uuid, r.confirmed_at';
      links := 'JOIN public.exchange e ON e.uuid = r.exchange_uuid JOIN public.conversation c ON c.uuid = e.conversation_uuid';
    ELSE
      RETURN NULL;
  END CASE;

  EXECUTE format(
    'WITH scoped AS MATERIALIZED (
       SELECT %s, r.created_at, r.updated_at, r.archived_at
       FROM public.%I r %s
       WHERE $1 IN (c.owner_uuid, c.participant_uuid)
         AND ($2 IS NULL OR r.updated_at > $2)
     ), page AS (
       SELECT * FROM scoped ORDER BY updated_at, uuid OFFSET $3 LIMIT $4
     )
     SELECT jsonb_build_object(
       ''items'', COALESCE((SELECT jsonb_agg(page ORDER BY updated_at, uuid) FROM page), ''[]''::jsonb),
       ''total'', (SELECT count(*) FROM scoped)
     )', projection, record_table, links
  ) INTO result USING actor_uuid, changed_since, row_offset, row_limit;
  RETURN result;
END;
$$;

REVOKE ALL ON FUNCTION public.pull_exchange_records(uuid, text, timestamptz, integer, integer)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.pull_exchange_records(uuid, text, timestamptz, integer, integer)
  TO service_role;
COMMIT;
