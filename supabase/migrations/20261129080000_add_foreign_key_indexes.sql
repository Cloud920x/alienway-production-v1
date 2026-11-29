-- Cover the four foreign-key columns identified by the Supabase performance advisor.
-- These tables are currently small; regular index creation is appropriate.
CREATE INDEX IF NOT EXISTS agency_meetings_lead_id_idx
  ON public.agency_meetings (lead_id);

CREATE INDEX IF NOT EXISTS agency_payments_project_id_idx
  ON public.agency_payments (project_id);

CREATE INDEX IF NOT EXISTS agency_projects_lead_id_idx
  ON public.agency_projects (lead_id);

CREATE INDEX IF NOT EXISTS client_packages_package_id_idx
  ON public.client_packages (package_id);
