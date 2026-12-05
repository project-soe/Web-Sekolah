-- Local-only validation for privilege hardening migrations A and B.
-- Run against the restored local database, never production.
-- Expected: all assertions pass. This script rolls back test objects.

BEGIN;

-- Hosted Supabase does not allow an ordinary creator role to change
-- supabase_admin's platform-managed default ACLs.
CREATE ROLE __acl_limited_creator NOLOGIN;
SET LOCAL ROLE __acl_limited_creator;
DO $supabase_admin_default_acl$
DECLARE v_denied boolean := false;
BEGIN
  BEGIN
    EXECUTE 'ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC';
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'FAIL: ordinary creator role unexpectedly changed supabase_admin defaults';
  END IF;
END;
$supabase_admin_default_acl$;
RESET ROLE;
DROP ROLE __acl_limited_creator;

DO $hardening_assertions$
BEGIN
  IF has_function_privilege('anon','public.has_permission(text)','EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: anon can execute has_permission(text)';
  END IF;
  IF NOT has_function_privilege('authenticated','public.has_permission(text)','EXECUTE')
     OR NOT has_function_privilege('service_role','public.has_permission(text)','EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: authenticated/service_role lost has_permission(text)';
  END IF;
  IF has_function_privilege('anon','public.rls_auto_enable()','EXECUTE')
     OR has_function_privilege('authenticated','public.rls_auto_enable()','EXECUTE')
     OR has_function_privilege('anon','public.set_updated_at()','EXECUTE')
     OR has_function_privilege('authenticated','public.set_updated_at()','EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: API role can execute trigger/event-trigger routine';
  END IF;
  IF NOT has_function_privilege('anon','public.track_admission_application(text,text)','EXECUTE')
     OR NOT has_function_privilege('anon','public.validate_teacher_account_invitation(text,text)','EXECUTE')
     OR NOT has_function_privilege('anon','public.can_upload_admission_document(text)','EXECUTE')
     OR NOT has_function_privilege('anon','public.can_cleanup_admission_document_upload(text)','EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: public endpoint or Storage helper lost anon EXECUTE';
  END IF;
  IF EXISTS (
    SELECT 1
    FROM (VALUES
      ('submit_admission_application'),
      ('track_admission_application'),
      ('validate_teacher_account_invitation'),
      ('create_admission_document_upload'),
      ('finalize_admission_document_upload')
    ) expected(name)
    WHERE NOT EXISTS (
      SELECT 1 FROM pg_proc p
      JOIN pg_namespace n ON n.oid=p.pronamespace
      WHERE n.nspname='public' AND p.proname=expected.name
        AND has_function_privilege('anon',p.oid,'EXECUTE')
    )
  ) THEN
    RAISE EXCEPTION 'FAIL: one or more public PPDB/invitation endpoints lost anon EXECUTE';
  END IF;
END $hardening_assertions$;

CREATE TABLE public.__acl_hardening_test_table (id bigint);
CREATE SEQUENCE public.__acl_hardening_test_seq;
CREATE FUNCTION public.__acl_hardening_test_fn() RETURNS integer
LANGUAGE sql AS 'SELECT 1';

DO $$
BEGIN
  IF has_table_privilege('anon','public.__acl_hardening_test_table','SELECT')
     OR has_table_privilege('authenticated','public.__acl_hardening_test_table','INSERT') THEN
    RAISE EXCEPTION 'FAIL: postgres-created test table exposed to API roles';
  END IF;
  IF has_sequence_privilege('anon','public.__acl_hardening_test_seq','USAGE')
     OR has_sequence_privilege('authenticated','public.__acl_hardening_test_seq','UPDATE') THEN
    RAISE EXCEPTION 'FAIL: postgres-created test sequence exposed to API roles';
  END IF;
  IF has_function_privilege('anon','public.__acl_hardening_test_fn()','EXECUTE')
     OR has_function_privilege('authenticated','public.__acl_hardening_test_fn()','EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: postgres-created test function exposed by default';
  END IF;
  -- Legacy sequence ACLs: anon has no privilege on any sequence.
  IF EXISTS (
    SELECT 1
    FROM (VALUES
      ('admission_application_number_seq'),
      ('admission_status_events_id_seq'),
      ('attendance_entry_history_id_seq'),
      ('student_class_history_id_seq'),
      ('student_status_history_id_seq')
    ) seq(name)
    WHERE has_sequence_privilege('anon',format('public.%I',seq.name),'USAGE')
       OR has_sequence_privilege('anon',format('public.%I',seq.name),'SELECT')
       OR has_sequence_privilege('anon',format('public.%I',seq.name),'UPDATE')
  ) THEN
    RAISE EXCEPTION 'FAIL: anon retains privilege on a public sequence';
  END IF;

  -- Authenticated has no access to the PPDB/server-managed sequences or the
  -- two trigger-managed history sequences; it retains USAGE only for the two
  -- identity sequences behind tables where direct INSERT is granted.
  IF EXISTS (
    SELECT 1
    FROM (VALUES
      ('admission_application_number_seq'),
      ('admission_status_events_id_seq'),
      ('attendance_entry_history_id_seq')
    ) seq(name)
    WHERE has_sequence_privilege('authenticated',format('public.%I',seq.name),'USAGE')
       OR has_sequence_privilege('authenticated',format('public.%I',seq.name),'SELECT')
       OR has_sequence_privilege('authenticated',format('public.%I',seq.name),'UPDATE')
  ) THEN
    RAISE EXCEPTION 'FAIL: authenticated retains access to a server-managed sequence';
  END IF;
  IF NOT has_sequence_privilege('authenticated','public.student_class_history_id_seq','USAGE')
     OR NOT has_sequence_privilege('authenticated','public.student_status_history_id_seq','USAGE')
     OR has_sequence_privilege('authenticated','public.student_class_history_id_seq','SELECT')
     OR has_sequence_privilege('authenticated','public.student_class_history_id_seq','UPDATE')
     OR has_sequence_privilege('authenticated','public.student_status_history_id_seq','SELECT')
     OR has_sequence_privilege('authenticated','public.student_status_history_id_seq','UPDATE') THEN
    RAISE EXCEPTION 'FAIL: authenticated identity sequence privileges are not minimal';
  END IF;
  IF EXISTS (
    SELECT 1
    FROM (VALUES
      ('admission_application_number_seq'),
      ('admission_status_events_id_seq'),
      ('attendance_entry_history_id_seq'),
      ('student_class_history_id_seq'),
      ('student_status_history_id_seq')
    ) seq(name)
    WHERE NOT has_sequence_privilege('service_role',format('public.%I',seq.name),'USAGE')
       OR NOT has_sequence_privilege('service_role',format('public.%I',seq.name),'SELECT')
       OR NOT has_sequence_privilege('service_role',format('public.%I',seq.name),'UPDATE')
  ) THEN
    RAISE EXCEPTION 'FAIL: service_role lost existing sequence privileges';
  END IF;
  IF EXISTS (
    SELECT 1 FROM (VALUES
      ('academic_years'), ('activity_logs'), ('class_groups'), ('permissions'),
      ('role_permissions'), ('roles'), ('student_class_enrollments'),
      ('student_class_history'), ('student_status_history'), ('students'),
      ('user_roles'), ('users')
    ) expected(table_name)
    WHERE has_table_privilege('authenticated', format('public.%I',expected.table_name), 'MAINTAIN')
  ) THEN
    RAISE EXCEPTION 'FAIL: authenticated retained MAINTAIN on a legacy public table';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_default_acl d
    CROSS JOIN LATERAL aclexplode(d.defaclacl) a
    WHERE d.defaclrole='postgres'::regrole AND d.defaclnamespace=0
      AND d.defaclobjtype='f' AND a.grantee=0 AND a.privilege_type='EXECUTE'
  ) THEN
    RAISE EXCEPTION 'FAIL: global PUBLIC EXECUTE default still exists for postgres';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_default_acl d
    JOIN pg_namespace n ON n.oid=d.defaclnamespace
    CROSS JOIN LATERAL aclexplode(d.defaclacl) a
    WHERE d.defaclrole='postgres'::regrole AND n.nspname='extensions'
      AND d.defaclobjtype='f' AND a.grantee=0 AND a.privilege_type='EXECUTE'
  ) THEN
    RAISE EXCEPTION 'FAIL: extensions PUBLIC EXECUTE default was not preserved for postgres';
  END IF;
END $$;

-- Supabase-managed supabase_admin defaults remain broad and cannot be changed by postgres.
-- This fixture asserts that those platform defaults are left untouched.
SET LOCAL ROLE supabase_admin;
CREATE TABLE public.__acl_hardening_test_admin_table (id bigint);
CREATE SEQUENCE public.__acl_hardening_test_admin_seq;
CREATE FUNCTION public.__acl_hardening_test_admin_fn() RETURNS integer
LANGUAGE sql AS 'SELECT 1';
RESET ROLE;

DO $$
BEGIN
  IF NOT has_table_privilege('anon','public.__acl_hardening_test_admin_table','SELECT')
     OR NOT has_table_privilege('authenticated','public.__acl_hardening_test_admin_table','INSERT') THEN
    RAISE EXCEPTION 'FAIL: supabase_admin-managed table defaults were unexpectedly changed';
  END IF;
  IF NOT has_sequence_privilege('anon','public.__acl_hardening_test_admin_seq','USAGE')
     OR NOT has_sequence_privilege('authenticated','public.__acl_hardening_test_admin_seq','UPDATE') THEN
    RAISE EXCEPTION 'FAIL: supabase_admin-managed sequence defaults were unexpectedly changed';
  END IF;
  IF NOT has_function_privilege('anon','public.__acl_hardening_test_admin_fn()','EXECUTE')
     OR NOT has_function_privilege('authenticated','public.__acl_hardening_test_admin_fn()','EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: supabase_admin-managed function defaults were unexpectedly changed';
  END IF;
END $$;

CREATE TABLE public.__acl_hardening_trigger_test (id integer PRIMARY KEY, updated_at timestamptz);
CREATE TRIGGER __acl_hardening_updated_at
BEFORE UPDATE ON public.__acl_hardening_trigger_test
FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
INSERT INTO public.__acl_hardening_trigger_test(id,updated_at) VALUES (1,'2000-01-01');
UPDATE public.__acl_hardening_trigger_test SET id=1 WHERE id=1;

DO $$
BEGIN
  IF (SELECT updated_at FROM public.__acl_hardening_trigger_test WHERE id=1) <= '2000-01-01'::timestamptz THEN
    RAISE EXCEPTION 'FAIL: set_updated_at trigger did not execute';
  END IF;
  IF NOT (SELECT relrowsecurity FROM pg_class WHERE oid='public.__acl_hardening_trigger_test'::regclass) THEN
    RAISE EXCEPTION 'FAIL: rls_auto_enable event trigger did not enable RLS on new table';
  END IF;
END $$;

ROLLBACK;
