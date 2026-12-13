BEGIN;
CREATE OR REPLACE FUNCTION public.renew_marketplace_offer(
  actor_uuid uuid, listing_uuid uuid, expected_expiry timestamptz, expiry_days integer
) RETURNS timestamptz
LANGUAGE sql SECURITY DEFINER SET search_path = pg_catalog
AS $$
  UPDATE public.offer AS o
  SET status = 'active',
      expires_at = statement_timestamp() + make_interval(days => expiry_days),
      renewed_at = statement_timestamp(),
      updated_at = greatest(statement_timestamp(), o.updated_at + interval '1 microsecond')
  WHERE o.uuid = listing_uuid AND o.owner_uuid = actor_uuid
    AND o.status IN ('active', 'expired') AND o.archived_at IS NULL AND o.removed_at IS NULL
    AND o.expires_at = expected_expiry AND o.expires_at <= statement_timestamp()
    AND expiry_days BETWEEN 1 AND 3650000
    AND EXISTS (SELECT 1 FROM public.category c
                WHERE c.uuid = o.category_uuid AND c.is_active AND c.archived_at IS NULL)
    AND EXISTS (SELECT 1 FROM public.account a
                WHERE a.uuid = actor_uuid AND a.account_role = 'contributor'
                  AND a.account_status = 'active' AND a.eligibility = 'verified'
                  AND a.archived_at IS NULL)
  RETURNING o.expires_at;
$$;
REVOKE ALL ON FUNCTION public.renew_marketplace_offer(uuid, uuid, timestamptz, integer)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.renew_marketplace_offer(uuid, uuid, timestamptz, integer)
  TO service_role;
COMMIT;
