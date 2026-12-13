-- Privileges for Flask's listing validation and publication requests.
BEGIN;
GRANT SELECT (is_active, archived_at) ON public.category TO service_role;
GRANT SELECT (feature, name, value, archived_at) ON public.setting TO service_role;
GRANT SELECT (account_uuid, policy_uuid, archived_at) ON public.policy_acceptance TO service_role;
GRANT INSERT (uuid, owner_uuid, pilot_area_uuid, created_by, category_uuid, kind, title,
  description, price_amount, currency_code, status, published_at, expires_at)
  ON public.offer TO service_role;
GRANT INSERT (uuid, owner_uuid, pilot_area_uuid, created_by, category_uuid, title,
  description, status, expires_at) ON public.request TO service_role;
COMMIT;
