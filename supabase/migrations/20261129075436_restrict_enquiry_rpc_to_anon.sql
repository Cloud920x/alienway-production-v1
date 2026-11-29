-- Public website submissions use the anon role (apikey only).
-- Authenticated users do not need direct execution of these public intake RPCs.
REVOKE EXECUTE ON FUNCTION public.submit_project_enquiry(uuid,text,text,text) FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.submit_project_enquiry(uuid,text,text,text,text) FROM authenticated;
