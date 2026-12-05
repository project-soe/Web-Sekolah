-- Harden defaults for objects created by the application-owned postgres role.
-- Supabase's internal supabase_admin defaults are platform-managed and cannot
-- be changed by postgres on hosted projects. Application migrations must create
-- public objects as postgres, not supabase_admin.
-- PostgreSQL's global PUBLIC EXECUTE default must be revoked globally; a
-- per-schema REVOKE cannot cancel it. Preserve postgres' observed extensions default.
-- Existing objects are not changed by ALTER DEFAULT PRIVILEGES.

ALTER DEFAULT PRIVILEGES FOR ROLE postgres
  REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;

-- Restore the current PUBLIC EXECUTE default for platform-owned extension routines.
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA extensions
  GRANT EXECUTE ON FUNCTIONS TO PUBLIC;

-- New public-schema functions must not become API RPCs by default.
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE EXECUTE ON FUNCTIONS FROM anon, authenticated;

-- New tables and sequences remain private unless a feature migration grants access.
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE ALL PRIVILEGES ON TABLES FROM anon, authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE ALL PRIVILEGES ON SEQUENCES FROM anon, authenticated;
