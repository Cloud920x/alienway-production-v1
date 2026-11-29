-- Owner-only financial and administrative data requires a fresh AAL2 session.
-- Sales access to shared call, meeting and enquiry workflows is unchanged.

DROP POLICY IF EXISTS owner_catalogue ON public.agency_packages;
CREATE POLICY owner_catalogue
ON public.agency_packages
FOR ALL TO authenticated
USING (
  ((SELECT auth.jwt())->'app_metadata'->>'agency_role') = 'owner'
  AND ((SELECT auth.jwt())->>'aal') = 'aal2'
)
WITH CHECK (
  ((SELECT auth.jwt())->'app_metadata'->>'agency_role') = 'owner'
  AND ((SELECT auth.jwt())->>'aal') = 'aal2'
);

DROP POLICY IF EXISTS payments_owner ON public.agency_payments;
CREATE POLICY payments_owner
ON public.agency_payments
FOR ALL TO authenticated
USING (
  ((SELECT auth.jwt())->'app_metadata'->>'agency_role') = 'owner'
  AND ((SELECT auth.jwt())->>'aal') = 'aal2'
)
WITH CHECK (
  ((SELECT auth.jwt())->'app_metadata'->>'agency_role') = 'owner'
  AND ((SELECT auth.jwt())->>'aal') = 'aal2'
);

DROP POLICY IF EXISTS projects_owner ON public.agency_projects;
CREATE POLICY projects_owner
ON public.agency_projects
FOR ALL TO authenticated
USING (
  ((SELECT auth.jwt())->'app_metadata'->>'agency_role') = 'owner'
  AND ((SELECT auth.jwt())->>'aal') = 'aal2'
)
WITH CHECK (
  ((SELECT auth.jwt())->'app_metadata'->>'agency_role') = 'owner'
  AND ((SELECT auth.jwt())->>'aal') = 'aal2'
);

DROP POLICY IF EXISTS owner_assignments ON public.client_packages;
CREATE POLICY owner_assignments
ON public.client_packages
FOR ALL TO authenticated
USING (
  ((SELECT auth.jwt())->'app_metadata'->>'agency_role') = 'owner'
  AND ((SELECT auth.jwt())->>'aal') = 'aal2'
)
WITH CHECK (
  ((SELECT auth.jwt())->'app_metadata'->>'agency_role') = 'owner'
  AND ((SELECT auth.jwt())->>'aal') = 'aal2'
  AND EXISTS (
    SELECT 1
    FROM public.call_leads AS l
    WHERE l.id = client_packages.client_id
      AND l.is_client
  )
);

-- Restrictive policies ensure a future permissive policy cannot bypass either
-- the Owner-role boundary or the AAL2 requirement on these tables.
CREATE POLICY owner_access_requires_aal2
ON public.agency_packages
AS RESTRICTIVE
FOR ALL TO authenticated
USING (
  ((SELECT auth.jwt())->'app_metadata'->>'agency_role') = 'owner'
  AND ((SELECT auth.jwt())->>'aal') = 'aal2'
)
WITH CHECK (
  ((SELECT auth.jwt())->'app_metadata'->>'agency_role') = 'owner'
  AND ((SELECT auth.jwt())->>'aal') = 'aal2'
);

CREATE POLICY owner_access_requires_aal2
ON public.agency_payments
AS RESTRICTIVE
FOR ALL TO authenticated
USING (
  ((SELECT auth.jwt())->'app_metadata'->>'agency_role') = 'owner'
  AND ((SELECT auth.jwt())->>'aal') = 'aal2'
)
WITH CHECK (
  ((SELECT auth.jwt())->'app_metadata'->>'agency_role') = 'owner'
  AND ((SELECT auth.jwt())->>'aal') = 'aal2'
);

CREATE POLICY owner_access_requires_aal2
ON public.agency_projects
AS RESTRICTIVE
FOR ALL TO authenticated
USING (
  ((SELECT auth.jwt())->'app_metadata'->>'agency_role') = 'owner'
  AND ((SELECT auth.jwt())->>'aal') = 'aal2'
)
WITH CHECK (
  ((SELECT auth.jwt())->'app_metadata'->>'agency_role') = 'owner'
  AND ((SELECT auth.jwt())->>'aal') = 'aal2'
);

CREATE POLICY owner_access_requires_aal2
ON public.client_packages
AS RESTRICTIVE
FOR ALL TO authenticated
USING (
  ((SELECT auth.jwt())->'app_metadata'->>'agency_role') = 'owner'
  AND ((SELECT auth.jwt())->>'aal') = 'aal2'
)
WITH CHECK (
  ((SELECT auth.jwt())->'app_metadata'->>'agency_role') = 'owner'
  AND ((SELECT auth.jwt())->>'aal') = 'aal2'
);

-- Sales can still receive the intentionally limited package summary. Owner
-- sessions must be AAL2 even when calling this SECURITY DEFINER RPC directly.
CREATE OR REPLACE FUNCTION public.client_service_summaries()
RETURNS TABLE(client_id uuid, package_name text, inclusions text, addons text)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
  SELECT DISTINCT ON (a.client_id)
    a.client_id,
    p.name,
    p.inclusions,
    a.addons
  FROM public.client_packages AS a
  JOIN public.agency_packages AS p ON p.id = a.package_id
  WHERE a.starts_on <= (now() AT TIME ZONE 'Africa/Johannesburg')::date
    AND (
      auth.jwt()->'app_metadata'->>'agency_role' = 'sales'
      OR (
        auth.jwt()->'app_metadata'->>'agency_role' = 'owner'
        AND auth.jwt()->>'aal' = 'aal2'
      )
    )
  ORDER BY a.client_id, a.starts_on DESC
$function$;

REVOKE ALL ON FUNCTION public.client_service_summaries() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.client_service_summaries() TO authenticated;

CREATE OR REPLACE FUNCTION public.delete_business(
  business_id uuid,
  expected_updated_at timestamp with time zone
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
  IF coalesce(auth.jwt()->'app_metadata'->>'agency_role','') <> 'owner'
     OR coalesce(auth.jwt()->>'aal','') <> 'aal2' THEN
    RAISE insufficient_privilege;
  END IF;

  DELETE FROM public.call_leads
  WHERE id = business_id
    AND updated_at = expected_updated_at;

  IF NOT FOUND THEN
    RETURN 'changed_or_removed';
  END IF;

  RETURN 'deleted';
EXCEPTION
  WHEN foreign_key_violation THEN
    RETURN 'linked_history';
END;
$function$;

REVOKE ALL ON FUNCTION public.delete_business(uuid, timestamp with time zone) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.delete_business(uuid, timestamp with time zone) TO authenticated;

CREATE OR REPLACE FUNCTION public.save_agency_client(
  business_id uuid,
  business_name text DEFAULT NULL::text,
  contact_phone text DEFAULT NULL::text,
  contact_notes text DEFAULT ''::text
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
  IF coalesce(auth.jwt()->'app_metadata'->>'agency_role','') <> 'owner'
     OR coalesce(auth.jwt()->>'aal','') <> 'aal2' THEN
    RAISE insufficient_privilege;
  END IF;

  IF business_name IS NULL THEN
    UPDATE public.call_leads
    SET is_client = true
    WHERE id = business_id;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Business does not exist';
    END IF;
  ELSE
    INSERT INTO public.call_leads(id,business,phone,details,is_client,status)
    VALUES(business_id,trim(business_name),contact_phone,contact_notes,true,'approved')
    ON CONFLICT(id) DO NOTHING;
  END IF;

  RETURN business_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.save_agency_client(uuid, text, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.save_agency_client(uuid, text, text, text) TO authenticated;
