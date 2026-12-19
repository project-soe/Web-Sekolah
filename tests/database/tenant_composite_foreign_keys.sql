\echo '23. Verify Stage 2D same-school composite foreign keys'
-- The focused database suite omits several production relations. Add only the
-- relationship columns needed by this additive migration when those relations
-- are skeletal test fixtures; production schemas already define these columns.
alter table public.admission_applications add column if not exists department_id uuid;
alter table public.admission_document_upload_authorizations add column if not exists application_id uuid;
alter table public.admission_documents add column if not exists application_id uuid;
alter table public.admission_status_events add column if not exists application_id uuid;
alter table public.attendance_entries add column if not exists session_id uuid;
alter table public.attendance_entries add column if not exists student_id uuid;
alter table public.attendance_entries add column if not exists enrollment_id uuid;
alter table public.attendance_entry_history add column if not exists entry_id uuid;
alter table public.attendance_sessions add column if not exists academic_year_id uuid;
alter table public.attendance_sessions add column if not exists class_group_id uuid;
alter table public.class_groups add column if not exists academic_year_id uuid;
alter table public.class_groups add column if not exists department_id uuid;
alter table public.class_groups add column if not exists homeroom_teacher_id uuid;
alter table public.gallery_images add column if not exists gallery_id uuid;
alter table public.news add column if not exists category_id uuid;
alter table public.student_class_enrollments add column if not exists student_id uuid;
alter table public.student_class_enrollments add column if not exists academic_year_id uuid;
alter table public.student_class_enrollments add column if not exists class_group_id uuid;
alter table public.student_class_history add column if not exists student_id uuid;
alter table public.student_class_history add column if not exists academic_year_id uuid;
alter table public.student_class_history add column if not exists enrollment_id uuid;
alter table public.student_class_history add column if not exists new_class_group_id uuid;
alter table public.student_class_history add column if not exists old_class_group_id uuid;
alter table public.student_status_history add column if not exists student_id uuid;
alter table public.student_portal_accounts add column if not exists student_id uuid;
alter table public.student_portal_invitations add column if not exists student_id uuid;
alter table public.teacher_account_invitations add column if not exists teacher_id uuid;
alter table public.teacher_user_links add column if not exists teacher_id uuid;
alter table public.students add column if not exists department_id uuid;
alter table public.teachers add column if not exists department_id uuid;

\i supabase/migrations/20261219093700_tenant_composite_foreign_keys.sql

do $tenant_composite_foreign_key_catalog_assertions$
declare
  expected_constraints text[] := array[
    'admission_applications_department_tenant_fkey',
    'admission_document_upload_authorizations_application_tenant_fkey',
    'admission_documents_application_tenant_fkey',
    'admission_status_events_application_tenant_fkey',
    'attendance_entries_session_tenant_fkey',
    'attendance_entries_student_tenant_fkey',
    'attendance_entries_enrollment_tenant_fkey',
    'attendance_entry_history_entry_tenant_fkey',
    'attendance_sessions_academic_year_tenant_fkey',
    'attendance_sessions_class_group_tenant_fkey',
    'class_groups_academic_year_tenant_fkey',
    'class_groups_department_tenant_fkey',
    'class_groups_homeroom_teacher_tenant_fkey',
    'gallery_images_gallery_tenant_fkey',
    'news_category_tenant_fkey',
    'student_class_enrollments_student_tenant_fkey',
    'student_class_enrollments_academic_year_tenant_fkey',
    'student_class_enrollments_class_group_tenant_fkey',
    'student_class_history_student_tenant_fkey',
    'student_class_history_academic_year_tenant_fkey',
    'student_class_history_enrollment_tenant_fkey',
    'student_class_history_new_class_group_tenant_fkey',
    'student_class_history_old_class_group_tenant_fkey',
    'student_status_history_student_tenant_fkey',
    'student_portal_accounts_student_tenant_fkey',
    'student_portal_invitations_student_tenant_fkey',
    'teacher_account_invitations_teacher_tenant_fkey',
    'teacher_user_links_teacher_tenant_fkey',
    'students_department_tenant_fkey',
    'teachers_department_tenant_fkey'
  ];
  v_count integer;
begin
  select count(*) into v_count
  from pg_constraint
  where connamespace='public'::regnamespace
    and contype='f'
    and conname = any(expected_constraints)
    and not convalidated;

  if v_count <> cardinality(expected_constraints) then
    raise exception 'Expected % NOT VALID tenant foreign keys, found %',
      cardinality(expected_constraints), v_count;
  end if;

  if exists (
    select 1 from pg_constraint
    where connamespace='public'::regnamespace
      and conname = any(expected_constraints)
      and confdeltype not in ('a','r','c','n')
  ) then
    raise exception 'Unexpected delete action on tenant foreign key';
  end if;
end;
$tenant_composite_foreign_key_catalog_assertions$;

-- Exercise PostgreSQL's composite-FK semantics without touching production data.
begin;
create temporary table tenant_fk_parent (
  school_id uuid not null,
  id uuid not null,
  primary key (school_id,id)
);
create temporary table tenant_fk_child (
  school_id uuid,
  parent_id uuid,
  foreign key (school_id,parent_id)
    references tenant_fk_parent(school_id,id)
    on delete set null (parent_id)
);
insert into tenant_fk_parent values
 ('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000011'),
 ('00000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000022');
insert into tenant_fk_child values
 ('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000011'),
 (null,'00000000-0000-0000-0000-000000000022');

do $tenant_composite_fk_reject_cross_school$
begin
  begin
    insert into tenant_fk_child values
      ('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000022');
    raise exception 'Cross-school composite foreign key insert unexpectedly succeeded';
  exception when foreign_key_violation then null;
  end;
end;
$tenant_composite_fk_reject_cross_school$;

delete from tenant_fk_parent
where school_id='00000000-0000-0000-0000-000000000001'
  and id='00000000-0000-0000-0000-000000000011';

do $tenant_composite_fk_preserve_school$
begin
  if not exists (
    select 1 from tenant_fk_child
    where school_id='00000000-0000-0000-0000-000000000001'
      and parent_id is null
  ) then
    raise exception 'ON DELETE SET NULL did not preserve the child school_id';
  end if;
  if not exists (
    select 1 from tenant_fk_child
    where school_id is null
      and parent_id='00000000-0000-0000-0000-000000000022'
  ) then
    raise exception 'Legacy NULL school_id row was not preserved';
  end if;
end;
$tenant_composite_fk_preserve_school$;
rollback;

\echo 'Stage 2D composite tenant foreign key assertions passed.'
