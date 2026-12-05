-- Remove PostgreSQL 17 MAINTAIN from the authenticated API role.
-- MAINTAIN is an administrative relation privilege, not needed for application CRUD.
REVOKE MAINTAIN ON TABLE
  public.academic_years,
  public.activity_logs,
  public.class_groups,
  public.permissions,
  public.role_permissions,
  public.roles,
  public.student_class_enrollments,
  public.student_class_history,
  public.student_status_history,
  public.students,
  public.user_roles,
  public.users
FROM authenticated;

-- Existing sequence ACLs were broader than required.
-- No API role needs direct access to the PPDB number sequence: the public
-- SECURITY DEFINER submit RPC calls nextval as its owner.
REVOKE ALL PRIVILEGES ON SEQUENCE
  public.admission_application_number_seq
FROM anon, authenticated;

-- These history sequences are used by identity columns on tables where
-- authenticated has direct INSERT privilege. USAGE is sufficient for nextval;
-- SELECT/UPDATE are not required by the application.
REVOKE ALL PRIVILEGES ON SEQUENCE
  public.admission_status_events_id_seq,
  public.attendance_entry_history_id_seq,
  public.student_class_history_id_seq,
  public.student_status_history_id_seq
FROM anon, authenticated;

GRANT USAGE ON SEQUENCE
  public.student_class_history_id_seq,
  public.student_status_history_id_seq
TO authenticated;

-- service_role grants are deliberately untouched.
