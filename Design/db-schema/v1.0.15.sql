BEGIN;

CREATE OR REPLACE FUNCTION public.mark_marketplace_message_read(actor_uuid uuid, message_uuid uuid)
RETURNS timestamptz
LANGUAGE sql SECURITY DEFINER SET search_path = pg_catalog
AS $$
  UPDATE public.message m
  SET read_at = coalesce(m.read_at, statement_timestamp()),
      updated_at = CASE WHEN m.read_at IS NULL
                        THEN greatest(statement_timestamp(), m.updated_at + interval '1 microsecond')
                        ELSE m.updated_at END
  FROM public.conversation c, public.account a
  WHERE m.uuid = message_uuid AND c.uuid = m.conversation_uuid
    AND m.archived_at IS NULL AND c.archived_at IS NULL
    AND actor_uuid IN (c.owner_uuid, c.participant_uuid)
    AND m.created_by IN (c.owner_uuid, c.participant_uuid) AND m.created_by <> actor_uuid
    AND a.uuid = actor_uuid AND a.account_role = 'contributor'
    AND a.account_status = 'active' AND a.eligibility = 'verified' AND a.archived_at IS NULL
  RETURNING m.read_at;
$$;

REVOKE ALL ON FUNCTION public.mark_marketplace_message_read(uuid, uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.mark_marketplace_message_read(uuid, uuid) TO service_role;
COMMIT;
