-- Resolve an administrator-linked Google identity without exposing credential columns.
BEGIN;

CREATE FUNCTION public.resolve_google_account(google_subject text)
RETURNS uuid
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = pg_catalog
AS $$
  SELECT credential.account_uuid
  FROM public.credential AS credential
  WHERE credential.provider = 'google'
    AND credential.provider_subject = google_subject
    AND credential.archived_at IS NULL;
$$;

REVOKE ALL ON FUNCTION public.resolve_google_account(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.resolve_google_account(text) TO service_role;

COMMIT;
