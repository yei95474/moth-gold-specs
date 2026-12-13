-- Run in the operator SQL editor. No identities, messages or credentials returned.
-- One row per non-archived pilot, including inactive pilots. Empty setup returns one row.
WITH areas AS (
  SELECT uuid,name,is_active FROM public.pilot_area WHERE archived_at IS NULL
), live_members AS (
  SELECT uuid,pilot_area_uuid FROM public.account
  WHERE archived_at IS NULL AND account_status='active'
    AND account_role='contributor' AND eligibility='verified'
), config AS (
  SELECT
    (SELECT count(*) FROM public.category WHERE is_active AND archived_at IS NULL) AS categories,
    (SELECT value FROM public.setting WHERE feature='marketplace' AND name='listing_expiry_days'
      AND archived_at IS NULL) AS expiry_days,
    (SELECT value FROM public.setting WHERE feature='marketplace' AND name='pilot_eligibility'
      AND archived_at IS NULL) AS eligibility_rule,
    ARRAY(SELECT kind FROM unnest(ARRAY['community_rules','terms','privacy_notice','support_contact']) AS kind
      WHERE NOT EXISTS (SELECT FROM public.policy p WHERE p.policy_type::text=kind
        AND p.archived_at IS NULL AND p.published_at<=now()
        AND (p.effective_at IS NULL OR p.effective_at<=now()))) AS missing_policies,
    EXISTS(SELECT FROM public.setting s JOIN public.account a ON s.value=a.uuid::text
      WHERE s.feature='privacy' AND s.name='support_owner' AND s.archived_at IS NULL
        AND public.market_role(a.uuid)='administrator') AS support_assigned,
    ARRAY(SELECT role_name FROM unnest(ARRAY['system_administrator','administrator','moderator']) AS role_name
      WHERE NOT EXISTS (SELECT FROM public.account a WHERE public.market_role(a.uuid)=role_name)) AS missing_roles
)
SELECT areas.name AS pilot,areas.is_active,config.*,
  (SELECT count(*) FROM live_members m WHERE m.pilot_area_uuid=areas.uuid) AS verified_contributors,
  (SELECT count(*) FROM public.offer o JOIN live_members m ON m.uuid=o.owner_uuid
    WHERE areas.is_active AND o.pilot_area_uuid=areas.uuid AND o.archived_at IS NULL
      AND o.status='active' AND o.removed_at IS NULL AND o.expires_at>now()) AS active_offers,
  (SELECT count(*) FROM public.request r WHERE r.pilot_area_uuid=areas.uuid
    AND r.archived_at IS NULL AND r.removed_at IS NULL AND EXISTS (
      SELECT FROM public.request_reply rr WHERE rr.request_uuid=r.uuid
      AND rr.archived_at IS NULL AND rr.status='linked')) AS requests_with_replies,
  (SELECT count(*) FROM public.exchange e JOIN public.offer o ON o.uuid=e.offer_uuid
    WHERE o.pilot_area_uuid=areas.uuid AND e.archived_at IS NULL AND e.status='completed') AS completed_exchanges
FROM config LEFT JOIN areas ON true ORDER BY areas.name;
