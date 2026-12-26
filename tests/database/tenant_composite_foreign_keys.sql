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
-- The minimal database fixture creates departments without its production metadata columns.
-- Supply compatible defaults here so the tenant FK regression can insert realistic rows.
alter table public.departments add column if not exists slug text;
alter table public.departments add column if not exists sort_order integer not null default 0;
alter table public.departments add column if not exists is_published boolean not null default false;
alter table public.departments add column if not exists created_at timestamptz not null default now();
alter table public.departments add column if not exists updated_at timestamptz not null default now();

\i supabase/migrations/20261220061446_tenant_composite_foreign_keys.sql

do $tenant_composite_foreign_key_catalog_assertions$
declare
  expected record;
  v_constraint_oid oid;
  v_child_columns text[];
  v_parent_columns text[];
  v_delete_action text;
  expected_constraints constant text[] := array[
    'admission_applications_department_tenant_fkey',
    'admission_doc_upload_auth_application_tenant_fkey',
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
begin
  for expected in
    select * from (values
      ('admission_applications_department_tenant_fkey','admission_applications','department_id','departments','n'),
      ('admission_doc_upload_auth_application_tenant_fkey','admission_document_upload_authorizations','application_id','admission_applications','c'),
      ('admission_documents_application_tenant_fkey','admission_documents','application_id','admission_applications','c'),
      ('admission_status_events_application_tenant_fkey','admission_status_events','application_id','admission_applications','c'),
      ('attendance_entries_session_tenant_fkey','attendance_entries','session_id','attendance_sessions','r'),
      ('attendance_entries_student_tenant_fkey','attendance_entries','student_id','students','r'),
      ('attendance_entries_enrollment_tenant_fkey','attendance_entries','enrollment_id','student_class_enrollments','r'),
      ('attendance_entry_history_entry_tenant_fkey','attendance_entry_history','entry_id','attendance_entries','r'),
      ('attendance_sessions_academic_year_tenant_fkey','attendance_sessions','academic_year_id','academic_years','r'),
      ('attendance_sessions_class_group_tenant_fkey','attendance_sessions','class_group_id','class_groups','r'),
      ('class_groups_academic_year_tenant_fkey','class_groups','academic_year_id','academic_years','r'),
      ('class_groups_department_tenant_fkey','class_groups','department_id','departments','r'),
      ('class_groups_homeroom_teacher_tenant_fkey','class_groups','homeroom_teacher_id','teachers','n'),
      ('gallery_images_gallery_tenant_fkey','gallery_images','gallery_id','galleries','c'),
      ('news_category_tenant_fkey','news','category_id','news_categories','n'),
      ('student_class_enrollments_student_tenant_fkey','student_class_enrollments','student_id','students','r'),
      ('student_class_enrollments_academic_year_tenant_fkey','student_class_enrollments','academic_year_id','academic_years','r'),
      ('student_class_enrollments_class_group_tenant_fkey','student_class_enrollments','class_group_id','class_groups','r'),
      ('student_class_history_student_tenant_fkey','student_class_history','student_id','students','r'),
      ('student_class_history_academic_year_tenant_fkey','student_class_history','academic_year_id','academic_years','r'),
      ('student_class_history_enrollment_tenant_fkey','student_class_history','enrollment_id','student_class_enrollments','r'),
      ('student_class_history_new_class_group_tenant_fkey','student_class_history','new_class_group_id','class_groups','r'),
      ('student_class_history_old_class_group_tenant_fkey','student_class_history','old_class_group_id','class_groups','r'),
      ('student_status_history_student_tenant_fkey','student_status_history','student_id','students','r'),
      ('student_portal_accounts_student_tenant_fkey','student_portal_accounts','student_id','students','r'),
      ('student_portal_invitations_student_tenant_fkey','student_portal_invitations','student_id','students','c'),
      ('teacher_account_invitations_teacher_tenant_fkey','teacher_account_invitations','teacher_id','teachers','r'),
      ('teacher_user_links_teacher_tenant_fkey','teacher_user_links','teacher_id','teachers','r'),
      ('students_department_tenant_fkey','students','department_id','departments','r'),
      ('teachers_department_tenant_fkey','teachers','department_id','departments','n')
    ) as expected_map(constraint_name,child_table,child_column,parent_table,delete_action)
  loop
    select c.oid,c.confdeltype::text
      into v_constraint_oid,v_delete_action
    from pg_constraint c
    where c.connamespace='public'::regnamespace
      and c.conname=expected.constraint_name
      and c.contype='f'
      and not c.convalidated
      and c.conrelid=format('public.%I',expected.child_table)::regclass
      and c.confrelid=format('public.%I',expected.parent_table)::regclass;

    if v_constraint_oid is null then
      raise exception 'Missing or incorrectly validated tenant FK %',expected.constraint_name;
    end if;

    select array_agg(a.attname::text order by k.ordinality)
      into v_child_columns
    from pg_constraint c
    cross join lateral unnest(c.conkey) with ordinality k(attnum,ordinality)
    join pg_attribute a on a.attrelid=c.conrelid and a.attnum=k.attnum
    where c.oid=v_constraint_oid;

    select array_agg(a.attname::text order by k.ordinality)
      into v_parent_columns
    from pg_constraint c
    cross join lateral unnest(c.confkey) with ordinality k(attnum,ordinality)
    join pg_attribute a on a.attrelid=c.confrelid and a.attnum=k.attnum
    where c.oid=v_constraint_oid;

    if v_child_columns is distinct from array['school_id',expected.child_column]::text[]
      or v_parent_columns is distinct from array['school_id','id']::text[]
      or v_delete_action is distinct from expected.delete_action then
      raise exception 'Tenant FK % has unexpected columns or delete action: child %, parent %, delete %',
        expected.constraint_name,v_child_columns,v_parent_columns,v_delete_action;
    end if;
  end loop;

  if (select count(*) from pg_constraint
      where connamespace='public'::regnamespace
        and conname=any(expected_constraints)
        and contype='f') <> cardinality(expected_constraints) then
    raise exception 'Unexpected count of Stage 2D tenant foreign keys';
  end if;
end;
$tenant_composite_foreign_key_catalog_assertions$;

-- Exercise a real tenant-owned relationship, not only PostgreSQL's generic FK semantics.
-- These fixtures prove that a valid global department_id cannot cross school boundaries
-- once both the child and parent carry non-NULL school_id values.
insert into public.schools (id, slug, name, status) values
  ('b3000000-0000-4000-8000-000000000001', 'fk-school-alpha', 'FK School Alpha', 'active'),
  ('b3000000-0000-4000-8000-000000000002', 'fk-school-beta', 'FK School Beta', 'active');

insert into public.departments (id, name, slug, school_id) values
  ('d3000000-0000-4000-8000-000000000001', 'Alpha Department', 'fk-alpha-dept', 'b3000000-0000-4000-8000-000000000001'),
  ('d3000000-0000-4000-8000-000000000002', 'Beta Department', 'fk-beta-dept', 'b3000000-0000-4000-8000-000000000002');

insert into public.students (id, nis, full_name, gender, department_id, enrollment_year, school_id) values
  ('e3000000-0000-4000-8000-000000000001', 'FK-ALPHA-001', 'Alpha Student', 'male',
   'd3000000-0000-4000-8000-000000000001', 2026, 'b3000000-0000-4000-8000-000000000001'),
  ('e3000000-0000-4000-8000-000000000002', 'FK-BETA-001', 'Beta Student', 'female',
   'd3000000-0000-4000-8000-000000000002', 2026, 'b3000000-0000-4000-8000-000000000002');

do $tenant_real_fk_reject_cross_school$
begin
  begin
    insert into public.students (id, nis, full_name, gender, department_id, enrollment_year, school_id)
    values ('e3000000-0000-4000-8000-000000000003', 'FK-CROSS-001', 'Cross School Student', 'male',
      'd3000000-0000-4000-8000-000000000002', 2026, 'b3000000-0000-4000-8000-000000000001');
    raise exception 'Student in Alpha unexpectedly referenced Beta department';
  exception when foreign_key_violation then null;
  end;

  if exists (select 1 from public.students where id='e3000000-0000-4000-8000-000000000003') then
    raise exception 'Rejected cross-school student insert left a row behind';
  end if;

  if not exists (
    select 1 from public.students
    where id='e3000000-0000-4000-8000-000000000001'
      and school_id='b3000000-0000-4000-8000-000000000001'
      and department_id='d3000000-0000-4000-8000-000000000001'
  ) or not exists (
    select 1 from public.students
    where id='e3000000-0000-4000-8000-000000000002'
      and school_id='b3000000-0000-4000-8000-000000000002'
      and department_id='d3000000-0000-4000-8000-000000000002'
  ) then
    raise exception 'Same-school student/department relationships were not preserved';
  end if;
end;
$tenant_real_fk_reject_cross_school$;

-- MATCH SIMPLE intentionally keeps pre-tenant rows compatible while school_id is NULL.
insert into public.students (id, nis, full_name, gender, department_id, enrollment_year, school_id)
values ('e3000000-0000-4000-8000-000000000004', 'FK-LEGACY-001', 'Legacy Student', 'male',
  'd3000000-0000-4000-8000-000000000002', 2026, null);

do $tenant_real_fk_legacy_compatibility$
begin
  if not exists (
    select 1 from public.students
    where id='e3000000-0000-4000-8000-000000000004'
      and school_id is null
      and department_id='d3000000-0000-4000-8000-000000000002'
  ) then
    raise exception 'Legacy NULL school_id relationship was not preserved';
  end if;
end;
$tenant_real_fk_legacy_compatibility$;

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
