-- Permit the API to read the columns required for reporter-scoped sync.
BEGIN;

GRANT SELECT (uuid, reporter_uuid, target_type, target_uuid, reason_code, details,
  status, assigned_to, resolved_by, resolved_at, resolution_note, created_at,
  updated_at, archived_at) ON public.report TO service_role;

COMMIT;
