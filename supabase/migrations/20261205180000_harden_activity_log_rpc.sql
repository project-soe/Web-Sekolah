-- Prevent authenticated users from forging activity-log entries for modules
-- they are not authorized to manage. Login/logout remain available to active
-- users because they are authentication events rather than admin mutations.
CREATE OR REPLACE FUNCTION public.log_activity(
  p_action text,
  p_module text,
  p_summary text,
  p_entity_type text DEFAULT NULL,
  p_entity_id text DEFAULT NULL,
  p_changes jsonb DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_uid uuid := (SELECT auth.uid());
  v_changes jsonb := p_changes;
  v_required_permissions text[];
  v_permission text;
  v_allowed boolean := false;
BEGIN
  IF v_uid IS NULL OR NOT EXISTS (
    SELECT 1
    FROM public.users u
    JOIN public.user_roles ur ON ur.user_id = u.id
    WHERE u.id = v_uid
      AND u.is_active
      AND u.deleted_at IS NULL
  ) THEN
    RAISE EXCEPTION 'Tidak diizinkan' USING ERRCODE = '42501';
  END IF;

  IF p_module = 'auth' AND p_action IN ('login', 'logout') THEN
    v_allowed := true;
  ELSE
    v_required_permissions := CASE
      WHEN p_module = 'student_portal'
        THEN ARRAY['students:update']
      WHEN p_module = 'settings'
        THEN ARRAY['school:update']
      WHEN p_module = 'teacher_accounts'
        THEN ARRAY['teacher_accounts:manage']
      WHEN p_module = 'users' AND p_action IN ('create', 'delete')
        THEN ARRAY['users:assign_roles', 'users:create', 'users:delete']
      WHEN p_module = 'users'
        THEN ARRAY['users:update', 'users:assign_roles']
      WHEN p_module = 'admissions' AND p_action = 'status_change'
        THEN ARRAY['admissions:decide', 'admissions:update']
      WHEN p_module = 'admissions' AND p_action = 'upload'
        THEN ARRAY['admissions:documents']
      WHEN p_module = 'school' AND p_action = 'upload'
        THEN ARRAY['school:update']
      WHEN p_action = 'status_change'
        THEN ARRAY[p_module || ':update']
      WHEN p_action = 'upload'
        THEN ARRAY[p_module || ':create', p_module || ':update']
      WHEN p_action = 'verify'
        THEN ARRAY[p_module || ':verify', p_module || ':update']
      WHEN p_action = 'publish'
        THEN ARRAY[p_module || ':publish', p_module || ':update']
      ELSE ARRAY[p_module || ':' || p_action]
    END;

    FOREACH v_permission IN ARRAY v_required_permissions LOOP
      IF public.has_permission(v_permission) THEN
        v_allowed := true;
        EXIT;
      END IF;
    END LOOP;
  END IF;

  IF NOT v_allowed THEN
    RAISE EXCEPTION 'Tidak memiliki izin mencatat aktivitas untuk modul ini'
      USING ERRCODE = '42501';
  END IF;

  IF v_changes IS NOT NULL AND jsonb_typeof(v_changes) = 'object' THEN
    v_changes := v_changes - ARRAY[
      'password','token','access_token','refresh_token','secret','pin','nik','kk','service_role_key'
    ];
  END IF;

  INSERT INTO public.activity_logs (
    user_id, action, module, entity_type, entity_id, summary, changes
  )
  VALUES (
    v_uid, p_action, p_module, p_entity_type, p_entity_id, p_summary, v_changes
  );
END;
$function$;

REVOKE ALL PRIVILEGES ON FUNCTION public.log_activity(text, text, text, text, text, jsonb)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.log_activity(text, text, text, text, text, jsonb)
  TO authenticated, service_role;

COMMENT ON FUNCTION public.log_activity(text, text, text, text, text, jsonb) IS
  'Writes audit events only when the authenticated actor has a permission for the target module/action; auth login/logout events remain allowed for active users.';
