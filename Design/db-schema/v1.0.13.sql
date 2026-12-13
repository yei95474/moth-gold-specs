BEGIN;
CREATE OR REPLACE FUNCTION public.link_marketplace_offer(
  actor_uuid uuid, requested_uuid uuid, linked_offer_uuid uuid
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog
AS $$
DECLARE
  request_owner uuid;
  result_uuid uuid;
BEGIN
  SELECT owner_uuid INTO request_owner FROM public.request
  WHERE uuid = requested_uuid AND status = 'open' AND archived_at IS NULL
    AND removed_at IS NULL AND expires_at > statement_timestamp()
    AND owner_uuid <> actor_uuid
  FOR UPDATE;
  IF NOT FOUND THEN RETURN NULL; END IF;

  PERFORM 1 FROM public.offer
  WHERE uuid = linked_offer_uuid AND owner_uuid = actor_uuid AND status = 'active'
    AND archived_at IS NULL AND removed_at IS NULL AND expires_at > statement_timestamp()
  FOR UPDATE;
  IF NOT FOUND THEN RETURN NULL; END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.account WHERE uuid = actor_uuid AND account_status = 'active'
      AND account_role = 'contributor' AND eligibility = 'verified' AND archived_at IS NULL
  ) OR NOT EXISTS (
    SELECT 1 FROM public.account WHERE uuid = request_owner AND account_status = 'active'
      AND archived_at IS NULL
  ) OR EXISTS (
    SELECT 1 FROM public.account_block
    WHERE archived_at IS NULL AND (
      (blocker_uuid = actor_uuid AND blocked_uuid = request_owner)
      OR (blocker_uuid = request_owner AND blocked_uuid = actor_uuid)
    )
  ) THEN RETURN NULL; END IF;

  INSERT INTO public.request_reply (uuid, request_uuid, offer_uuid, responder_uuid, created_by)
  VALUES (gen_random_uuid(), requested_uuid, linked_offer_uuid, actor_uuid, actor_uuid)
  ON CONFLICT (request_uuid, offer_uuid) WHERE archived_at IS NULL DO NOTHING
  RETURNING uuid INTO result_uuid;

  IF result_uuid IS NULL THEN
    SELECT uuid INTO result_uuid FROM public.request_reply
    WHERE request_uuid = requested_uuid AND offer_uuid = linked_offer_uuid
      AND responder_uuid = actor_uuid AND status = 'linked' AND archived_at IS NULL;
  ELSE
    UPDATE public.request
    SET last_reply_at = statement_timestamp(),
        updated_at = greatest(statement_timestamp(), updated_at + interval '1 microsecond')
    WHERE uuid = requested_uuid;
  END IF;
  RETURN result_uuid;
END;
$$;
REVOKE ALL ON FUNCTION public.link_marketplace_offer(uuid, uuid, uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.link_marketplace_offer(uuid, uuid, uuid) TO service_role;
COMMIT;
