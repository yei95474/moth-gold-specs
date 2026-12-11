-- LE2 forward migration from v1.0.0.
-- Apply with the production database owner's approval.
-- The API uses only these columns for the currently published policy read.
BEGIN;

GRANT SELECT (uuid, policy_type, title, body, version, effective_at, published_at, archived_at)
ON public.policy TO service_role;

COMMIT;
