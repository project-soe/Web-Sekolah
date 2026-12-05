-- DRAFT B: remove unnecessary API execution grants from existing routines.
-- Exact signatures are intentional. Do not alter public PPDB endpoints or
-- Storage policy helper grants in this migration.

-- Repair privilege drift: the foundation migration revoked anon, but live ACL
-- had re-granted it. Authenticated and service_role remain authorized.
REVOKE ALL PRIVILEGES ON FUNCTION public.has_permission(text)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.has_permission(text)
  TO authenticated, service_role;

-- Event-trigger function: event triggers do not require API-role EXECUTE grants.
REVOKE ALL PRIVILEGES ON FUNCTION public.rls_auto_enable()
  FROM PUBLIC, anon, authenticated;

-- Trigger function: triggers do not require direct API/RPC EXECUTE grants.
REVOKE ALL PRIVILEGES ON FUNCTION public.set_updated_at()
  FROM PUBLIC, anon, authenticated;

-- Deliberately preserved:
-- * submit_admission_application(...)
-- * track_admission_application(text,text)
-- * validate_teacher_account_invitation(text,text)
-- * create_admission_document_upload(...)
-- * finalize_admission_document_upload(...)
-- * can_upload_admission_document(text)
-- * can_cleanup_admission_document_upload(text)
-- These are public endpoints or Storage policy helpers and require separate tests.
