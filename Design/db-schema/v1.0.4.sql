-- Column privileges required for listing sync, following v1.0.2 and v1.0.3.
-- Includes the earlier discovery grants for the columns shared with listing sync.
BEGIN;

GRANT SELECT (uuid, display_name, account_status, archived_at, account_role, eligibility, pilot_area_uuid)
  ON public.account TO service_role;
GRANT SELECT (uuid) ON public.category TO service_role;
GRANT SELECT (uuid, name, is_active, archived_at) ON public.pilot_area TO service_role;
GRANT SELECT (archived_at, category_uuid, closed_at, completed_at, completed_exchange_uuid,
  created_at, currency_code, description, expires_at, kind, owner_uuid, pilot_area_uuid,
  price_amount, published_at, removed_at, removed_by, renewed_at, status, title, updated_at, uuid)
  ON public.offer TO service_role;
GRANT SELECT (archived_at, category_uuid, closed_at, created_at, description, expires_at,
  last_reply_at, owner_uuid, pilot_area_uuid, removed_at, removed_by, status, title, updated_at, uuid)
  ON public.request TO service_role;
GRANT UPDATE (title, description, status, closed_at, updated_at) ON public.offer TO service_role;
GRANT UPDATE (status, closed_at, updated_at) ON public.request TO service_role;

COMMIT;
