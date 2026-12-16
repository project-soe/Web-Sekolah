-- Admin Sekolah manages school-owned teacher and facility records, including
-- whether those records are visible on the public school website.
-- Keep editorial modules and platform administration assigned to their own roles.
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.roles WHERE slug = 'admin_sekolah') THEN
    RAISE EXCEPTION 'Required system role admin_sekolah does not exist';
  END IF;
  IF EXISTS (
    SELECT required.code
    FROM (VALUES ('teachers:publish'), ('facilities:publish')) AS required(code)
    WHERE NOT EXISTS (SELECT 1 FROM public.permissions p WHERE p.code = required.code)
  ) THEN
    RAISE EXCEPTION 'Required teacher/facility publication permission is missing';
  END IF;
END;
$$;

INSERT INTO public.role_permissions (role_id, permission_id)
SELECT r.id, p.id
FROM public.roles r
JOIN public.permissions p ON p.code IN ('teachers:publish', 'facilities:publish')
WHERE r.slug = 'admin_sekolah'
ON CONFLICT (role_id, permission_id) DO NOTHING;
