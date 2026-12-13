BEGIN;
CREATE OR REPLACE FUNCTION public.pilot_full(actor uuid, resources text[], changed timestamptz, skip_rows int, take_rows int)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $$
 SELECT CASE WHEN public.market_role(actor)='system_administrator'
   AND cardinality(resources) BETWEEN 1 AND 23 AND skip_rows>=0 AND take_rows BETWEEN 1 AND 100
 THEN (SELECT jsonb_object_agg(resource,public.pilot_pull(actor,resource,changed,skip_rows,take_rows))
        FROM unnest(resources) resource) END
$$;
REVOKE ALL ON FUNCTION public.pilot_full(uuid,text[],timestamptz,int,int) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.pilot_full(uuid,text[],timestamptz,int,int) TO service_role;
COMMIT;
