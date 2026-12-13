BEGIN;
CREATE OR REPLACE FUNCTION public.submit_marketplace_review(
  actor_uuid uuid, reviewed_exchange_uuid uuid, review_rating smallint, review_body text
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog
AS $$
DECLARE
  subject uuid;
  review_uuid uuid;
BEGIN
  IF review_rating IS NULL OR review_rating NOT BETWEEN 1 AND 5
    OR (review_body IS NOT NULL AND length(btrim(review_body)) NOT BETWEEN 1 AND 1000)
  THEN
    RETURN NULL;
  END IF;

  SELECT CASE WHEN c.owner_uuid = actor_uuid THEN c.participant_uuid ELSE c.owner_uuid END
  INTO subject
  FROM public.exchange AS e
  JOIN public.conversation AS c ON c.uuid = e.conversation_uuid AND c.offer_uuid = e.offer_uuid
  JOIN public.account AS a ON a.uuid = actor_uuid
  WHERE e.uuid = reviewed_exchange_uuid AND e.status = 'completed' AND e.archived_at IS NULL
    AND actor_uuid IN (c.owner_uuid, c.participant_uuid)
    AND a.account_role = 'contributor' AND a.account_status = 'active'
    AND a.eligibility = 'verified' AND a.archived_at IS NULL;

  IF NOT FOUND THEN
    RETURN NULL;
  END IF;

  INSERT INTO public.review
    (uuid, exchange_uuid, reviewer_uuid, subject_uuid, rating, body, published_at, created_by)
  VALUES (gen_random_uuid(), reviewed_exchange_uuid, actor_uuid, subject,
    review_rating, review_body, statement_timestamp(), actor_uuid)
  ON CONFLICT (exchange_uuid, reviewer_uuid) WHERE archived_at IS NULL DO NOTHING
  RETURNING uuid INTO review_uuid;

  IF review_uuid IS NULL THEN
    SELECT uuid INTO review_uuid FROM public.review
    WHERE exchange_uuid = reviewed_exchange_uuid AND reviewer_uuid = actor_uuid
      AND archived_at IS NULL;
  END IF;
  RETURN review_uuid;
END;
$$;
REVOKE ALL ON FUNCTION public.submit_marketplace_review(uuid, uuid, smallint, text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.submit_marketplace_review(uuid, uuid, smallint, text)
  TO service_role;
COMMIT;
