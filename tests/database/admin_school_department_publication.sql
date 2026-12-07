\set ON_ERROR_STOP on
\echo 'Verify Admin Sekolah receives the dedicated department publication permission'

BEGIN;

DO $department_publish_role$
DECLARE
  v_role_id uuid;
BEGIN
  SELECT id INTO v_role_id FROM public.roles WHERE slug = 'admin_sekolah';
  IF v_role_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.role_permissions rp
    JOIN public.permissions p ON p.id = rp.permission_id
    WHERE rp.role_id = v_role_id AND p.code = 'departments:publish'
  ) THEN
    RAISE EXCEPTION 'Admin Sekolah is missing departments:publish';
  END IF;
END;
$department_publish_role$;

ROLLBACK;
