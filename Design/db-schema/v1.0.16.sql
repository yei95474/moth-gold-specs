BEGIN;
CREATE OR REPLACE FUNCTION public.act_on_marketplace_exchange(
  actor_uuid uuid, target_uuid uuid, operation text, new_exchange_uuid uuid DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog
AS $$
DECLARE
  thread public.conversation%ROWTYPE;
  listing public.offer%ROWTYPE;
  deal public.exchange%ROWTYPE;
  peer_uuid uuid;
  action_time timestamptz := statement_timestamp();
BEGIN
  IF operation NOT IN ('open','confirm','cancel') OR NOT EXISTS (
    SELECT 1 FROM public.account WHERE uuid = actor_uuid AND account_role = 'contributor'
    AND account_status = 'active' AND eligibility = 'verified' AND archived_at IS NULL
  ) THEN RETURN NULL; END IF;

  IF operation = 'open' THEN
    SELECT * INTO thread FROM public.conversation WHERE uuid = target_uuid;
  ELSE
    SELECT c.* INTO thread FROM public.conversation c
    JOIN public.exchange e ON e.conversation_uuid = c.uuid WHERE e.uuid = target_uuid;
  END IF;
  IF NOT FOUND OR thread.archived_at IS NOT NULL
     OR actor_uuid NOT IN (thread.owner_uuid, thread.participant_uuid)
  THEN RETURN NULL; END IF;
  peer_uuid := CASE WHEN actor_uuid = thread.owner_uuid THEN thread.participant_uuid ELSE thread.owner_uuid END;

  -- Serialize all exchange transitions for the same offer.
  SELECT * INTO listing FROM public.offer WHERE uuid = thread.offer_uuid FOR UPDATE;
  IF NOT FOUND THEN RETURN NULL; END IF;

  IF operation = 'open' THEN
    SELECT * INTO deal FROM public.exchange WHERE uuid = new_exchange_uuid
      AND conversation_uuid = thread.uuid AND created_by = actor_uuid AND archived_at IS NULL;
    IF FOUND THEN RETURN jsonb_build_object('uuid', deal.uuid, 'status', deal.status); END IF;
    IF new_exchange_uuid IS NULL OR thread.status <> 'open'
      OR listing.status <> 'active' OR listing.expires_at <= action_time
      OR listing.archived_at IS NOT NULL OR listing.removed_at IS NOT NULL
      OR NOT EXISTS (SELECT 1 FROM public.account WHERE uuid = peer_uuid
        AND account_status = 'active' AND archived_at IS NULL)
      OR EXISTS (SELECT 1 FROM public.account_block WHERE archived_at IS NULL AND
        ((blocker_uuid = actor_uuid AND blocked_uuid = peer_uuid)
         OR (blocker_uuid = peer_uuid AND blocked_uuid = actor_uuid)))
    THEN RETURN NULL; END IF;
    INSERT INTO public.exchange(uuid, conversation_uuid, offer_uuid, offer_kind, created_by)
    VALUES (new_exchange_uuid, thread.uuid, listing.uuid, listing.kind, actor_uuid)
    ON CONFLICT DO NOTHING RETURNING * INTO deal;
    IF NOT FOUND THEN RETURN NULL; END IF;
  ELSE
    SELECT * INTO deal FROM public.exchange WHERE uuid = target_uuid AND offer_uuid = listing.uuid
      AND archived_at IS NULL FOR UPDATE;
    IF NOT FOUND THEN RETURN NULL; END IF;
    IF deal.status = 'pending' AND operation = 'cancel' THEN
      UPDATE public.exchange SET status = 'cancelled', cancelled_at = action_time,
        updated_at = greatest(action_time, updated_at + interval '1 microsecond')
      WHERE uuid = deal.uuid RETURNING * INTO deal;
    ELSIF deal.status = 'pending' AND operation = 'confirm' THEN
      INSERT INTO public.exchange_confirmation(uuid, exchange_uuid, participant_uuid, created_by)
      VALUES (gen_random_uuid(), deal.uuid, actor_uuid, actor_uuid)
      ON CONFLICT (exchange_uuid, participant_uuid) WHERE archived_at IS NULL DO NOTHING;
      IF EXISTS (SELECT 1 FROM public.exchange_confirmation WHERE exchange_uuid = deal.uuid
          AND participant_uuid = peer_uuid AND archived_at IS NULL) THEN
        UPDATE public.exchange SET status = 'completed', completed_at = action_time,
          updated_at = greatest(action_time, updated_at + interval '1 microsecond')
        WHERE uuid = deal.uuid RETURNING * INTO deal;
        IF listing.kind = 'good' THEN
          UPDATE public.offer SET status = 'closed', closed_at = coalesce(closed_at, action_time),
            completed_at = action_time, completed_exchange_uuid = deal.uuid,
            updated_at = greatest(action_time, updated_at + interval '1 microsecond')
          WHERE uuid = listing.uuid;
          UPDATE public.exchange SET status = 'cancelled', cancelled_at = action_time,
            cancel_reason = 'offer_completed',
            updated_at = greatest(action_time, updated_at + interval '1 microsecond')
          WHERE offer_uuid = listing.uuid AND status = 'pending' AND archived_at IS NULL;
        END IF;
      END IF;
    ELSIF NOT ((operation = 'cancel' AND deal.status = 'cancelled')
               OR (operation = 'confirm' AND deal.status = 'completed')) THEN
      RETURN NULL;
    END IF;
  END IF;
  RETURN jsonb_build_object('uuid', deal.uuid, 'status', deal.status);
END;
$$;
REVOKE ALL ON FUNCTION public.act_on_marketplace_exchange(uuid, uuid, text, uuid)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.act_on_marketplace_exchange(uuid, uuid, text, uuid) TO service_role;
COMMIT;
