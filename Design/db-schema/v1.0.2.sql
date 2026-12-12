-- LE2 forward migration. Apply in a test database before enabling sync writes.
BEGIN;

CREATE OR REPLACE FUNCTION public.preserve_listing_sync_version()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog
AS $$
BEGIN
  -- PostgreSQL locks the conflicting row before invoking this UPDATE trigger.
  IF NEW.owner_uuid IS DISTINCT FROM OLD.owner_uuid OR NEW.updated_at <= OLD.updated_at THEN
    RETURN NULL;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS preserve_listing_sync_version ON public.offer;
CREATE TRIGGER preserve_listing_sync_version
BEFORE UPDATE ON public.offer
FOR EACH ROW EXECUTE FUNCTION public.preserve_listing_sync_version();

DROP TRIGGER IF EXISTS preserve_listing_sync_version ON public.request;
CREATE TRIGGER preserve_listing_sync_version
BEFORE UPDATE ON public.request
FOR EACH ROW EXECUTE FUNCTION public.preserve_listing_sync_version();

COMMIT;
