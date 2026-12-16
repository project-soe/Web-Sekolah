-- Admin Sekolah is responsible for managing and publishing school departments.
-- Keep publication as a dedicated permission; do not broaden this role to CMS-wide
-- publishing or platform administration.
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.roles WHERE slug = 'admin_sekolah') THEN
    RAISE EXCEPTION 'Required system role admin_sekolah does not exist';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.permissions WHERE code = 'departments:publish') THEN
    RAISE EXCEPTION 'Required permission departments:publish does not exist';
  END IF;
END;
$$;

INSERT INTO public.role_permissions (role_id, permission_id)
SELECT r.id, p.id
FROM public.roles r
JOIN public.permissions p ON p.code = 'departments:publish'
WHERE r.slug = 'admin_sekolah'
ON CONFLICT (role_id, permission_id) DO NOTHING;
