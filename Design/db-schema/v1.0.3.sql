-- Narrow listing sync to edits and owner closure of existing listings.
BEGIN;

CREATE FUNCTION public.sync_owned_listing_changes(
  listing_table text, contributor_uuid uuid, changes jsonb
) RETURNS SETOF uuid
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog
AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.account AS account
    WHERE account.uuid = contributor_uuid AND account.archived_at IS NULL
      AND account.account_role = 'contributor' AND account.account_status = 'active'
      AND account.eligibility = 'verified'
  ) THEN
    RETURN;
  END IF;

  IF listing_table = 'offer' THEN
    RETURN QUERY
      UPDATE public.offer AS listing
      SET title = CASE WHEN change.action = 'edit' THEN coalesce(change.title, listing.title) ELSE listing.title END,
          description = CASE WHEN change.action = 'edit' THEN coalesce(change.description, listing.description) ELSE listing.description END,
          status = CASE WHEN change.action = 'close' THEN 'closed'::public.listing_status ELSE listing.status END,
          closed_at = CASE WHEN change.action = 'close' THEN statement_timestamp() ELSE listing.closed_at END,
          updated_at = change.updated_at
      FROM jsonb_to_recordset(changes) AS change(uuid uuid, updated_at timestamptz, action text, title text, description text)
      WHERE listing.uuid = change.uuid AND listing.owner_uuid = contributor_uuid
        AND listing.archived_at IS NULL AND listing.removed_at IS NULL AND listing.status = 'active'
        AND (change.action = 'close' OR (change.action = 'edit' AND listing.expires_at > statement_timestamp()))
        AND EXISTS (SELECT 1 FROM public.category WHERE uuid = listing.category_uuid)
        AND (listing.pilot_area_uuid IS NULL OR EXISTS (SELECT 1 FROM public.pilot_area WHERE uuid = listing.pilot_area_uuid))
        AND change.updated_at > listing.updated_at
      RETURNING listing.uuid;
  ELSIF listing_table = 'request' THEN
    RETURN QUERY
      UPDATE public.request AS listing
      SET status = 'closed', closed_at = statement_timestamp(), updated_at = change.updated_at
      FROM jsonb_to_recordset(changes) AS change(uuid uuid, updated_at timestamptz, action text)
      WHERE listing.uuid = change.uuid AND listing.owner_uuid = contributor_uuid
        AND listing.archived_at IS NULL AND listing.removed_at IS NULL AND listing.status = 'open'
        AND EXISTS (SELECT 1 FROM public.category WHERE uuid = listing.category_uuid)
        AND (listing.pilot_area_uuid IS NULL OR EXISTS (SELECT 1 FROM public.pilot_area WHERE uuid = listing.pilot_area_uuid))
        AND change.action = 'close' AND change.updated_at > listing.updated_at
      RETURNING listing.uuid;
  ELSE
    RAISE EXCEPTION 'Unsupported listing table';
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.sync_owned_listing_changes(text, uuid, jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.sync_owned_listing_changes(text, uuid, jsonb) TO service_role;

COMMIT;
