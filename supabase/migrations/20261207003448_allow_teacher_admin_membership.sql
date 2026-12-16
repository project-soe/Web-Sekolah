-- Allow teacher accounts to receive additional administrative memberships.
-- Student portal identities remain excluded; the teacher role is preserved.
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
    WHERE ur.user_id = p_user_id
      AND r.slug = 'siswa'
  ) THEN
    RAISE EXCEPTION 'Akun Portal Siswa tidak dapat diberi role admin'
      USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.user_roles(user_id, role_id, assigned_by)
  VALUES (p_user_id, p_role_id, v_actor_id)
  ON CONFLICT (user_id, role_id) DO NOTHING;
END;
$function$;

COMMENT ON FUNCTION public.admin_assign_user_role(uuid, uuid) IS
  'Superadmin-only assignment of admin_sekolah/editor/operator_ppdb to an email-confirmed non-student account; preserves existing teacher membership and does not activate the account.';
