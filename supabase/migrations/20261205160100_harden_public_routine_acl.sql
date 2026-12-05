-- Remove unnecessary direct API execution grants from existing routines.
-- Public PPDB/teacher-invitation endpoints and Storage policy helpers are preserved.

-- Repair live ACL drift: foundation migration intended anon to have no EXECUTE.
REVOKE ALL PRIVILEGES ON FUNCTION public.has_permission(text)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.has_permission(text)
  TO authenticated, service_role;

-- Event-trigger and trigger functions are invoked by PostgreSQL trigger machinery,
-- not as ordinary API RPCs. Existing triggers/event triggers must be regression-tested.
REVOKE ALL PRIVILEGES ON FUNCTION public.rls_auto_enable()
  FROM PUBLIC, anon, authenticated;

REVOKE ALL PRIVILEGES ON FUNCTION public.set_updated_at()
  FROM PUBLIC, anon, authenticated;

-- Intentionally preserved for public workflows and Storage RLS policy evaluation:
-- submit_admission_application(...)
-- track_admission_application(text,text)
-- validate_teacher_account_invitation(text,text)
-- create_admission_document_upload(...)
-- finalize_admission_document_upload(...)
-- can_upload_admission_document(text)
-- can_cleanup_admission_document_upload(text)
