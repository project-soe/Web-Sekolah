\set ON_ERROR_STOP on
\echo 'Verify Admin Sekolah can publish teacher and facility records without gaining editor/system permissions'

BEGIN;

INSERT INTO public.roles (slug, name, is_system)
VALUES ('admin_sekolah', 'Admin Sekolah', true)
ON CONFLICT (slug) DO NOTHING;

INSERT INTO public.permissions (code, module, action)
VALUES
  ('teachers:publish', 'teachers', 'publish'),
  ('facilities:publish', 'facilities', 'publish'),
  ('news:publish', 'news', 'publish'),
  ('announcements:publish', 'announcements', 'publish'),
  ('galleries:publish', 'galleries', 'publish'),
  ('achievements:publish', 'achievements', 'publish'),
  ('events:publish', 'events', 'publish'),
  ('users:assign_roles', 'users', 'assign_roles'),
  ('backup:run', 'backup', 'run')
ON CONFLICT (code) DO NOTHING;

\i supabase/migrations/20261207160000_grant_admin_school_teacher_facility_publication.sql

DO $admin_school_publication_scope$
DECLARE
  v_role_id uuid;
  missing_permissions text[];
  unexpected_permissions text[];
BEGIN
  SELECT id INTO v_role_id FROM public.roles WHERE slug = 'admin_sekolah';

  SELECT array_agg(required.code)
  INTO missing_permissions
  FROM (VALUES ('teachers:publish'), ('facilities:publish')) AS required(code)
  WHERE NOT EXISTS (
    SELECT 1 FROM public.role_permissions rp
    JOIN public.permissions p ON p.id = rp.permission_id
    WHERE rp.role_id = v_role_id AND p.code = required.code
  );

  IF missing_permissions IS NOT NULL THEN
    RAISE EXCEPTION 'Admin Sekolah is missing publication permissions: %', missing_permissions;
  END IF;

  SELECT array_agg(p.code)
  INTO unexpected_permissions
  FROM public.role_permissions rp
  JOIN public.permissions p ON p.id = rp.permission_id
  WHERE rp.role_id = v_role_id
    AND p.code IN (
      'news:publish','announcements:publish','galleries:publish',
      'achievements:publish','events:publish','users:assign_roles','backup:run'
    );

  IF unexpected_permissions IS NOT NULL THEN
    RAISE EXCEPTION 'Admin Sekolah received permissions outside its scope: %', unexpected_permissions;
  END IF;
END;
$admin_school_publication_scope$;

ROLLBACK;
