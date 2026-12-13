BEGIN;

CREATE OR REPLACE FUNCTION public.send_marketplace_message(
  actor_uuid uuid, thread_uuid uuid, message_uuid uuid, message_body text
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog
AS $$
DECLARE
  recipient uuid;
  stored_uuid uuid;
BEGIN
  IF message_body IS NULL OR length(btrim(message_body)) NOT BETWEEN 1 AND 5000
  THEN RETURN NULL; END IF;

  SELECT CASE WHEN c.owner_uuid = actor_uuid THEN c.participant_uuid ELSE c.owner_uuid END
  INTO recipient
  FROM public.conversation c
  WHERE c.uuid = thread_uuid AND c.status = 'open' AND c.archived_at IS NULL
    AND actor_uuid IN (c.owner_uuid, c.participant_uuid)
  FOR UPDATE;
  IF NOT FOUND THEN RETURN NULL; END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.account WHERE uuid = actor_uuid AND account_role = 'contributor'
      AND account_status = 'active' AND eligibility = 'verified' AND archived_at IS NULL
  ) OR NOT EXISTS (
    SELECT 1 FROM public.account WHERE uuid = recipient AND account_status = 'active' AND archived_at IS NULL
  ) OR EXISTS (
    SELECT 1 FROM public.account_block WHERE archived_at IS NULL AND
      ((blocker_uuid = actor_uuid AND blocked_uuid = recipient)
       OR (blocker_uuid = recipient AND blocked_uuid = actor_uuid))
  ) OR (
    SELECT count(*) FROM (
      SELECT DISTINCT ON (policy_type) uuid FROM public.policy
      WHERE policy_type IN ('terms', 'community_rules') AND archived_at IS NULL
        AND published_at <= statement_timestamp()
        AND (effective_at IS NULL OR effective_at <= statement_timestamp())
      ORDER BY policy_type, published_at DESC, uuid
    ) AS current_policy
    WHERE EXISTS (
      SELECT 1 FROM public.policy_acceptance
      WHERE account_uuid = actor_uuid AND policy_uuid = current_policy.uuid AND archived_at IS NULL
    )
  ) <> 2 THEN RETURN NULL; END IF;

  INSERT INTO public.message (uuid, conversation_uuid, body, created_by)
  VALUES (message_uuid, thread_uuid, btrim(message_body), actor_uuid)
  ON CONFLICT (uuid) DO NOTHING
  RETURNING uuid INTO stored_uuid;

  IF stored_uuid IS NULL THEN
    SELECT uuid INTO stored_uuid FROM public.message
    WHERE uuid = message_uuid AND conversation_uuid = thread_uuid
      AND created_by = actor_uuid AND body = btrim(message_body) AND archived_at IS NULL;
  ELSE
    UPDATE public.conversation
    SET last_message_at = greatest(last_message_at, statement_timestamp()),
        updated_at = greatest(statement_timestamp(), updated_at + interval '1 microsecond')
    WHERE uuid = thread_uuid;
  END IF;
  RETURN stored_uuid;
END;
$$;

REVOKE ALL ON FUNCTION public.send_marketplace_message(uuid, uuid, uuid, text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.send_marketplace_message(uuid, uuid, uuid, text) TO service_role;

CREATE OR REPLACE FUNCTION public.open_marketplace_conversation(actor_uuid uuid, listing_uuid uuid)
RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog
AS $$
DECLARE
  listing_owner uuid;
  thread_uuid uuid;
BEGIN
  SELECT owner_uuid INTO listing_owner FROM public.offer
  WHERE uuid = listing_uuid AND status = 'active' AND archived_at IS NULL
    AND removed_at IS NULL AND expires_at > statement_timestamp() AND owner_uuid <> actor_uuid
  FOR UPDATE;
  IF NOT FOUND THEN RETURN NULL; END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.account WHERE uuid = actor_uuid AND account_role = 'contributor'
      AND account_status = 'active' AND eligibility = 'verified' AND archived_at IS NULL
  ) OR NOT EXISTS (
    SELECT 1 FROM public.account WHERE uuid = listing_owner AND account_status = 'active'
      AND archived_at IS NULL
  ) OR EXISTS (
    SELECT 1 FROM public.account_block WHERE archived_at IS NULL AND
      ((blocker_uuid = actor_uuid AND blocked_uuid = listing_owner)
       OR (blocker_uuid = listing_owner AND blocked_uuid = actor_uuid))
  ) THEN RETURN NULL; END IF;

  INSERT INTO public.conversation(uuid, offer_uuid, owner_uuid, participant_uuid, created_by)
  VALUES (gen_random_uuid(), listing_uuid, listing_owner, actor_uuid, actor_uuid)
  ON CONFLICT (offer_uuid, participant_uuid) WHERE archived_at IS NULL DO NOTHING
  RETURNING uuid INTO thread_uuid;
  IF thread_uuid IS NULL THEN
    SELECT uuid INTO thread_uuid FROM public.conversation
    WHERE offer_uuid = listing_uuid AND participant_uuid = actor_uuid AND archived_at IS NULL;
  END IF;
  RETURN thread_uuid;
END;
$$;
REVOKE ALL ON FUNCTION public.open_marketplace_conversation(uuid, uuid)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.open_marketplace_conversation(uuid, uuid) TO service_role;
COMMIT;
