BEGIN;
GRANT SELECT (uuid, reviewer_uuid, subject_uuid, rating, body, published_at, archived_at)
  ON public.review TO service_role;
COMMIT;
