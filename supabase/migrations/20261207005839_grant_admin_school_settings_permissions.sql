-- Grant the school administrator the website theme settings permissions.
-- This role may manage school-specific content and appearance; platform-level
-- user/role/security controls remain outside this permission set.
INSERT INTO public.permissions (code, module, action)
VALUES
  ('settings:view', 'settings', 'view'),
  ('settings:update', 'settings', 'update')
ON CONFLICT (code) DO NOTHING;

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.roles WHERE slug = 'admin_sekolah') THEN
    RAISE EXCEPTION 'Required system role admin_sekolah does not exist';
  END IF;
END;
$$;

INSERT INTO public.role_permissions (role_id, permission_id)
SELECT r.id, p.id
FROM public.roles r
JOIN public.permissions p
  ON p.code IN ('settings:view', 'settings:update')
WHERE r.slug = 'admin_sekolah'
ON CONFLICT (role_id, permission_id) DO NOTHING;
