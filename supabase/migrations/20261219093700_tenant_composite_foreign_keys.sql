-- Stage 2D: enforce same-school ownership for relationships between tenant-owned rows.
-- NOT VALID preserves legacy rows during rollout while enforcing new writes and updates.
-- MATCH SIMPLE intentionally permits pre-tenant rows where school_id is still NULL.
-- Existing single-column foreign keys remain in place for backward compatibility.

alter table public.admission_applications
  add constraint admission_applications_department_tenant_fkey
  foreign key (school_id, department_id)
  references public.departments (school_id, id)
  on delete set null (department_id) not valid;

alter table public.admission_document_upload_authorizations
  add constraint admission_document_upload_authorizations_application_tenant_fkey
  foreign key (school_id, application_id)
  references public.admission_applications (school_id, id)
  on delete cascade not valid;

alter table public.admission_documents
  add constraint admission_documents_application_tenant_fkey
  foreign key (school_id, application_id)
  references public.admission_applications (school_id, id)
  on delete cascade not valid;

alter table public.admission_status_events
  add constraint admission_status_events_application_tenant_fkey
  foreign key (school_id, application_id)
  references public.admission_applications (school_id, id)
  on delete cascade not valid;

alter table public.attendance_entries
  add constraint attendance_entries_session_tenant_fkey
  foreign key (school_id, session_id)
  references public.attendance_sessions (school_id, id)
  on delete restrict not valid;

alter table public.attendance_entries
  add constraint attendance_entries_student_tenant_fkey
  foreign key (school_id, student_id)
  references public.students (school_id, id)
  on delete restrict not valid;

alter table public.attendance_entries
  add constraint attendance_entries_enrollment_tenant_fkey
  foreign key (school_id, enrollment_id)
  references public.student_class_enrollments (school_id, id)
  on delete restrict not valid;

alter table public.attendance_entry_history
  add constraint attendance_entry_history_entry_tenant_fkey
  foreign key (school_id, entry_id)
  references public.attendance_entries (school_id, id)
  on delete restrict not valid;

alter table public.attendance_sessions
  add constraint attendance_sessions_academic_year_tenant_fkey
  foreign key (school_id, academic_year_id)
  references public.academic_years (school_id, id)
  on delete restrict not valid;

alter table public.attendance_sessions
  add constraint attendance_sessions_class_group_tenant_fkey
  foreign key (school_id, class_group_id)
  references public.class_groups (school_id, id)
  on delete restrict not valid;

alter table public.class_groups
  add constraint class_groups_academic_year_tenant_fkey
  foreign key (school_id, academic_year_id)
  references public.academic_years (school_id, id)
  on delete restrict not valid;

alter table public.class_groups
  add constraint class_groups_department_tenant_fkey
  foreign key (school_id, department_id)
  references public.departments (school_id, id)
  on delete restrict not valid;

alter table public.class_groups
  add constraint class_groups_homeroom_teacher_tenant_fkey
  foreign key (school_id, homeroom_teacher_id)
  references public.teachers (school_id, id)
  on delete set null (homeroom_teacher_id) not valid;

alter table public.gallery_images
  add constraint gallery_images_gallery_tenant_fkey
  foreign key (school_id, gallery_id)
  references public.galleries (school_id, id)
  on delete cascade not valid;

alter table public.news
  add constraint news_category_tenant_fkey
  foreign key (school_id, category_id)
  references public.news_categories (school_id, id)
  on delete set null (category_id) not valid;

alter table public.student_class_enrollments
  add constraint student_class_enrollments_student_tenant_fkey
  foreign key (school_id, student_id)
  references public.students (school_id, id)
  on delete restrict not valid;

alter table public.student_class_enrollments
  add constraint student_class_enrollments_academic_year_tenant_fkey
  foreign key (school_id, academic_year_id)
  references public.academic_years (school_id, id)
  on delete restrict not valid;

alter table public.student_class_enrollments
  add constraint student_class_enrollments_class_group_tenant_fkey
  foreign key (school_id, class_group_id)
  references public.class_groups (school_id, id)
  on delete restrict not valid;

alter table public.student_class_history
  add constraint student_class_history_student_tenant_fkey
  foreign key (school_id, student_id)
  references public.students (school_id, id)
  on delete restrict not valid;

alter table public.student_class_history
  add constraint student_class_history_academic_year_tenant_fkey
  foreign key (school_id, academic_year_id)
  references public.academic_years (school_id, id)
  on delete restrict not valid;

alter table public.student_class_history
  add constraint student_class_history_enrollment_tenant_fkey
  foreign key (school_id, enrollment_id)
  references public.student_class_enrollments (school_id, id)
  on delete restrict not valid;

alter table public.student_class_history
  add constraint student_class_history_new_class_group_tenant_fkey
  foreign key (school_id, new_class_group_id)
  references public.class_groups (school_id, id)
  on delete restrict not valid;

alter table public.student_class_history
  add constraint student_class_history_old_class_group_tenant_fkey
  foreign key (school_id, old_class_group_id)
  references public.class_groups (school_id, id)
  on delete restrict not valid;

alter table public.student_status_history
  add constraint student_status_history_student_tenant_fkey
  foreign key (school_id, student_id)
  references public.students (school_id, id)
  on delete restrict not valid;

alter table public.student_portal_accounts
  add constraint student_portal_accounts_student_tenant_fkey
  foreign key (school_id, student_id)
  references public.students (school_id, id)
  on delete restrict not valid;

alter table public.student_portal_invitations
  add constraint student_portal_invitations_student_tenant_fkey
  foreign key (school_id, student_id)
  references public.students (school_id, id)
  on delete cascade not valid;

alter table public.teacher_account_invitations
  add constraint teacher_account_invitations_teacher_tenant_fkey
  foreign key (school_id, teacher_id)
  references public.teachers (school_id, id)
  on delete restrict not valid;

alter table public.teacher_user_links
  add constraint teacher_user_links_teacher_tenant_fkey
  foreign key (school_id, teacher_id)
  references public.teachers (school_id, id)
  on delete restrict not valid;

alter table public.students
  add constraint students_department_tenant_fkey
  foreign key (school_id, department_id)
  references public.departments (school_id, id)
  on delete restrict not valid;

alter table public.teachers
  add constraint teachers_department_tenant_fkey
  foreign key (school_id, department_id)
  references public.departments (school_id, id)
  on delete set null (department_id) not valid;
