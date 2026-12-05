-- CI-only assertions for the manual rollback draft.
-- This runs only against the disposable PostgreSQL fixture after rollback.sql.

BEGIN;

-- Probe functions distinguish a restored built-in global PUBLIC EXECUTE default
-- from an explicit schema-only grant. DDL is rolled back at the end of this test.
CREATE FUNCTION public.__acl_rollback_probe_postgres()
RETURNS integer LANGUAGE sql AS 'SELECT 1';

SET LOCAL ROLE supabase_admin;
CREATE FUNCTION public.__acl_rollback_probe_supabase_admin()
RETURNS integer LANGUAGE sql AS 'SELECT 1';
RESET ROLE;

DO $$
DECLARE
  v_creator text;
  v_grantee text;
  v_privilege text;
BEGIN
  -- Legacy table MAINTAIN restored.
  IF EXISTS (
    SELECT 1 FROM (VALUES
      ('academic_years'), ('activity_logs'), ('class_groups'), ('permissions'),
      ('role_permissions'), ('roles'), ('student_class_enrollments'),
      ('student_class_history'), ('student_status_history'), ('students'),
      ('user_roles'), ('users')
    ) t(name)
    WHERE NOT has_table_privilege('authenticated',format('public.%I',t.name),'MAINTAIN')
  ) THEN
    RAISE EXCEPTION 'ROLLBACK FAIL: authenticated MAINTAIN was not restored';
  END IF;

  -- All five sequence privileges for anon/authenticated restored.
  IF EXISTS (
    SELECT 1 FROM (VALUES
      ('admission_application_number_seq'),
      ('admission_status_events_id_seq'),
      ('attendance_entry_history_id_seq'),
      ('student_class_history_id_seq'),
      ('student_status_history_id_seq')
    ) s(name)
    WHERE NOT has_sequence_privilege('anon',format('public.%I',s.name),'USAGE')
       OR NOT has_sequence_privilege('anon',format('public.%I',s.name),'SELECT')
       OR NOT has_sequence_privilege('anon',format('public.%I',s.name),'UPDATE')
       OR NOT has_sequence_privilege('authenticated',format('public.%I',s.name),'USAGE')
       OR NOT has_sequence_privilege('authenticated',format('public.%I',s.name),'SELECT')
       OR NOT has_sequence_privilege('authenticated',format('public.%I',s.name),'UPDATE')
  ) THEN
    RAISE EXCEPTION 'ROLLBACK FAIL: original API sequence privileges were not restored';
  END IF;

  -- Routine ACLs restored to the audited state.
  IF NOT has_function_privilege('anon','public.has_permission(text)','EXECUTE')
     OR NOT has_function_privilege('anon','public.rls_auto_enable()','EXECUTE')
     OR NOT has_function_privilege('authenticated','public.rls_auto_enable()','EXECUTE')
     OR NOT has_function_privilege('anon','public.set_updated_at()','EXECUTE')
     OR NOT has_function_privilege('authenticated','public.set_updated_at()','EXECUTE')
     OR EXISTS (
       SELECT 1 FROM pg_proc p
       JOIN pg_namespace n ON n.oid=p.pronamespace
       CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a
       WHERE n.nspname='public' AND p.proname='has_permission'
         AND a.grantee=0 AND a.privilege_type='EXECUTE'
     )
     OR NOT EXISTS (
       SELECT 1 FROM pg_proc p
       JOIN pg_namespace n ON n.oid=p.pronamespace
       CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a
       WHERE n.nspname='public' AND p.proname='rls_auto_enable'
         AND a.grantee=0 AND a.privilege_type='EXECUTE'
     )
     OR NOT EXISTS (
       SELECT 1 FROM pg_proc p
       JOIN pg_namespace n ON n.oid=p.pronamespace
       CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a
       WHERE n.nspname='public' AND p.proname='set_updated_at'
         AND a.grantee=0 AND a.privilege_type='EXECUTE'
     ) THEN
    RAISE EXCEPTION 'ROLLBACK FAIL: original routine EXECUTE privileges were not restored';
  END IF;

  -- Global PUBLIC EXECUTE is PostgreSQL's built-in baseline and may be
  -- represented by the absence of a pg_default_acl row. Verify effective
  -- behavior by creating a function as each creator role.
  IF NOT EXISTS (
    SELECT 1 FROM pg_proc p
    CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a
    WHERE p.proname='__acl_rollback_probe_postgres'
      AND p.proowner='postgres'::regrole
      AND a.grantee=0 AND a.privilege_type='EXECUTE'
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_proc p
    CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a
    WHERE p.proname='__acl_rollback_probe_supabase_admin'
      AND p.proowner='supabase_admin'::regrole
      AND a.grantee=0 AND a.privilege_type='EXECUTE'
  ) THEN
    RAISE EXCEPTION 'ROLLBACK FAIL: global PUBLIC EXECUTE default behavior was not restored';
  END IF;

  FOREACH v_creator IN ARRAY ARRAY['postgres','supabase_admin'] LOOP
    FOREACH v_grantee IN ARRAY ARRAY['anon','authenticated'] LOOP
      IF NOT EXISTS (
        SELECT 1 FROM pg_default_acl d
        CROSS JOIN LATERAL aclexplode(d.defaclacl) a
        WHERE d.defaclrole=v_creator::regrole
          AND d.defaclnamespace='public'::regnamespace
          AND d.defaclobjtype='f'
          AND a.grantee=v_grantee::regrole AND a.privilege_type='EXECUTE'
      ) THEN
        RAISE EXCEPTION 'ROLLBACK FAIL: function default missing for creator %, grantee %',v_creator,v_grantee;
      END IF;
      IF NOT EXISTS (
        SELECT 1 FROM pg_default_acl d
        CROSS JOIN LATERAL aclexplode(d.defaclacl) a
        WHERE d.defaclrole=v_creator::regrole
          AND d.defaclnamespace='public'::regnamespace
          AND d.defaclobjtype='S'
          AND a.grantee=v_grantee::regrole AND a.privilege_type='USAGE'
      ) OR NOT EXISTS (
        SELECT 1 FROM pg_default_acl d
        CROSS JOIN LATERAL aclexplode(d.defaclacl) a
        WHERE d.defaclrole=v_creator::regrole
          AND d.defaclnamespace='public'::regnamespace
          AND d.defaclobjtype='S'
          AND a.grantee=v_grantee::regrole AND a.privilege_type='SELECT'
      ) OR NOT EXISTS (
        SELECT 1 FROM pg_default_acl d
        CROSS JOIN LATERAL aclexplode(d.defaclacl) a
        WHERE d.defaclrole=v_creator::regrole
          AND d.defaclnamespace='public'::regnamespace
          AND d.defaclobjtype='S'
          AND a.grantee=v_grantee::regrole AND a.privilege_type='UPDATE'
      ) THEN
        RAISE EXCEPTION 'ROLLBACK FAIL: sequence defaults missing for creator %, grantee %',v_creator,v_grantee;
      END IF;
    END LOOP;
  END LOOP;

  -- postgres table defaults were CRUD + MAINTAIN only.
  FOREACH v_privilege IN ARRAY ARRAY['SELECT','INSERT','UPDATE','DELETE','MAINTAIN'] LOOP
    IF NOT EXISTS (
      SELECT 1 FROM pg_default_acl d
      CROSS JOIN LATERAL aclexplode(d.defaclacl) a
      WHERE d.defaclrole='postgres'::regrole
        AND d.defaclnamespace='public'::regnamespace
        AND d.defaclobjtype='r'
        AND a.grantee='anon'::regrole AND a.privilege_type=v_privilege
    ) OR NOT EXISTS (
      SELECT 1 FROM pg_default_acl d
      CROSS JOIN LATERAL aclexplode(d.defaclacl) a
      WHERE d.defaclrole='postgres'::regrole
        AND d.defaclnamespace='public'::regnamespace
        AND d.defaclobjtype='r'
        AND a.grantee='authenticated'::regrole AND a.privilege_type=v_privilege
    ) THEN
      RAISE EXCEPTION 'ROLLBACK FAIL: postgres table default % missing',v_privilege;
    END IF;
  END LOOP;

  -- supabase_admin table defaults were ALL privileges.
  FOREACH v_privilege IN ARRAY ARRAY['SELECT','INSERT','UPDATE','DELETE','MAINTAIN','TRUNCATE','REFERENCES','TRIGGER'] LOOP
    IF NOT EXISTS (
      SELECT 1 FROM pg_default_acl d
      CROSS JOIN LATERAL aclexplode(d.defaclacl) a
      WHERE d.defaclrole='supabase_admin'::regrole
        AND d.defaclnamespace='public'::regnamespace
        AND d.defaclobjtype='r'
        AND a.grantee='anon'::regrole AND a.privilege_type=v_privilege
    ) OR NOT EXISTS (
      SELECT 1 FROM pg_default_acl d
      CROSS JOIN LATERAL aclexplode(d.defaclacl) a
      WHERE d.defaclrole='supabase_admin'::regrole
        AND d.defaclnamespace='public'::regnamespace
        AND d.defaclobjtype='r'
        AND a.grantee='authenticated'::regrole AND a.privilege_type=v_privilege
    ) THEN
      RAISE EXCEPTION 'ROLLBACK FAIL: supabase_admin table default % missing',v_privilege;
    END IF;
  END LOOP;
END $$;

DROP FUNCTION public.__acl_rollback_probe_postgres();
DROP FUNCTION public.__acl_rollback_probe_supabase_admin();
ROLLBACK;
