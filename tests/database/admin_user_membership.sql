\set ON_ERROR_STOP on
\echo '19. Verify superadmin-only admin membership management'

BEGIN;

INSERT INTO public.roles (slug, name, is_system) VALUES
  ('super_admin', 'Super Admin', true),
  ('admin_sekolah', 'Admin Sekolah', true),
  ('editor', 'Editor', true),
  ('operator_ppdb', 'Operator PPDB', true),
  ('siswa', 'Siswa', true),
  ('guru', 'Guru', true)
ON CONFLICT (slug) DO NOTHING;

SELECT set_config('test.role_admin_sekolah_id', (SELECT id::text FROM public.roles WHERE slug='admin_sekolah'), false);
SELECT set_config('test.role_editor_id', (SELECT id::text FROM public.roles WHERE slug='editor'), false);
SELECT set_config('test.role_operator_ppdb_id', (SELECT id::text FROM public.roles WHERE slug='operator_ppdb'), false);
SELECT set_config('test.role_siswa_id', (SELECT id::text FROM public.roles WHERE slug='siswa'), false);
SELECT set_config('test.role_guru_id', (SELECT id::text FROM public.roles WHERE slug='guru'), false);

INSERT INTO auth.users (id, email, email_confirmed_at) VALUES
  ('71000000-0000-4000-8000-000000000001', 'membership-admin@example.test', now()),
  ('71000000-0000-4000-8000-000000000002', 'membership-target@example.test', now()),
  ('71000000-0000-4000-8000-000000000003', 'membership-unconfirmed@example.test', null),
  ('71000000-0000-4000-8000-000000000004', 'membership-student@example.test', now()),
  ('71000000-0000-4000-8000-000000000005', 'membership-teacher@example.test', now())
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.users (id, email, full_name, is_active, deleted_at) VALUES
  ('71000000-0000-4000-8000-000000000001', 'membership-admin@example.test', 'Admin Penguji', true, null),
  ('71000000-0000-4000-8000-000000000002', 'membership-target@example.test', 'Target Admin', false, null),
  ('71000000-0000-4000-8000-000000000003', 'membership-unconfirmed@example.test', 'Email Belum Verifikasi', false, null),
  ('71000000-0000-4000-8000-000000000004', 'membership-student@example.test', 'Akun Siswa', true, null),
  ('71000000-0000-4000-8000-000000000005', 'membership-teacher@example.test', 'Akun Guru', true, null)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.user_roles (user_id, role_id)
VALUES (
  '71000000-0000-4000-8000-000000000004',
  current_setting('test.role_siswa_id')::uuid
)
ON CONFLICT DO NOTHING;

INSERT INTO public.user_roles (user_id, role_id)
VALUES (
  '71000000-0000-4000-8000-000000000005',
  current_setting('test.role_guru_id')::uuid
)
ON CONFLICT DO NOTHING;

DO $membership_grants$
BEGIN
  IF has_function_privilege('anon', 'public.admin_assign_user_role(uuid,uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.admin_activate_user_account(uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.admin_remove_user_role(uuid,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'Anonymous role can execute admin membership RPCs';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.admin_assign_user_role(uuid,uuid)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.admin_activate_user_account(uuid)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.admin_remove_user_role(uuid,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'Authenticated role is missing admin membership RPC execution';
  END IF;
  IF has_table_privilege('authenticated', 'public.user_roles', 'INSERT')
     OR has_table_privilege('authenticated', 'public.user_roles', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.user_roles', 'DELETE') THEN
    RAISE EXCEPTION 'Authenticated retains direct membership DML privileges';
  END IF;
END;
$membership_grants$;

SELECT set_config('request.jwt.claim.sub', '71000000-0000-4000-8000-000000000001', false);
SELECT set_config('test.permissions', 'users:assign_roles,users:update', false);
SET ROLE authenticated;

DO $membership_assign$
DECLARE
  v_failed boolean;
BEGIN
  PERFORM public.admin_assign_user_role(
    '71000000-0000-4000-8000-000000000002',
    current_setting('test.role_admin_sekolah_id')::uuid
  );
  -- Repeating the same assignment must be idempotent.
  PERFORM public.admin_assign_user_role(
    '71000000-0000-4000-8000-000000000002',
    current_setting('test.role_admin_sekolah_id')::uuid
  );

  v_failed := false;
  BEGIN
    PERFORM public.admin_assign_user_role(
      '71000000-0000-4000-8000-000000000003',
      current_setting('test.role_admin_sekolah_id')::uuid
    );
  EXCEPTION WHEN SQLSTATE '42501' THEN
    v_failed := true;
  END;
  IF NOT v_failed THEN
    RAISE EXCEPTION 'Unconfirmed email was allowed to receive admin membership';
  END IF;

  v_failed := false;
  BEGIN
    PERFORM public.admin_assign_user_role(
      '71000000-0000-4000-8000-000000000004',
      current_setting('test.role_admin_sekolah_id')::uuid
    );
  EXCEPTION WHEN SQLSTATE '42501' THEN
    v_failed := true;
  END;
  IF NOT v_failed THEN
    RAISE EXCEPTION 'Student account was allowed to receive admin membership';
  END IF;

  -- A teacher may hold an additional administrative role without losing
  -- the dedicated teacher identity used by the teacher portal.
  PERFORM public.admin_assign_user_role(
    '71000000-0000-4000-8000-000000000005',
    current_setting('test.role_admin_sekolah_id')::uuid
  );

  v_failed := false;
  BEGIN
    PERFORM public.admin_assign_user_role(
      '71000000-0000-4000-8000-000000000002',
      current_setting('test.role_siswa_id')::uuid
    );
  EXCEPTION WHEN SQLSTATE '42501' THEN
    v_failed := true;
  END;
  IF NOT v_failed THEN
    RAISE EXCEPTION 'Student role was allowed through admin membership RPC';
  END IF;
END;
$membership_assign$;

RESET ROLE;

DO $membership_assign_assertions$
BEGIN
  IF (SELECT count(*) FROM public.user_roles
      WHERE user_id='71000000-0000-4000-8000-000000000002'
        AND role_id=current_setting('test.role_admin_sekolah_id')::uuid) <> 1 THEN
    RAISE EXCEPTION 'Admin membership was not inserted exactly once';
  END IF;
  IF (SELECT is_active FROM public.users WHERE id='71000000-0000-4000-8000-000000000002') THEN
    RAISE EXCEPTION 'Admin role assignment unexpectedly activated the account';
  END IF;
  IF EXISTS (SELECT 1 FROM public.user_roles WHERE user_id='71000000-0000-4000-8000-000000000003') THEN
    RAISE EXCEPTION 'Unconfirmed account unexpectedly received a role';
  END IF;
  IF EXISTS (SELECT 1 FROM public.user_roles WHERE user_id='71000000-0000-4000-8000-000000000004'
    AND role_id=current_setting('test.role_admin_sekolah_id')::uuid) THEN
    RAISE EXCEPTION 'Student account unexpectedly received admin role';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.user_roles WHERE user_id='71000000-0000-4000-8000-000000000005'
    AND role_id=current_setting('test.role_admin_sekolah_id')::uuid) THEN
    RAISE EXCEPTION 'Teacher account did not receive the requested additional admin role';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.user_roles WHERE user_id='71000000-0000-4000-8000-000000000005'
    AND role_id=current_setting('test.role_guru_id')::uuid) THEN
    RAISE EXCEPTION 'Teacher identity role was removed while adding admin membership';
  END IF;
END;
$membership_assign_assertions$;

SELECT set_config('request.jwt.claim.sub', '71000000-0000-4000-8000-000000000001', false);
SELECT set_config('test.permissions', 'users:assign_roles,users:update', false);
SET ROLE authenticated;

DO $membership_activate$
DECLARE v_failed boolean := false;
BEGIN
  PERFORM public.admin_activate_user_account(
    '71000000-0000-4000-8000-000000000002'
  );

  BEGIN
    PERFORM public.admin_activate_user_account(
      '71000000-0000-4000-8000-000000000001'
    );
  EXCEPTION WHEN SQLSTATE '42501' THEN
    v_failed := true;
  END;
  IF NOT v_failed THEN
    RAISE EXCEPTION 'Account without an admin role was activated';
  END IF;
END;
$membership_activate$;

RESET ROLE;

DO $membership_activation_assertions$
BEGIN
  IF NOT (SELECT is_active FROM public.users WHERE id='71000000-0000-4000-8000-000000000002') THEN
    RAISE EXCEPTION 'Explicit activation did not activate the confirmed admin account';
  END IF;
END;
$membership_activation_assertions$;

SELECT set_config('request.jwt.claim.sub', '71000000-0000-4000-8000-000000000001', false);
SELECT set_config('test.permissions', 'users:assign_roles,users:update', false);
SET ROLE authenticated;

DO $membership_remove$
DECLARE
  v_failed boolean;
BEGIN
  PERFORM public.admin_assign_user_role(
    '71000000-0000-4000-8000-000000000002',
    current_setting('test.role_editor_id')::uuid
  );
  PERFORM public.admin_remove_user_role(
    '71000000-0000-4000-8000-000000000002',
    current_setting('test.role_admin_sekolah_id')::uuid
  );

END;
$membership_remove$;

RESET ROLE;

DO $membership_remove_assertions$
BEGIN
  IF EXISTS (SELECT 1 FROM public.user_roles
    WHERE user_id='71000000-0000-4000-8000-000000000002'
      AND role_id=current_setting('test.role_admin_sekolah_id')::uuid) THEN
    RAISE EXCEPTION 'Requested admin role was not removed';
  END IF;
  IF NOT (SELECT is_active FROM public.users WHERE id='71000000-0000-4000-8000-000000000002') THEN
    RAISE EXCEPTION 'Account with another remaining role was incorrectly deactivated';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.user_roles WHERE user_id='71000000-0000-4000-8000-000000000002'
    AND role_id=current_setting('test.role_editor_id')::uuid) THEN
    RAISE EXCEPTION 'Remaining editor role was removed unexpectedly';
  END IF;
END;
$membership_remove_assertions$;

SELECT set_config('request.jwt.claim.sub', '71000000-0000-4000-8000-000000000002', false);
SELECT set_config('test.permissions', '', false);
SET ROLE authenticated;
DO $membership_unauthorized$
DECLARE v_failed boolean := false;
BEGIN
  BEGIN
    PERFORM public.admin_assign_user_role(
      '71000000-0000-4000-8000-000000000003',
      current_setting('test.role_operator_ppdb_id')::uuid
    );
  EXCEPTION WHEN SQLSTATE '42501' THEN
    v_failed := true;
  END;
  IF NOT v_failed THEN
    RAISE EXCEPTION 'Non-superadmin account could assign an admin role';
  END IF;

  v_failed := false;
  BEGIN
    PERFORM public.admin_activate_user_account(
      '71000000-0000-4000-8000-000000000002'
    );
  EXCEPTION WHEN SQLSTATE '42501' THEN
    v_failed := true;
  END;
  IF NOT v_failed THEN
    RAISE EXCEPTION 'Non-superadmin account could activate an admin user';
  END IF;
END;
$membership_unauthorized$;
RESET ROLE;

SELECT set_config('request.jwt.claim.sub', '71000000-0000-4000-8000-000000000001', false);
SELECT set_config('test.permissions', 'users:assign_roles,users:update', false);
SET ROLE authenticated;
SELECT public.admin_remove_user_role(
  '71000000-0000-4000-8000-000000000002',
  current_setting('test.role_editor_id')::uuid
);
RESET ROLE;

DO $membership_deactivation_assertions$
BEGIN
  IF (SELECT is_active FROM public.users WHERE id='71000000-0000-4000-8000-000000000002') THEN
    RAISE EXCEPTION 'Account with no remaining roles was not deactivated';
  END IF;
END;
$membership_deactivation_assertions$;

ROLLBACK;
