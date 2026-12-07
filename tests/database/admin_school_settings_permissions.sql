\set ON_ERROR_STOP on
\echo 'Verify Admin Sekolah receives website settings permissions'

BEGIN;

INSERT INTO public.roles (slug, name, is_system)
VALUES ('admin_sekolah', 'Admin Sekolah', true)
ON CONFLICT (slug) DO NOTHING;

INSERT INTO public.permissions (code, module, action)
VALUES
  ('settings:view', 'settings', 'view'),
  ('settings:update', 'settings', 'update')
ON CONFLICT (code) DO NOTHING;

\i supabase/migrations/20261207120000_grant_admin_school_settings_permissions.sql

DO $admin_settings_permissions$
DECLARE
  v_role_id uuid;
  v_view boolean;
  v_update boolean;
BEGIN
  SELECT id INTO v_role_id FROM public.roles WHERE slug = 'admin_sekolah';

  SELECT EXISTS (
    SELECT 1 FROM public.role_permissions rp
    JOIN public.permissions p ON p.id = rp.permission_id
    WHERE rp.role_id = v_role_id AND p.code = 'settings:view'
  ) INTO v_view;

  SELECT EXISTS (
    SELECT 1 FROM public.role_permissions rp
    JOIN public.permissions p ON p.id = rp.permission_id
    WHERE rp.role_id = v_role_id AND p.code = 'settings:update'
  ) INTO v_update;

  IF NOT v_view OR NOT v_update THEN
    RAISE EXCEPTION 'Admin Sekolah is missing settings:view or settings:update';
  END IF;
END;
$admin_settings_permissions$;

ROLLBACK;
