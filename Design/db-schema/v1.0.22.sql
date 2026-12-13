BEGIN;
CREATE OR REPLACE FUNCTION public.listing_photo(actor uuid, listing uuid, photo_id uuid, bytes_count integer)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE item public.offer%ROWTYPE; image public.photo%ROWTYPE;
BEGIN
 SELECT * INTO item FROM public.offer WHERE uuid=listing AND archived_at IS NULL
   AND removed_at IS NULL AND status='active' AND expires_at>now() FOR UPDATE;
 IF NOT FOUND OR NOT EXISTS(SELECT FROM public.account WHERE uuid=item.owner_uuid AND account_status='active' AND archived_at IS NULL)
 OR NOT EXISTS(SELECT FROM public.pilot_area WHERE uuid=item.pilot_area_uuid AND is_active AND archived_at IS NULL)
 THEN RETURN NULL; END IF;
 IF actor IS NOT NULL THEN
   IF actor<>item.owner_uuid OR public.market_role(actor) IS DISTINCT FROM 'contributor' THEN RETURN NULL; END IF;
   IF photo_id IS NULL THEN RETURN jsonb_build_object('allowed',true); END IF;
   IF bytes_count IS NULL OR bytes_count NOT BETWEEN 1 AND 350000 THEN RETURN NULL; END IF;
   UPDATE public.photo SET archived_at=clock_timestamp(),updated_at=clock_timestamp() WHERE offer_uuid=listing AND archived_at IS NULL;
   INSERT INTO public.photo(uuid,offer_uuid,storage_path,content_type,byte_size,created_by)
   VALUES(photo_id,listing,listing::text||'/'||photo_id::text||'.jpg','image/jpeg',bytes_count,actor);
 END IF;
 SELECT * INTO image FROM public.photo WHERE offer_uuid=listing AND archived_at IS NULL ORDER BY rank,uuid LIMIT 1;
 IF NOT FOUND THEN RETURN NULL; END IF;
 RETURN jsonb_build_object('uuid',image.uuid,'path',image.storage_path);
END;
$$;
REVOKE ALL ON FUNCTION public.listing_photo(uuid,uuid,uuid,integer) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.listing_photo(uuid,uuid,uuid,integer) TO service_role;
COMMIT;
