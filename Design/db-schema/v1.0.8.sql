BEGIN;

CREATE OR REPLACE FUNCTION public.accept_marketplace_policy(actor_uuid uuid, accepted_policy_uuid uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog
AS $$
DECLARE
  selected_policy public.policy%ROWTYPE;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.account
    WHERE uuid = actor_uuid AND account_role = 'contributor'
      AND account_status = 'active' AND eligibility = 'verified' AND archived_at IS NULL
  ) THEN
    RETURN false;
  END IF;

  SELECT current_policy.* INTO selected_policy
  FROM (
    SELECT DISTINCT ON (policy_type) *
    FROM public.policy
    WHERE policy_type IN ('terms', 'community_rules') AND archived_at IS NULL
      AND published_at <= statement_timestamp()
      AND (effective_at IS NULL OR effective_at <= statement_timestamp())
    ORDER BY policy_type, published_at DESC, uuid ASC
  ) AS current_policy
  WHERE current_policy.uuid = accepted_policy_uuid;

  IF NOT FOUND THEN
    RETURN false;
  END IF;

  INSERT INTO public.policy_acceptance
    (uuid, account_uuid, policy_uuid, policy_version, created_by)
  VALUES (gen_random_uuid(), actor_uuid, selected_policy.uuid, selected_policy.version, actor_uuid)
  ON CONFLICT (account_uuid, policy_uuid) WHERE archived_at IS NULL DO NOTHING;
  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION public.accept_marketplace_policy(uuid, uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.accept_marketplace_policy(uuid, uuid) TO service_role;
COMMIT;
