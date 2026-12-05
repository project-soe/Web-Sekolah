-- Superadmin-only, atomic management of administrative role memberships.
-- Student and teacher roles remain managed by their dedicated onboarding flows.

REVOKE INSERT, UPDATE, DELETE ON TABLE public.user_roles FROM authenticated;

CREATE OR REPLACE FUNCTION public.admin_assign_user_role(
  p_user_id uuid,
  p_role_id uuid
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_actor_id uuid := (SELECT auth.uid());
  v_role_slug text;
  v_deleted_at timestamptz;
  v_email_confirmed_at timestamptz;
BEGIN
  IF v_actor_id IS NULL OR NOT public.has_permission('users:assign_roles') THEN
    RAISE EXCEPTION 'Tidak memiliki izin mengelola keanggotaan admin'
      USING ERRCODE = '42501';
  END IF;

  IF p_user_id IS NULL OR p_role_id IS NULL THEN
    RAISE EXCEPTION 'Akun dan role wajib dipilih' USING ERRCODE = '22023';
  END IF;

  SELECT r.slug INTO v_role_slug
  FROM public.roles r
  WHERE r.id = p_role_id;

  IF v_role_slug IS NULL OR v_role_slug NOT IN ('admin_sekolah', 'editor', 'operator_ppdb') THEN
    RAISE EXCEPTION 'Role ini tidak dapat ditetapkan melalui halaman keanggotaan admin'
      USING ERRCODE = '42501';
  END IF;

  SELECT u.deleted_at, a.email_confirmed_at
  INTO v_deleted_at, v_email_confirmed_at
  FROM public.users u
  JOIN auth.users a ON a.id = u.id
  WHERE u.id = p_user_id
  FOR UPDATE OF u;

  IF NOT FOUND OR v_deleted_at IS NOT NULL THEN
    RAISE EXCEPTION 'Akun tidak ditemukan atau sudah dihapus'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_email_confirmed_at IS NULL THEN
    RAISE EXCEPTION 'Email akun harus diverifikasi sebelum diberi akses admin'
      USING ERRCODE = '42501';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.user_roles ur
    JOIN public.roles r ON r.id = ur.role_id
    WHERE ur.user_id = p_user_id AND r.slug = 'siswa'
  ) THEN
    RAISE EXCEPTION 'Akun Portal Siswa tidak dapat diberi role admin'
      USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.user_roles(user_id, role_id, assigned_by)
  VALUES (p_user_id, p_role_id, v_actor_id)
  ON CONFLICT (user_id, role_id) DO NOTHING;

END;
$function$;

CREATE OR REPLACE FUNCTION public.admin_activate_user_account(
  p_user_id uuid
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_actor_id uuid := (SELECT auth.uid());
  v_deleted_at timestamptz;
  v_email_confirmed_at timestamptz;
BEGIN
  IF v_actor_id IS NULL OR NOT public.has_permission('users:update') THEN
    RAISE EXCEPTION 'Tidak memiliki izin mengaktifkan akun'
      USING ERRCODE = '42501';
  END IF;

  IF p_user_id IS NULL THEN
    RAISE EXCEPTION 'Akun wajib dipilih' USING ERRCODE = '22023';
  END IF;

  SELECT u.deleted_at, a.email_confirmed_at
  INTO v_deleted_at, v_email_confirmed_at
  FROM public.users u
  JOIN auth.users a ON a.id = u.id
  WHERE u.id = p_user_id
  FOR UPDATE OF u;

  IF NOT FOUND OR v_deleted_at IS NOT NULL THEN
    RAISE EXCEPTION 'Akun tidak ditemukan atau sudah dihapus'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_email_confirmed_at IS NULL THEN
    RAISE EXCEPTION 'Email akun harus diverifikasi sebelum diaktifkan'
      USING ERRCODE = '42501';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.user_roles ur
    JOIN public.roles r ON r.id = ur.role_id
    WHERE ur.user_id = p_user_id
      AND r.slug IN ('admin_sekolah', 'editor', 'operator_ppdb')
  ) THEN
    RAISE EXCEPTION 'Akun belum memiliki role admin yang dapat diaktifkan'
      USING ERRCODE = '42501';
  END IF;

  UPDATE public.users
  SET is_active = true
  WHERE id = p_user_id AND is_active IS DISTINCT FROM true;
END;
$function$;

CREATE OR REPLACE FUNCTION public.admin_remove_user_role(
  p_user_id uuid,
  p_role_id uuid
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_actor_id uuid := (SELECT auth.uid());
  v_role_slug text;
BEGIN
  IF v_actor_id IS NULL OR NOT public.has_permission('users:assign_roles') THEN
    RAISE EXCEPTION 'Tidak memiliki izin mengelola keanggotaan admin'
      USING ERRCODE = '42501';
  END IF;

  IF p_user_id IS NULL OR p_role_id IS NULL THEN
    RAISE EXCEPTION 'Akun dan role wajib dipilih' USING ERRCODE = '22023';
  END IF;

  SELECT r.slug INTO v_role_slug
  FROM public.roles r
  WHERE r.id = p_role_id;

  IF v_role_slug IS NULL OR v_role_slug NOT IN ('admin_sekolah', 'editor', 'operator_ppdb') THEN
    RAISE EXCEPTION 'Role ini tidak dapat dicabut melalui halaman keanggotaan admin'
      USING ERRCODE = '42501';
  END IF;

  DELETE FROM public.user_roles
  WHERE user_id = p_user_id AND role_id = p_role_id;

  IF NOT EXISTS (
    SELECT 1 FROM public.user_roles ur WHERE ur.user_id = p_user_id
  ) THEN
    UPDATE public.users SET is_active = false
    WHERE id = p_user_id AND is_active IS DISTINCT FROM false;
  END IF;
END;
$function$;

REVOKE ALL PRIVILEGES ON FUNCTION public.admin_assign_user_role(uuid, uuid)
  FROM PUBLIC, anon;
REVOKE ALL PRIVILEGES ON FUNCTION public.admin_activate_user_account(uuid)
  FROM PUBLIC, anon;
REVOKE ALL PRIVILEGES ON FUNCTION public.admin_remove_user_role(uuid, uuid)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_assign_user_role(uuid, uuid)
  TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.admin_activate_user_account(uuid)
  TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.admin_remove_user_role(uuid, uuid)
  TO authenticated, service_role;

COMMENT ON FUNCTION public.admin_assign_user_role(uuid, uuid) IS
  'Superadmin-only assignment of admin_sekolah/editor/operator_ppdb to an email-confirmed non-student account; does not activate the account.';
COMMENT ON FUNCTION public.admin_activate_user_account(uuid) IS
  'Superadmin-only activation of an email-confirmed account that already has an administrative role.';
COMMENT ON FUNCTION public.admin_remove_user_role(uuid, uuid) IS
  'Superadmin-only removal of admin_sekolah/editor/operator_ppdb; deactivates accounts left without any role.';
