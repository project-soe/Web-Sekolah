\set ON_ERROR_STOP on
\echo 'Verify Admin Sekolah can publish departments, while other permissions stay scoped'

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
  IF NOT EXISTS (
    SELECT 1 FROM public.role_permissions rp
    JOIN public.permissions p ON p.id = rp.permission_id
    WHERE rp.role_id = v_role_id AND p.code = 'departments:update'
  ) THEN
    RAISE EXCEPTION 'Admin Sekolah is missing departments:update';
  END IF;
END;
$department_publish_role$;

SELECT set_config('request.jwt.claim.sub','50000000-0000-4000-8000-000000000001',true);
SELECT set_config('test.permissions','departments:create,departments:update',true);
SET LOCAL ROLE authenticated;

INSERT INTO public.departments (id,name,slug,is_published)
VALUES ('31000000-0000-4000-8000-000000000001','Jurusan Uji Publikasi','jurusan-uji-publikasi',false);

DO $department_publish_guard$
BEGIN
  BEGIN
    UPDATE public.departments SET is_published = true
    WHERE id = '31000000-0000-4000-8000-000000000001';
    RAISE EXCEPTION 'Publishing without departments:publish unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
END;
$department_publish_guard$;

SELECT set_config('test.permissions','departments:create,departments:update,departments:publish',true);
UPDATE public.departments SET is_published = true
WHERE id = '31000000-0000-4000-8000-000000000001';

DO $department_publish_success$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.departments
    WHERE id = '31000000-0000-4000-8000-000000000001' AND is_published
  ) THEN
    RAISE EXCEPTION 'Admin with departments:publish could not publish the department';
  END IF;
END;
$department_publish_success$;

ROLLBACK;
