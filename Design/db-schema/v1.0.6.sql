-- Permit the API to read the columns required for participant-scoped conversation sync.
BEGIN;

GRANT SELECT (uuid, offer_uuid, owner_uuid, participant_uuid, status, last_message_at,
  closed_at, created_at, updated_at, archived_at)
  ON public.conversation TO service_role;

COMMIT;
