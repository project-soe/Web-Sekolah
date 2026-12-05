BEGIN;

INSERT INTO public.roles (slug, name, is_system) VALUES
  ('admin_sekolah', 'Admin Sekolah', true)
ON CONFLICT (slug) DO NOTHING;

INSERT INTO public.users (id, email, full_name, is_active)
VALUES (
  '73000000-0000-4000-8000-000000000001',
  'activity-log-test@example.invalid',
  'Activity Log Test',
  true
);
INSERT INTO public.user_roles (user_id, role_id)
VALUES (
  '73000000-0000-4000-8000-000000000001',
  (SELECT id FROM public.roles WHERE slug='admin_sekolah')
);

SELECT set_config('request.jwt.claim.sub','73000000-0000-4000-8000-000000000001',true);
SELECT set_config('request.jwt.claim.role','authenticated',true);
SET LOCAL ROLE authenticated;

DO $activity_log_permissions$
DECLARE
  v_denied boolean := false;
BEGIN
  IF has_function_privilege('anon','public.log_activity(text,text,text,text,text,jsonb)','EXECUTE') THEN
    RAISE EXCEPTION 'anon must not execute log_activity';
  END IF;

  PERFORM set_config('test.permissions','school:update',true);
  PERFORM public.log_activity(
    'update','school','School profile updated','school','profile',
    '{"safe":"kept","password":"hidden","token":"hidden"}'::jsonb
  );

  v_denied := false;
  BEGIN
    PERFORM public.log_activity(
      'update','teachers','Forged teacher update','teacher','1',NULL
    );
  EXCEPTION WHEN SQLSTATE '42501' THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'school:update permission forged a teachers activity';
  END IF;

  PERFORM set_config('test.permissions','',true);
  PERFORM public.log_activity('login','auth','User login','user',NULL,NULL);

  v_denied := false;
  BEGIN
    PERFORM public.log_activity('create','auth','Forged auth event','user',NULL,NULL);
  EXCEPTION WHEN SQLSTATE '42501' THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'Non-login auth activity was accepted without permission';
  END IF;

  PERFORM set_config('test.permissions','students:update',true);
  PERFORM public.log_activity('create','student_portal','Student portal invitation created','student',NULL,NULL);

  PERFORM set_config('test.permissions','teacher_accounts:manage',true);
  PERFORM public.log_activity('create','teacher_accounts','Teacher account invitation created','teacher',NULL,NULL);

  PERFORM set_config('test.permissions','admissions:decide',true);
  PERFORM public.log_activity('status_change','admissions','Admission status changed','application',NULL,NULL);

  PERFORM set_config('test.permissions','admissions:documents',true);
  PERFORM public.log_activity('upload','admissions','Admission document uploaded','application',NULL,NULL);

  PERFORM set_config('test.permissions','school:update',true);
  PERFORM public.log_activity('upload','school','School logo uploaded','school','logo',NULL);
  PERFORM public.log_activity('update','settings','School settings updated','settings',NULL,NULL);

  PERFORM set_config('test.permissions','users:assign_roles',true);
  PERFORM public.log_activity('create','users','Admin role assigned','user',NULL,NULL);
  PERFORM public.log_activity('delete','users','Admin role removed','user',NULL,NULL);
END;
$activity_log_permissions$;

RESET ROLE;

DO $activity_log_assertions$
DECLARE
  v_count integer;
  v_changes jsonb;
BEGIN
  SELECT count(*) INTO v_count
  FROM public.activity_logs
  WHERE user_id='73000000-0000-4000-8000-000000000001';
  IF v_count <> 10 THEN
    RAISE EXCEPTION 'Expected 10 authorized activity rows, found %',v_count;
  END IF;

  SELECT changes INTO v_changes
  FROM public.activity_logs
  WHERE user_id='73000000-0000-4000-8000-000000000001'
    AND module='school' AND action='update'
  ORDER BY created_at DESC LIMIT 1;
  IF v_changes ? 'password' OR v_changes ? 'token' OR v_changes->>'safe' <> 'kept' THEN
    RAISE EXCEPTION 'Sensitive activity change fields were not sanitized';
  END IF;
END;
$activity_log_assertions$;

ROLLBACK;
