-- MANUAL ROLLBACK ONLY for migrations:
-- 20261205160000_harden_public_default_privileges.sql
-- 20261205160100_harden_public_routine_acl.sql
-- 20261205160200_harden_legacy_relation_acl.sql
--
-- WARNING: This restores the broader pre-hardening ACL state documented by the
-- 2026-12-05 production read-only audit. It intentionally reopens direct API
-- sequence access, PUBLIC/anon trigger-function EXECUTE, and broad defaults.
-- Do NOT run unless a reviewed rollback decision explicitly requires it.
-- This draft is executed only by the disposable PostgreSQL CI runner to verify rollback behavior; it is never applied to hosted Supabase.

BEGIN;

-- Reverse migration C: restore legacy MAINTAIN on the 12 audited tables.
GRANT MAINTAIN ON TABLE
  public.academic_years,
  public.activity_logs,
  public.class_groups,
  public.permissions,
  public.role_permissions,
  public.roles,
  public.student_class_enrollments,
  public.student_class_history,
  public.student_status_history,
  public.students,
  public.user_roles,
  public.users
TO authenticated;

-- Restore the original broad sequence ACLs on all five audited sequences.
GRANT ALL PRIVILEGES ON SEQUENCE
  public.admission_application_number_seq,
  public.admission_status_events_id_seq,
  public.attendance_entry_history_id_seq,
  public.student_class_history_id_seq,
  public.student_status_history_id_seq
TO anon, authenticated;

-- Reverse migration B: restore the exact pre-hardening EXECUTE grants.
GRANT EXECUTE ON FUNCTION public.has_permission(text) TO anon;
GRANT EXECUTE ON FUNCTION public.rls_auto_enable() TO PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.set_updated_at() TO PUBLIC, anon, authenticated;

-- Reverse migration A: restore the original schema-public defaults.
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  GRANT EXECUTE ON FUNCTIONS TO anon, authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public
  GRANT EXECUTE ON FUNCTIONS TO anon, authenticated;

-- postgres originally granted CRUD + PostgreSQL 17 MAINTAIN, not
-- TRUNCATE/REFERENCES/TRIGGER. supabase_admin had ALL table privileges.
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  GRANT SELECT, INSERT, UPDATE, DELETE, MAINTAIN ON TABLES TO anon, authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public
  GRANT ALL PRIVILEGES ON TABLES TO anon, authenticated;

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  GRANT ALL PRIVILEGES ON SEQUENCES TO anon, authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public
  GRANT ALL PRIVILEGES ON SEQUENCES TO anon, authenticated;

-- Remove the schema-specific PUBLIC grants introduced to compensate for the
-- global PUBLIC EXECUTE revoke, then restore PostgreSQL's global default.
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA extensions
  REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA extensions
  REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA graphql_public
  REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;

ALTER DEFAULT PRIVILEGES FOR ROLE postgres
  GRANT EXECUTE ON FUNCTIONS TO PUBLIC;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin
  GRANT EXECUTE ON FUNCTIONS TO PUBLIC;

COMMIT;
