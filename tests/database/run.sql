\set ON_ERROR_STOP on

\echo '1. Bootstrap isolated Supabase-compatible PostgreSQL fixture'
\i tests/database/bootstrap.sql

\echo '2. Apply student and class migrations'
\i supabase/migrations/20261124250000_students_foundation.sql
\i supabase/migrations/20261124260000_academic_years_and_class_groups.sql
\i supabase/migrations/20261124270000_student_class_enrollment_audit_guard.sql
\i supabase/migrations/20261124280000_atomic_academic_year_activation.sql
\i supabase/migrations/20261124290000_class_capacity_enrollment_guard.sql
\i supabase/migrations/20261124300000_bulk_class_promotion.sql
\i supabase/migrations/20261124310000_bulk_student_graduation.sql
\i supabase/migrations/20261124320000_student_lifecycle_column_guards.sql
\i supabase/migrations/20261124330000_student_transfer_withdrawal.sql
\i supabase/migrations/20261128100000_student_enrollment_permission_guards.sql
\i supabase/migrations/20261124340000_student_portal_account_onboarding.sql
\i supabase/migrations/20261124350000_student_portal_onboarding_account_state_guard.sql
\i supabase/migrations/20261124360000_teacher_account_invitations.sql
\i supabase/migrations/20261127300000_student_portal_invitation_email_binding.sql
\i supabase/migrations/20261127310000_student_portal_registration_identity_normalization.sql
\i supabase/migrations/20261127320000_student_archive.sql
\echo 'Verify archive migration is safe when archived_at already exists'
\i supabase/migrations/20261127320000_student_archive.sql
\i supabase/migrations/20261127330000_student_daily_attendance.sql
\i supabase/migrations/20261128090000_student_attendance_monthly_summary.sql
\i supabase/migrations/20261128110000_harden_attendance_rpc_payload.sql
\i supabase/migrations/20261128120000_admissions_online_intake.sql
\i supabase/migrations/20261129100000_admissions_status_workflow_guard.sql
\i supabase/migrations/20261129110000_admissions_self_service_tracking.sql
\i supabase/migrations/20261129120000_admissions_private_documents.sql
\i supabase/migrations/20261129130000_admissions_status_history.sql
\i supabase/migrations/20261129140000_admissions_rate_limits.sql
\i supabase/migrations/20261129150000_admissions_rate_limit_cleanup.sql
\i supabase/migrations/20261129160000_admissions_applicant_document_upload.sql

\echo '3. Seed deterministic reference rows'
insert into public.users (id) values
  ('50000000-0000-4000-8000-000000000001'),
  ('50000000-0000-4000-8000-000000000002');
insert into public.departments (id)
values ('30000000-0000-4000-8000-000000000001');
insert into public.teachers (id, email)
values ('40000000-0000-4000-8000-000000000001', 'teacher-invite@example.test');

insert into public.academic_years (id, name, start_date, end_date)
values
  ('10000000-0000-4000-8000-000000000001', '2026/2027', '2026-07-01', '2027-06-30'),
  ('10000000-0000-4000-8000-000000000002', '2027/2028', '2027-07-01', '2028-06-30');

insert into public.class_groups (id, academic_year_id, name, grade_level, department_id, homeroom_teacher_id, capacity)
values
  ('20000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000001', 'X TKJ 1', 10, '30000000-0000-4000-8000-000000000001', '40000000-0000-4000-8000-000000000001', 36),
  ('20000000-0000-4000-8000-000000000002', '10000000-0000-4000-8000-000000000001', 'X TKJ 2', 10, '30000000-0000-4000-8000-000000000001', '40000000-0000-4000-8000-000000000001', 2),
  ('20000000-0000-4000-8000-000000000003', '10000000-0000-4000-8000-000000000002', 'XI TKJ 1', 11, '30000000-0000-4000-8000-000000000001', '40000000-0000-4000-8000-000000000001', 1);

\echo '4. Verify grants and RLS deny anonymous/unpermitted reads'
do $$
begin
  if has_table_privilege('anon', 'public.students', 'select') then
    raise exception 'anon unexpectedly has SELECT on students';
  end if;
  if has_table_privilege('authenticated', 'public.students', 'select') is false then
    raise exception 'authenticated is missing the table SELECT grant';
  end if;
  if has_column_privilege('authenticated', 'public.students', 'status', 'INSERT')
    or has_column_privilege('authenticated', 'public.students', 'status', 'UPDATE')
    or has_column_privilege('authenticated', 'public.students', 'graduation_date', 'INSERT')
    or has_column_privilege('authenticated', 'public.students', 'graduation_date', 'UPDATE')
    or has_column_privilege('authenticated', 'public.students', 'created_by', 'INSERT')
    or has_column_privilege('authenticated', 'public.students', 'updated_by', 'UPDATE') then
    raise exception 'authenticated unexpectedly has direct lifecycle/audit column privileges';
  end if;
  if not has_column_privilege('authenticated', 'public.students', 'full_name', 'INSERT')
    or not has_column_privilege('authenticated', 'public.students', 'full_name', 'UPDATE')
    or not has_column_privilege('authenticated', 'public.students', 'email', 'INSERT')
    or not has_column_privilege('authenticated', 'public.students', 'email', 'UPDATE') then
    raise exception 'authenticated is missing expected master-data column privileges, including student email';
  end if;
end;
$$;

select set_config('request.jwt.claim.sub', '50000000-0000-4000-8000-000000000001', false);
select set_config('test.permissions', '', false);
set role authenticated;

do $$
declare
  visible_count integer;
begin
  select count(*) into visible_count from public.students;
  if visible_count <> 0 then
    raise exception 'RLS exposed students without permission: %', visible_count;
  end if;
end;
$$;

select set_config(
  'test.permissions',
  'students:view,students:create,students:update,classes:view,classes:create,classes:update',
  false
);

\echo '5. Verify database-enforced student lifecycle and private access'
do $$
declare
  history_count integer;
  actor_id uuid := '50000000-0000-4000-8000-000000000001';
begin
  insert into public.students (
    id, nis, nisn, full_name, gender, department_id, enrollment_year
  ) values
    ('60000000-0000-4000-8000-000000000001', 'NIS-001', '1234567890', 'Siswa Aktif Satu', 'male',
     '30000000-0000-4000-8000-000000000001', 2026),
    ('60000000-0000-4000-8000-000000000002', 'NIS-002', '1234567891', 'Siswa Tidak Aktif', 'female',
     '30000000-0000-4000-8000-000000000001', 2026),
    ('60000000-0000-4000-8000-000000000003', 'NIS-003', '1234567892', 'Siswa Aktif Dua', 'male',
     '30000000-0000-4000-8000-000000000001', 2026),
    ('60000000-0000-4000-8000-000000000004', 'NIS-004', '1234567893', 'Siswa Aktif Tiga', 'female',
     '30000000-0000-4000-8000-000000000001', 2026),
    ('60000000-0000-4000-8000-000000000005', 'NIS-005', '1234567894', 'Siswa Aktif Empat', 'male',
     '30000000-0000-4000-8000-000000000001', 2026);

  insert into public.students (
    id, nis, nisn, full_name, gender, department_id, enrollment_year
  ) values
    ('60000000-0000-4000-8000-000000000019', 'NIS-019', '9876543219', 'Siswa Uji Kapasitas Satu', 'male',
     '30000000-0000-4000-8000-000000000001', 2026),
    ('60000000-0000-4000-8000-000000000020', 'NIS-020', '9876543220', 'Siswa Uji Kapasitas Dua', 'female',
     '30000000-0000-4000-8000-000000000001', 2026);

  insert into public.class_groups (
    id, academic_year_id, name, grade_level, department_id, homeroom_teacher_id, capacity
  ) values (
    '20000000-0000-4000-8000-000000000007',
    '10000000-0000-4000-8000-000000000002',
    'XI TKJ Concurrency', 11,
    '30000000-0000-4000-8000-000000000001',
    '40000000-0000-4000-8000-000000000001', 1
  );

  if (select count(*) from public.students
      where id between '60000000-0000-4000-8000-000000000001'::uuid and '60000000-0000-4000-8000-000000000005'::uuid
        and status = 'active' and created_by = actor_id) <> 5 then
    raise exception 'Student inserts must default to active and trust auth.uid() for created_by';
  end if;

  select count(*) into history_count
  from public.student_status_history
  where student_id = '60000000-0000-4000-8000-000000000001'
    and new_status = 'active'
    and changed_by = actor_id;
  if history_count <> 1 then
    raise exception 'Student insert did not create the expected status history';
  end if;

  update public.students set notes = 'Perubahan data induk diizinkan'
  where id = '60000000-0000-4000-8000-000000000001';

  begin
    update public.students set status = 'graduated'
    where id = '60000000-0000-4000-8000-000000000001';
    raise exception 'Authenticated direct status update unexpectedly succeeded';
  exception when insufficient_privilege then null;
  end;

  begin
    update public.students set graduation_date = '2026-05-15'
    where id = '60000000-0000-4000-8000-000000000001';
    raise exception 'Authenticated direct graduation-date update unexpectedly succeeded';
  exception when insufficient_privilege then null;
  end;

  begin
    insert into public.students (nis, full_name, gender, enrollment_year, status)
    values ('NIS-DIRECT', 'Status Tidak Sah', 'male', 2026, 'graduated');
    raise exception 'Authenticated direct lifecycle insert unexpectedly succeeded';
  exception when insufficient_privilege then null;
  end;
end;
$$;

reset role;
update public.students set status = 'withdrawn'
where id = '60000000-0000-4000-8000-000000000002';
update public.students set status = 'graduated'
where id = '60000000-0000-4000-8000-000000000001';
update public.students set status = 'active'
where id = '60000000-0000-4000-8000-000000000001';
set role authenticated;

do $$
declare history_count integer;
begin
  select count(*) into history_count
  from public.student_status_history
  where student_id = '60000000-0000-4000-8000-000000000001';
  if history_count <> 3 then
    raise exception 'Expected 3 status history rows, got %', history_count;
  end if;
end;
$$;

\echo '6. Verify enrollment guards, trusted actor metadata, and class history'
do $$
declare
  v_enrollment_id uuid;
  actor_id uuid := '50000000-0000-4000-8000-000000000001';
  spoofed_actor uuid := '50000000-0000-4000-8000-000000000002';
  history_count integer;
  actual_actor uuid;
begin
  insert into public.student_class_enrollments (
    student_id, academic_year_id, class_group_id, assigned_by
  ) values (
    '60000000-0000-4000-8000-000000000001',
    '10000000-0000-4000-8000-000000000001',
    '20000000-0000-4000-8000-000000000001',
    spoofed_actor
  ) returning id into v_enrollment_id;

  select assigned_by into actual_actor
  from public.student_class_enrollments where id = v_enrollment_id;
  if actual_actor is distinct from actor_id then
    raise exception 'assigned_by was not replaced with auth.uid()';
  end if;

  update public.student_class_enrollments
  set class_group_id = '20000000-0000-4000-8000-000000000002'
  where id = v_enrollment_id;

  select count(*) into history_count
  from public.student_class_history
  where student_class_history.enrollment_id = v_enrollment_id;
  if history_count <> 2 then
    raise exception 'Expected insert and transfer history rows, got %', history_count;
  end if;

  if (select enrolled_count from public.class_groups where id = '20000000-0000-4000-8000-000000000001') <> 0
    or (select enrolled_count from public.class_groups where id = '20000000-0000-4000-8000-000000000002') <> 1 then
    raise exception 'Enrollment counter did not follow the class transfer';
  end if;

  insert into public.student_class_enrollments (student_id, academic_year_id, class_group_id)
  values ('60000000-0000-4000-8000-000000000003', '10000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000002');

  begin
    insert into public.student_class_enrollments (student_id, academic_year_id, class_group_id)
    values ('60000000-0000-4000-8000-000000000004', '10000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000002');
    raise exception 'Expected class capacity guard to reject an over-capacity enrollment';
  exception when check_violation then null;
  end;

  begin
    update public.class_groups set capacity = 1
    where id = '20000000-0000-4000-8000-000000000002';
    raise exception 'Expected capacity reduction below current enrollment to be rejected';
  exception when check_violation then null;
  end;

  if (select enrolled_count from public.class_groups where id = '20000000-0000-4000-8000-000000000002') <> 2 then
    raise exception 'Rejected over-capacity operations changed the counter';
  end if;

  update public.class_groups set enrolled_count = 0
  where id = '20000000-0000-4000-8000-000000000002';
  if (select enrolled_count from public.class_groups where id = '20000000-0000-4000-8000-000000000002') <> 2 then
    raise exception 'Direct client update unexpectedly changed the protected enrollment counter';
  end if;

  begin
    update public.student_class_enrollments
    set student_id = '60000000-0000-4000-8000-000000000003'
    where id = v_enrollment_id;
    raise exception 'Expected immutable enrollment identity guard to reject update';
  exception when insufficient_privilege then
    null;
  end;

  begin
    update public.student_class_enrollments
    set assigned_by = spoofed_actor
    where id = v_enrollment_id;
    raise exception 'Expected immutable assigned_by guard to reject update';
  exception when insufficient_privilege then
    null;
  end;

  begin
    insert into public.student_class_enrollments (
      student_id, academic_year_id, class_group_id
    ) values (
      '60000000-0000-4000-8000-000000000003',
      '10000000-0000-4000-8000-000000000001',
      '20000000-0000-4000-8000-000000000003'
    );
    raise exception 'Expected mismatched academic year guard to reject enrollment';
  exception when check_violation then
    null;
  end;

  begin
    insert into public.student_class_enrollments (
      student_id, academic_year_id, class_group_id
    ) values (
      '60000000-0000-4000-8000-000000000002',
      '10000000-0000-4000-8000-000000000001',
      '20000000-0000-4000-8000-000000000001'
    );
    raise exception 'Expected inactive student guard to reject enrollment';
  exception when check_violation then
    null;
  end;
end;
$$;

\echo '6b. Verify individual enrollment writes require view and update permissions'
reset role;
select set_config('request.jwt.claim.sub', '50000000-0000-4000-8000-000000000001', false);
select set_config('test.permissions', 'classes:update,students:update', false);
set role authenticated;
do $$
declare
  affected_rows integer;
begin
  begin
    insert into public.student_class_enrollments (student_id, academic_year_id, class_group_id)
    values ('60000000-0000-4000-8000-000000000004', '10000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000001');
    raise exception 'Enrollment insert unexpectedly succeeded without view permissions';
  exception when insufficient_privilege then null;
  end;
  update public.student_class_enrollments set class_group_id = '20000000-0000-4000-8000-000000000001'
  where student_id = '60000000-0000-4000-8000-000000000001' and academic_year_id = '10000000-0000-4000-8000-000000000001';
  get diagnostics affected_rows = row_count;
  if affected_rows <> 0 then raise exception 'Unauthorized enrollment update affected % rows', affected_rows; end if;
end;
$$;
reset role;
do $$
begin
  if exists (select 1 from public.student_class_enrollments where student_id = '60000000-0000-4000-8000-000000000004' and academic_year_id = '10000000-0000-4000-8000-000000000001') then raise exception 'Unauthorized insert persisted'; end if;
  if not exists (select 1 from public.student_class_enrollments where student_id = '60000000-0000-4000-8000-000000000001' and academic_year_id = '10000000-0000-4000-8000-000000000001' and class_group_id = '20000000-0000-4000-8000-000000000002') then raise exception 'Unauthorized update changed class'; end if;
end;
$$;
\echo '7. Verify atomic academic-year activation and rollback'
do $$
declare
  active_id uuid;
  active_count integer;
begin
  active_id := public.activate_academic_year('10000000-0000-4000-8000-000000000001');
  if active_id <> '10000000-0000-4000-8000-000000000001' then
    raise exception 'Activation returned the wrong academic year';
  end if;

  begin
    perform public.activate_academic_year('10000000-0000-4000-8000-000000000099');
    raise exception 'Expected missing target to raise no_data_found';
  exception when no_data_found then
    null;
  end;

  select count(*) into active_count
  from public.academic_years where is_active;
  if active_count <> 1 then
    raise exception 'Failed activation did not roll back the previous active year';
  end if;

  select id into active_id
  from public.academic_years where is_active;
  if active_id <> '10000000-0000-4000-8000-000000000001' then
    raise exception 'Rollback did not preserve the previously active year';
  end if;

  active_id := public.activate_academic_year('10000000-0000-4000-8000-000000000002');
  if active_id <> '10000000-0000-4000-8000-000000000002' then
    raise exception 'Second activation returned the wrong academic year';
  end if;

  select count(*) into active_count
  from public.academic_years where is_active;
  if active_count <> 1 then
    raise exception 'Expected exactly one active academic year, got %', active_count;
  end if;
end;
$$;

select set_config('test.permissions', 'classes:view,students:view,classes:update', false);
update public.class_groups set capacity = 1 where id = '20000000-0000-4000-8000-000000000003';
select set_config('test.permissions', 'classes:view,students:view', false);
do $$
declare
  active_id uuid;
begin
  begin
    perform public.activate_academic_year('10000000-0000-4000-8000-000000000001');
    raise exception 'Expected activation without classes:update to be rejected';
  exception when insufficient_privilege then
    null;
  end;

  select id into active_id
  from public.academic_years where is_active;
  if active_id <> '10000000-0000-4000-8000-000000000002' then
    raise exception 'Permission denial changed the active academic year';
  end if;
end;
$$;

select set_config('test.permissions', 'classes:view,classes:create,classes:update,students:view,students:create,students:update', false);

\echo 'Verify withdrawal closes active enrollment, releases capacity, and preserves history'
insert into public.students (id, nis, nisn, full_name, gender, department_id, enrollment_year)
values ('60000000-0000-4000-8000-000000000018', 'NIS-018', '9876543218', 'Siswa Uji Withdrawal', 'female', '30000000-0000-4000-8000-000000000001', 2027);
do $$
declare
  v_enrollment_id uuid;
  closed_count integer;
  history_count integer;
  v_actor_id uuid := '50000000-0000-4000-8000-000000000001';
begin
  insert into public.student_class_enrollments (student_id, academic_year_id, class_group_id)
  values (
    '60000000-0000-4000-8000-000000000018',
    '10000000-0000-4000-8000-000000000002',
    '20000000-0000-4000-8000-000000000003'
  ) returning id into v_enrollment_id;

  closed_count := public.transition_student_status(
    '60000000-0000-4000-8000-000000000018', 'withdrawn'
  );
  if closed_count <> 1 then
    raise exception 'Withdrawal should close exactly one active-year enrollment, got %', closed_count;
  end if;

  if (select status from public.students
      where id = '60000000-0000-4000-8000-000000000018') <> 'withdrawn' then
    raise exception 'Withdrawal did not update the student status';
  end if;

  if not exists (
    select 1 from public.student_class_enrollments
    where id = v_enrollment_id and ended_at is not null and ended_by = v_actor_id
  ) then
    raise exception 'Withdrawal did not retain and close the enrollment with the trusted actor';
  end if;

  if (select enrolled_count from public.class_groups
      where id = '20000000-0000-4000-8000-000000000003') <> 0 then
    raise exception 'Withdrawal did not release the class capacity slot';
  end if;

  select count(*) into history_count
  from public.student_class_history where student_class_history.enrollment_id = v_enrollment_id;
  if history_count <> 1 then
    raise exception 'Withdrawal should preserve the original enrollment history, got % rows', history_count;
  end if;

  select count(*) into history_count
  from public.student_status_history
  where student_id = '60000000-0000-4000-8000-000000000018'
    and old_status = 'active' and new_status = 'withdrawn' and changed_by = v_actor_id;
  if history_count <> 1 then
    raise exception 'Withdrawal did not create the expected status audit history';
  end if;

  begin
    perform public.transition_student_status(
      '60000000-0000-4000-8000-000000000018', 'withdrawn'
    );
    raise exception 'Repeated withdrawal unexpectedly succeeded';
  exception when check_violation then
    null;
  end;
end;
$$;

insert into public.academic_years (id, name, start_date, end_date)
values ('10000000-0000-4000-8000-000000000003', '2028/2029', '2028-07-01', '2029-06-30');
insert into public.class_groups (id, academic_year_id, name, grade_level, department_id, homeroom_teacher_id, capacity)
values
  ('20000000-0000-4000-8000-000000000004', '10000000-0000-4000-8000-000000000002', 'XI TKJ 2', 11, '30000000-0000-4000-8000-000000000001', '40000000-0000-4000-8000-000000000001', 3),
  ('20000000-0000-4000-8000-000000000005', '10000000-0000-4000-8000-000000000003', 'XII TKJ 2', 12, '30000000-0000-4000-8000-000000000001', '40000000-0000-4000-8000-000000000001', 2);
insert into public.student_class_enrollments(student_id, academic_year_id, class_group_id)
values
  ('60000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000002', '20000000-0000-4000-8000-000000000004'),
  ('60000000-0000-4000-8000-000000000003', '10000000-0000-4000-8000-000000000002', '20000000-0000-4000-8000-000000000004'),
  ('60000000-0000-4000-8000-000000000005', '10000000-0000-4000-8000-000000000002', '20000000-0000-4000-8000-000000000004');

do $$
declare promoted integer; target_count integer; history_count integer;
begin
  begin
    perform public.promote_class_students('20000000-0000-4000-8000-000000000004','20000000-0000-4000-8000-000000000005');
    raise exception 'Expected capacity limit to roll back the whole promotion';
  exception when check_violation then null;
  end;
  select enrolled_count into target_count from public.class_groups where id='20000000-0000-4000-8000-000000000005';
  if target_count <> 0 then raise exception 'Failed promotion did not roll back target capacity reservations'; end if;
  update public.class_groups set capacity=3 where id='20000000-0000-4000-8000-000000000005';
  promoted := public.promote_class_students('20000000-0000-4000-8000-000000000004','20000000-0000-4000-8000-000000000005');
  if promoted <> 3 then raise exception 'Expected 3 promoted students, got %', promoted; end if;
  select count(*) into target_count from public.student_class_enrollments
  where academic_year_id='10000000-0000-4000-8000-000000000003' and class_group_id='20000000-0000-4000-8000-000000000005';
  if target_count <> 3 then raise exception 'Expected all 3 students in target class, got %', target_count; end if;
  select count(*) into history_count from public.student_class_history
  where academic_year_id='10000000-0000-4000-8000-000000000003' and new_class_group_id='20000000-0000-4000-8000-000000000005';
  if history_count <> 3 then raise exception 'Expected promotion history for all 3 students, got %', history_count; end if;
  begin
    perform public.promote_class_students('20000000-0000-4000-8000-000000000004','20000000-0000-4000-8000-000000000005');
    raise exception 'Expected duplicate target-year placements to be rejected';
  exception when unique_violation then null;
  end;
end;
$$;


-- Additional negative-path coverage for bulk promotion invariants.
insert into public.class_groups (id, academic_year_id, name, grade_level, department_id, homeroom_teacher_id, capacity)
values
  ('20000000-0000-4000-8000-000000000008', '10000000-0000-4000-8000-000000000003', 'XI TKJ Wrong Level', 11,
   '30000000-0000-4000-8000-000000000001', '40000000-0000-4000-8000-000000000001', 10),
  ('20000000-0000-4000-8000-000000000009', '10000000-0000-4000-8000-000000000002', 'XII TKJ Wrong Year', 12,
   '30000000-0000-4000-8000-000000000001', '40000000-0000-4000-8000-000000000001', 10);

do $promotion_guards$
declare target_count integer;
begin
  perform set_config('test.permissions', 'classes:view,students:view,classes:update', false);
  begin
    perform public.promote_class_students(
      '20000000-0000-4000-8000-000000000004',
      '20000000-0000-4000-8000-000000000008'
    );
    raise exception 'Bulk promotion unexpectedly succeeded without students:update';
  exception when insufficient_privilege then null;
  end;

  perform set_config('test.permissions',
    'classes:view,students:view,classes:update,students:update', false);

  begin
    perform public.promote_class_students(
      '20000000-0000-4000-8000-000000000004',
      '20000000-0000-4000-8000-000000000008'
    );
    raise exception 'Bulk promotion unexpectedly accepted a target at the same grade';
  exception when check_violation then null;
  end;

  begin
    perform public.promote_class_students(
      '20000000-0000-4000-8000-000000000004',
      '20000000-0000-4000-8000-000000000009'
    );
    raise exception 'Bulk promotion unexpectedly accepted a target in the same academic year';
  exception when check_violation then null;
  end;

  begin
    perform public.promote_class_students(
      '20000000-0000-4000-8000-000000000001',
      '20000000-0000-4000-8000-000000000003'
    );
    raise exception 'Bulk promotion unexpectedly accepted a source from an inactive academic year';
  exception when check_violation then null;
  end;

  select count(*) into target_count
  from public.student_class_enrollments
  where academic_year_id = '10000000-0000-4000-8000-000000000003'
    and class_group_id = '20000000-0000-4000-8000-000000000005';
  if target_count <> 3 then
    raise exception 'Rejected promotion attempts changed valid target placements: %', target_count;
  end if;

  if exists (
    select 1 from public.student_class_enrollments
    where academic_year_id = '10000000-0000-4000-8000-000000000003'
      and class_group_id = '20000000-0000-4000-8000-000000000008'
  ) then
    raise exception 'Rejected promotion left partial placements in the invalid target class';
  end if;
end;
$promotion_guards$;

\echo '9. Verify atomic bulk graduation for active grade-XII classes'
insert into public.class_groups (id, academic_year_id, name, grade_level, department_id, homeroom_teacher_id, capacity)
values
  ('20000000-0000-4000-8000-000000000006', '10000000-0000-4000-8000-000000000002', 'XII TKJ 1', 12,
   '30000000-0000-4000-8000-000000000001', '40000000-0000-4000-8000-000000000001', 36),
  ('20000000-0000-4000-8000-000000000010', '10000000-0000-4000-8000-000000000001', 'XII TKJ Inactive Year', 12,
   '30000000-0000-4000-8000-000000000001', '40000000-0000-4000-8000-000000000001', 36);
insert into public.students (id, nis, nisn, full_name, gender, department_id, enrollment_year)
values
  ('60000000-0000-4000-8000-000000000006', 'NIS-006', '1234567895', 'Calon Lulusan Satu', 'male', '30000000-0000-4000-8000-000000000001', 2025),
  ('60000000-0000-4000-8000-000000000007', 'NIS-007', '1234567896', 'Calon Lulusan Dua', 'female', '30000000-0000-4000-8000-000000000001', 2025),
  ('60000000-0000-4000-8000-000000000008', 'NIS-008', '1234567897', 'Calon Lulusan Tiga', 'male', '30000000-0000-4000-8000-000000000001', 2025);
insert into public.student_class_enrollments (student_id, academic_year_id, class_group_id)
values
  ('60000000-0000-4000-8000-000000000006', '10000000-0000-4000-8000-000000000002', '20000000-0000-4000-8000-000000000006'),
  ('60000000-0000-4000-8000-000000000007', '10000000-0000-4000-8000-000000000002', '20000000-0000-4000-8000-000000000006'),
  ('60000000-0000-4000-8000-000000000008', '10000000-0000-4000-8000-000000000002', '20000000-0000-4000-8000-000000000006');

do $graduation_guards$
declare
  graduated integer;
  history_count integer;
  still_active integer;
begin
  select count(*) into still_active from public.students
  where id in ('60000000-0000-4000-8000-000000000006','60000000-0000-4000-8000-000000000007','60000000-0000-4000-8000-000000000008')
    and status = 'active';
  if still_active <> 3 then raise exception 'Graduation fixture must start with 3 active students'; end if;

  perform set_config('test.permissions', 'classes:view,students:view,classes:update', false);
  begin
    perform public.graduate_class_students('20000000-0000-4000-8000-000000000006', '2027-05-15');
    raise exception 'Expected graduation without students:update to be rejected';
  exception when insufficient_privilege then null;
  end;
  select count(*) into still_active from public.students
  where id in ('60000000-0000-4000-8000-000000000006','60000000-0000-4000-8000-000000000007','60000000-0000-4000-8000-000000000008')
    and status = 'active' and graduation_date is null;
  if still_active <> 3 then raise exception 'Permission denial changed student lifecycle data'; end if;

  perform set_config('test.permissions', 'classes:view,students:view,classes:update,students:update', false);
  begin
    perform public.graduate_class_students('20000000-0000-4000-8000-000000000004', '2027-05-15');
    raise exception 'Expected a non-XII class to be rejected';
  exception when check_violation then null;
  end;

  begin
    perform public.graduate_class_students('20000000-0000-4000-8000-000000000010', '2027-05-15');
    raise exception 'Expected a class from an inactive academic year to be rejected';
  exception when check_violation then null;
  end;

  begin
    perform public.graduate_class_students('20000000-0000-4000-8000-000000000006', null);
    raise exception 'Expected a null graduation date to be rejected';
  exception when null_value_not_allowed then null;
  end;

  update public.students set birth_date = '2027-06-01'
  where id = '60000000-0000-4000-8000-000000000008';
  begin
    perform public.graduate_class_students('20000000-0000-4000-8000-000000000006', '2027-05-15');
    raise exception 'Expected invalid graduation date to roll back the whole class';
  exception when check_violation then null;
  end;
  select count(*) into still_active from public.students
  where id in ('60000000-0000-4000-8000-000000000006','60000000-0000-4000-8000-000000000007','60000000-0000-4000-8000-000000000008')
    and status = 'active' and graduation_date is null;
  if still_active <> 3 then raise exception 'Failed graduation partially changed student records'; end if;
  select count(*) into history_count from public.student_status_history
  where student_id in ('60000000-0000-4000-8000-000000000006','60000000-0000-4000-8000-000000000007','60000000-0000-4000-8000-000000000008')
    and new_status = 'graduated';
  if history_count <> 0 then raise exception 'Rejected graduation left partial status-history rows'; end if;
  update public.students set birth_date = null
  where id = '60000000-0000-4000-8000-000000000008';

  graduated := public.graduate_class_students('20000000-0000-4000-8000-000000000006', '2027-05-15');
  if graduated <> 3 then raise exception 'Expected 3 graduated students, got %', graduated; end if;
  select count(*) into still_active from public.students
  where id in ('60000000-0000-4000-8000-000000000006','60000000-0000-4000-8000-000000000007','60000000-0000-4000-8000-000000000008')
    and status = 'active';
  if still_active <> 0 then raise exception 'Some active students were not graduated'; end if;
  select count(*) into history_count from public.student_status_history
  where student_id in ('60000000-0000-4000-8000-000000000006','60000000-0000-4000-8000-000000000007','60000000-0000-4000-8000-000000000008')
    and new_status = 'graduated' and changed_by = '50000000-0000-4000-8000-000000000001';
  if history_count <> 3 then raise exception 'Expected 3 graduation status-history rows, got %', history_count; end if;
  if (select count(*) from public.students
      where id in ('60000000-0000-4000-8000-000000000006','60000000-0000-4000-8000-000000000007','60000000-0000-4000-8000-000000000008')
        and graduation_date = '2027-05-15') <> 3 then
    raise exception 'Graduation date was not saved for every student';
  end if;

  begin
    perform public.graduate_class_students('20000000-0000-4000-8000-000000000006', '2027-05-15');
    raise exception 'Expected repeat graduation with no active students to be rejected';
  exception when no_data_found then null;
  end;
  select count(*) into history_count from public.student_status_history
  where student_id in ('60000000-0000-4000-8000-000000000006','60000000-0000-4000-8000-000000000007','60000000-0000-4000-8000-000000000008')
    and new_status = 'graduated';
  if history_count <> 3 then raise exception 'Repeat graduation duplicated status-history rows'; end if;
end;
$graduation_guards$;


\echo '10. Verify transfer/withdrawal closes active placement without deleting history'
select set_config('test.permissions', 'students:view,students:create,students:update,classes:view,classes:update', false);
insert into public.students (id, nis, nisn, full_name, gender, department_id, enrollment_year)
values
  ('60000000-0000-4000-8000-000000000009', 'NIS-009', '1234567898', 'Siswa Pindah', 'male', '30000000-0000-4000-8000-000000000001', 2026),
  ('60000000-0000-4000-8000-000000000010', 'NIS-010', '1234567899', 'Siswa Mengundurkan Diri', 'female', '30000000-0000-4000-8000-000000000001', 2026);
insert into public.student_class_enrollments (student_id, academic_year_id, class_group_id)
values
  ('60000000-0000-4000-8000-000000000009', '10000000-0000-4000-8000-000000000002', '20000000-0000-4000-8000-000000000006'),
  ('60000000-0000-4000-8000-000000000010', '10000000-0000-4000-8000-000000000002', '20000000-0000-4000-8000-000000000006');

do $transfer_test$
declare closed integer; actor_id uuid := '50000000-0000-4000-8000-000000000001';
begin
  if has_column_privilege('authenticated', 'public.student_class_enrollments', 'ended_at', 'UPDATE')
    or has_column_privilege('authenticated', 'public.student_class_enrollments', 'ended_by', 'UPDATE')
    or has_column_privilege('authenticated', 'public.student_class_enrollments', 'updated_by', 'UPDATE') then
    raise exception 'Authenticated clients unexpectedly have direct enrollment closure/audit privileges';
  end if;
  if not has_column_privilege('authenticated', 'public.student_class_enrollments', 'class_group_id', 'UPDATE') then
    raise exception 'Authenticated clients lost permission to move active class placements';
  end if;
  begin
    update public.student_class_enrollments set ended_at = now()
    where student_id = '60000000-0000-4000-8000-000000000009';
    raise exception 'Direct enrollment closure unexpectedly succeeded';
  exception when insufficient_privilege then null;
  end;
  closed := public.transition_student_status('60000000-0000-4000-8000-000000000009', 'transferred');
  if closed <> 1 then raise exception 'Expected one closed placement for transfer, got %', closed; end if;
  closed := public.transition_student_status('60000000-0000-4000-8000-000000000010', 'withdrawn');
  if closed <> 1 then raise exception 'Expected one closed placement for withdrawal, got %', closed; end if;
  if (select count(*) from public.student_class_enrollments
      where student_id in ('60000000-0000-4000-8000-000000000009','60000000-0000-4000-8000-000000000010')
        and ended_at is not null and ended_by = actor_id) <> 2 then
    raise exception 'Transfer/withdrawal did not close both placements with trusted actor metadata';
  end if;
  if (select enrolled_count from public.class_groups where id = '20000000-0000-4000-8000-000000000006') <> 3 then
    raise exception 'Closed placements did not release exactly two class slots';
  end if;
  if (select count(*) from public.student_class_history
      where student_id in ('60000000-0000-4000-8000-000000000009','60000000-0000-4000-8000-000000000010')) <> 2 then
    raise exception 'Placement history was deleted or not retained';
  end if;
  if (select count(*) from public.student_status_history
      where student_id = '60000000-0000-4000-8000-000000000009' and new_status = 'transferred') <> 1
    or (select count(*) from public.student_status_history
      where student_id = '60000000-0000-4000-8000-000000000010' and new_status = 'withdrawn') <> 1 then
    raise exception 'Student status history was not recorded';
  end if;
end;
$transfer_test$;


\echo '11. Verify student portal invitations, self-registration approval, and isolated profile access'
reset role;
insert into public.users (id, email, full_name) values
  ('50000000-0000-4000-8000-000000000003', 'student-invite@example.test', 'Siswa Undangan'),
  ('50000000-0000-4000-8000-000000000004', 'student-self@example.test', 'Siswa Mandiri');
insert into auth.users (id, email) values
  ('50000000-0000-4000-8000-000000000003', 'student-invite@example.test'),
  ('50000000-0000-4000-8000-000000000004', 'student-self@example.test');
insert into public.students (id, nis, full_name, gender, birth_date, enrollment_year)
values
  ('60000000-0000-4000-8000-000000000011', 'PORTAL-INVITE', 'Siswa Undangan', 'male', '2009-01-02', 2026),
  ('60000000-0000-4000-8000-000000000012', 'PORTAL-SELF', 'Siswa Mandiri', 'female', '2009-03-04', 2026);

select set_config('request.jwt.claim.sub', '50000000-0000-4000-8000-000000000001', false);
select set_config('test.permissions', 'students:view,students:update', false);
set role authenticated;
update public.students set email = 'student-invite@example.test'
where id = '60000000-0000-4000-8000-000000000011';
select public.create_student_portal_invitation('60000000-0000-4000-8000-000000000011') as portal_invite_token \gset

reset role;
select set_config('request.jwt.claim.sub', '50000000-0000-4000-8000-000000000003', false);
select set_config('test.permissions', '', false);
set role authenticated;
select public.claim_student_portal_invitation(:'portal_invite_token');

reset role;
do $portal$
begin
  if not (select is_active from public.users where id = '50000000-0000-4000-8000-000000000003') then
    raise exception 'Claimed invitation did not activate the linked user';
  end if;
  if not exists (
    select 1 from public.student_portal_accounts
    where user_id = '50000000-0000-4000-8000-000000000003'
      and student_id = '60000000-0000-4000-8000-000000000011'
  ) then raise exception 'Invitation did not link the expected student'; end if;
  if not exists (
    select 1 from public.user_roles ur join public.roles r on r.id = ur.role_id
    where ur.user_id = '50000000-0000-4000-8000-000000000003' and r.slug = 'siswa'
  ) then raise exception 'Invitation did not assign the restricted student role'; end if;
  if has_table_privilege('authenticated', 'public.student_portal_accounts', 'insert')
    or has_table_privilege('authenticated', 'public.student_portal_registration_requests', 'insert')
    or has_table_privilege('authenticated', 'public.student_portal_invitations', 'insert') then
    raise exception 'Authenticated users unexpectedly have direct portal onboarding write privileges';
  end if;
end;
$portal$;

reset role;
update public.students
set full_name = '  SISWA   MANDIRI  ', nis = ' PORTAL-SELF '
where id = '60000000-0000-4000-8000-000000000012';
select set_config('request.jwt.claim.sub', '50000000-0000-4000-8000-000000000004', false);
select set_config('test.permissions', '', false);
set role authenticated;
select public.submit_student_portal_registration('Siswa Mandiri', 'PORTAL-SELF', '2009-03-04');

reset role;
select set_config('request.jwt.claim.sub', '50000000-0000-4000-8000-000000000001', false);
select set_config('test.permissions', 'students:view,students:update', false);
set role authenticated;
select public.approve_student_portal_registration(id)
from public.student_portal_registration_requests
where user_id = '50000000-0000-4000-8000-000000000004';

reset role;
do $portal$
begin
  if not (select is_active from public.users where id = '50000000-0000-4000-8000-000000000004') then
    raise exception 'Approved self-registration did not activate the user';
  end if;
  if not exists (
    select 1 from public.student_portal_accounts
    where user_id = '50000000-0000-4000-8000-000000000004'
      and student_id = '60000000-0000-4000-8000-000000000012'
  ) then raise exception 'Self-registration did not link the matching student'; end if;
  if (select status from public.student_portal_registration_requests
      where user_id = '50000000-0000-4000-8000-000000000004') <> 'approved' then
    raise exception 'Approved request status was not persisted'; end if;
end;
$portal$;

reset role;
select set_config('request.jwt.claim.sub', '50000000-0000-4000-8000-000000000003', false);
select set_config('test.permissions', 'student_portal:view', false);
set role authenticated;
do $portal$
declare profile jsonb;
begin
  profile := public.my_student_portal_profile();
  if profile ->> 'nis' <> 'PORTAL-INVITE' or profile ->> 'full_name' <> 'Siswa Undangan' then
    raise exception 'Portal profile did not return the linked student safe fields';
  end if;
  if profile ? 'address' or profile ? 'guardian_phone' or profile ? 'notes' or profile ? 'birth_date' then
    raise exception 'Portal profile exposed private student fields';
  end if;
end;
$portal$;

-- Attendance history must be scoped to the linked student and finalized sessions only.
reset role;
insert into public.student_class_enrollments(student_id,academic_year_id,class_group_id,assigned_by)
values ('60000000-0000-4000-8000-000000000011','10000000-0000-4000-8000-000000000001',
 '20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001');
insert into public.attendance_sessions(id,academic_year_id,class_group_id,attendance_date,status,submitted_at,locked_at)
values
 ('70000000-0000-4000-8000-000000000011','10000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001','2099-01-10','submitted',now(),null),
 ('70000000-0000-4000-8000-000000000012','10000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001','2099-01-11','locked',now(),now()),
 ('70000000-0000-4000-8000-000000000013','10000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001','2099-01-12','draft',null,null);
insert into public.attendance_entries(id,session_id,student_id,enrollment_id,status,note)
select
 case s.id
  when '70000000-0000-4000-8000-000000000011' then '80000000-0000-4000-8000-000000000011'::uuid
  when '70000000-0000-4000-8000-000000000012' then '80000000-0000-4000-8000-000000000012'::uuid
  else '80000000-0000-4000-8000-000000000013'::uuid
 end,
 s.id,'60000000-0000-4000-8000-000000000011',en.id,
 case s.id
  when '70000000-0000-4000-8000-000000000011' then 'present'
  when '70000000-0000-4000-8000-000000000012' then 'sick'
  else 'absent'
 end,
 case when s.status='draft' then 'Jangan tampil di portal' else null end
from public.attendance_sessions s
join public.student_class_enrollments en on en.student_id='60000000-0000-4000-8000-000000000011'
 and en.class_group_id=s.class_group_id and en.ended_at is null
where s.id in ('70000000-0000-4000-8000-000000000011','70000000-0000-4000-8000-000000000012','70000000-0000-4000-8000-000000000013');

select set_config('request.jwt.claim.sub','50000000-0000-4000-8000-000000000003',false);
select set_config('test.permissions','student_portal:view',false);
set role authenticated;
do $student_attendance_history$
declare
 v_count integer;
 v_submitted integer;
 v_locked integer;
begin
 select count(*) into v_count from public.my_student_attendance();
 select count(*) into v_submitted from public.my_student_attendance()
 where attendance_date='2099-01-10' and class_name is not null and status='present' and note is null;
 select count(*) into v_locked from public.my_student_attendance()
 where attendance_date='2099-01-11' and class_name is not null and status='sick' and note is null;
 if v_count <> 2 or v_submitted <> 1 or v_locked <> 1 then
  raise exception 'Student attendance history should expose only this student submitted/locked sessions; got count %, submitted %, locked %',
   v_count,v_submitted,v_locked;
 end if;
 if exists (select 1 from public.my_student_attendance() where attendance_date='2099-01-12') then
  raise exception 'Draft attendance unexpectedly appeared in student history';
 end if;
end;
$student_attendance_history$;

reset role;
select set_config('request.jwt.claim.sub','50000000-0000-4000-8000-000000000004',false);
select set_config('test.permissions','student_portal:view',false);
set role authenticated;
do $student_attendance_isolation$
begin
 if exists (select 1 from public.my_student_attendance()) then
  raise exception 'Student portal account unexpectedly read another student attendance history';
 end if;
end;
$student_attendance_isolation$;
reset role;




\echo '12. Verify onboarding rejects Auth accounts that became active before claim or approval'
reset role;
insert into public.users (id, email, full_name, is_active) values
  ('50000000-0000-4000-8000-000000000005', 'already-active-claim@example.test', 'Akun Sudah Aktif', true),
  ('50000000-0000-4000-8000-000000000006', 'already-active-approval@example.test', 'Akun Approval Aktif', false);
insert into auth.users (id, email) values
  ('50000000-0000-4000-8000-000000000005', 'already-active-claim@example.test'),
  ('50000000-0000-4000-8000-000000000006', 'already-active-approval@example.test');
insert into public.students (id, nis, full_name, gender, birth_date, enrollment_year)
values
  ('60000000-0000-4000-8000-000000000013', 'PORTAL-ACTIVE-CLAIM', 'Siswa Akun Aktif', 'male', '2009-05-06', 2026),
  ('60000000-0000-4000-8000-000000000014', 'PORTAL-ACTIVE-APPROVAL', 'Siswa Approval Aktif', 'female', '2009-07-08', 2026);

select set_config('request.jwt.claim.sub', '50000000-0000-4000-8000-000000000001', false);
select set_config('test.permissions', 'students:view,students:update', false);
set role authenticated;
update public.students set email = 'already-active-claim@example.test'
where id = '60000000-0000-4000-8000-000000000013';
select public.create_student_portal_invitation('60000000-0000-4000-8000-000000000013') as active_claim_token \gset
select set_config('test.portal_active_claim_token', :'active_claim_token', false);

reset role;
select set_config('request.jwt.claim.sub', '50000000-0000-4000-8000-000000000005', false);
select set_config('test.permissions', '', false);
set role authenticated;
do $portal_hardening$
begin
  begin
    perform public.claim_student_portal_invitation(current_setting('test.portal_active_claim_token'));
    raise exception 'Active Auth account unexpectedly claimed a student invitation';
  exception when insufficient_privilege then null;
  end;
end;
$portal_hardening$;

reset role;
select set_config('request.jwt.claim.sub', '50000000-0000-4000-8000-000000000006', false);
select set_config('test.permissions', '', false);
set role authenticated;
select public.submit_student_portal_registration(
  'Siswa Approval Aktif', 'PORTAL-ACTIVE-APPROVAL', '2009-07-08'
);

select set_config('request.jwt.claim.sub', '', false);
reset role;
update public.users set is_active = true
where id = '50000000-0000-4000-8000-000000000006';
select set_config('request.jwt.claim.sub', '50000000-0000-4000-8000-000000000001', false);
select set_config('test.permissions', 'students:view,students:update', false);
set role authenticated;
do $portal_hardening$
declare request_id uuid;
begin
  select id into request_id from public.student_portal_registration_requests
  where user_id = '50000000-0000-4000-8000-000000000006';
  begin
    perform public.approve_student_portal_registration(request_id);
    raise exception 'Already-active Auth account unexpectedly passed admin approval';
  exception when insufficient_privilege then null;
  end;
end;
$portal_hardening$;

reset role;
do $portal_hardening$
begin
  if exists (select 1 from public.student_portal_accounts
      where user_id in ('50000000-0000-4000-8000-000000000005','50000000-0000-4000-8000-000000000006')) then
    raise exception 'Rejected active Auth account was unexpectedly linked';
  end if;
  if (select status from public.student_portal_registration_requests
      where user_id = '50000000-0000-4000-8000-000000000006') <> 'pending' then
    raise exception 'Rejected active Auth account request should remain pending';
  end if;
  if exists (select 1 from public.student_portal_invitations
      where student_id = '60000000-0000-4000-8000-000000000013' and claimed_at is not null) then
    raise exception 'Rejected active Auth account consumed the invitation';
  end if;
end;
$portal_hardening$;


\echo '13. Verify teacher invitation, verified email, one-time claim, and private account link'
reset role;
select set_config('request.jwt.claim.sub', '50000000-0000-4000-8000-000000000001', false);
select set_config('test.permissions', 'teacher_accounts:manage', false);
set role authenticated;
select public.create_teacher_account_invitation('40000000-0000-4000-8000-000000000001') as teacher_invite_token \gset
select set_config('test.teacher_invite_token', :'teacher_invite_token', false);

reset role;
set role anon;
do $teacher_validation$
begin
  if not public.validate_teacher_account_invitation(
    current_setting('test.teacher_invite_token'), 'teacher-invite@example.test'
  ) then raise exception 'Valid teacher invitation/email pair was rejected'; end if;
  if public.validate_teacher_account_invitation(
    current_setting('test.teacher_invite_token'), 'wrong-email@example.test'
  ) then raise exception 'Teacher invitation accepted a mismatched email'; end if;
end;
$teacher_validation$;
reset role;
insert into public.users (id, email, full_name, is_active) values
  ('50000000-0000-4000-8000-000000000007', 'teacher-invite@example.test', 'Guru Undangan', false);
insert into auth.users (id, email, email_confirmed_at) values
  ('50000000-0000-4000-8000-000000000007', 'teacher-invite@example.test', now());

select set_config('request.jwt.claim.sub', '50000000-0000-4000-8000-000000000007', false);
select set_config('test.permissions', '', false);
set role authenticated;
do $teacher_preclaim$
begin
  begin
    update public.users set is_active = true
    where id = '50000000-0000-4000-8000-000000000007';
    raise exception 'Unlinked teacher account unexpectedly activated itself';
  exception when insufficient_privilege then null;
  end;
end;
$teacher_preclaim$;
reset role;
do $teacher_preclaim_state$
begin
  if (select is_active from public.users where id = '50000000-0000-4000-8000-000000000007') then
    raise exception 'Rejected pre-claim activation changed the user active state';
  end if;
end;
$teacher_preclaim_state$;

select set_config('request.jwt.claim.sub', '50000000-0000-4000-8000-000000000007', false);
select set_config('test.permissions', '', false);
set role authenticated;
select public.claim_teacher_account_invitation(current_setting('test.teacher_invite_token'));

reset role;
do $teacher_invite$
begin
  if not (select is_active from public.users where id = '50000000-0000-4000-8000-000000000007') then
    raise exception 'Claimed teacher invitation did not activate the account';
  end if;
  if not exists (
    select 1 from public.teacher_user_links
    where teacher_id = '40000000-0000-4000-8000-000000000001'
      and user_id = '50000000-0000-4000-8000-000000000007'
  ) then raise exception 'Teacher invitation did not create the private teacher-user link'; end if;
  if not exists (
    select 1 from public.user_roles ur join public.roles r on r.id = ur.role_id
    where ur.user_id = '50000000-0000-4000-8000-000000000007' and r.slug = 'guru'
  ) then raise exception 'Teacher invitation did not assign the guru role'; end if;
  if has_table_privilege('authenticated', 'public.teacher_user_links', 'insert')
    or has_table_privilege('authenticated', 'public.teacher_account_invitations', 'insert') then
    raise exception 'Authenticated users unexpectedly have direct teacher-link/invitation write privileges';
  end if;
  if (select claimed_at from public.teacher_account_invitations
      where token_hash = extensions.digest(convert_to(current_setting('test.teacher_invite_token'), 'UTF8'), 'sha256')) is null then
    raise exception 'Teacher invitation token was not consumed';
  end if;
end;
$teacher_invite$;

reset role;


reset role;
insert into public.students (id, nis, nisn, full_name, gender, department_id, enrollment_year)
values ('60000000-0000-4000-8000-000000000021', 'ARCHIVE-ENROLL-021', '9876543221',
        'Siswa Uji Arsip dengan Penempatan', 'male',
        '30000000-0000-4000-8000-000000000001', 2026);
insert into public.student_class_enrollments (student_id, academic_year_id, class_group_id)
values ('60000000-0000-4000-8000-000000000021',
        '10000000-0000-4000-8000-000000000002',
        '20000000-0000-4000-8000-000000000003');

select set_config('request.jwt.claim.sub', '50000000-0000-4000-8000-000000000001', false);
select set_config('test.permissions',
  'classes:view,students:view,classes:update,students:update,students:delete', false);
set role authenticated;
do $student_archive_guards$
begin
  begin
    perform public.archive_student('60000000-0000-4000-8000-000000000021');
    raise exception 'Student with an active class placement was unexpectedly archived';
  exception when check_violation then null;
  end;
  begin
    perform public.archive_student('60000000-0000-4000-8000-000000000011');
    raise exception 'Student with a linked Portal account was unexpectedly archived';
  exception when check_violation then null;
  end;
  begin
    perform public.archive_student('60000000-0000-4000-8000-000000000013');
    raise exception 'Student with an unexpired invitation was unexpectedly archived';
  exception when check_violation then null;
  end;
end;
$student_archive_guards$;

-- Close the student's active placement through the lifecycle RPC before archiving.
select public.transition_student_status(
  '60000000-0000-4000-8000-000000000021', 'withdrawn'
);
select set_config('test.permissions', 'students:delete', false);
select public.archive_student('60000000-0000-4000-8000-000000000021');

reset role;
do $student_archive_guards$
begin
  if (select archived_at is null from public.students
      where id = '60000000-0000-4000-8000-000000000021') then
    raise exception 'Student was not archived after its active placement was closed';
  end if;
  if not exists (
    select 1 from public.student_class_enrollments
    where student_id = '60000000-0000-4000-8000-000000000021'
      and ended_at is not null and ended_by = '50000000-0000-4000-8000-000000000001'
  ) then
    raise exception 'Archiving removed or failed to retain the closed enrollment';
  end if;
  if (select enrolled_count from public.class_groups
      where id = '20000000-0000-4000-8000-000000000003') <> 0 then
    raise exception 'Closing the placement did not release the class capacity slot';
  end if;
  if not exists (
    select 1 from public.student_class_history
    where student_id = '60000000-0000-4000-8000-000000000021'
  ) then
    raise exception 'Archiving removed the student class history';
  end if;
end;
$student_archive_guards$;

\echo '13b. Verify teacher invitation revocation, expiry, verified email, and existing-role guards'
reset role;
insert into public.teachers (id, email) values
  ('40000000-0000-4000-8000-000000000002', 'teacher-revoked@example.test'),
  ('40000000-0000-4000-8000-000000000003', 'teacher-expired@example.test'),
  ('40000000-0000-4000-8000-000000000004', 'teacher-unverified@example.test'),
  ('40000000-0000-4000-8000-000000000005', 'teacher-existing-role@example.test');

select set_config('request.jwt.claim.sub', '50000000-0000-4000-8000-000000000001', false);
select set_config('test.permissions', 'teacher_accounts:manage', false);
set role authenticated;
select public.create_teacher_account_invitation('40000000-0000-4000-8000-000000000002') as revoked_teacher_token \gset
select set_config('test.teacher_revoked_token', :'revoked_teacher_token', false);
select public.revoke_teacher_account_invitation('40000000-0000-4000-8000-000000000002');
select public.create_teacher_account_invitation('40000000-0000-4000-8000-000000000003') as expired_teacher_token \gset
select set_config('test.teacher_expired_token', :'expired_teacher_token', false);
select public.create_teacher_account_invitation('40000000-0000-4000-8000-000000000004') as unverified_teacher_token \gset
select set_config('test.teacher_unverified_token', :'unverified_teacher_token', false);
select public.create_teacher_account_invitation('40000000-0000-4000-8000-000000000005') as role_teacher_token \gset
select set_config('test.teacher_role_token', :'role_teacher_token', false);
reset role;

update public.teacher_account_invitations
set expires_at = now() - interval '1 minute'
where token_hash = extensions.digest(
  convert_to(current_setting('test.teacher_expired_token'), 'UTF8'), 'sha256'
);

set role anon;
do $teacher_invitation_invalid$
begin
  if public.validate_teacher_account_invitation(
    current_setting('test.teacher_revoked_token'), 'teacher-revoked@example.test'
  ) then raise exception 'Revoked teacher invitation was still valid'; end if;
  if public.validate_teacher_account_invitation(
    current_setting('test.teacher_expired_token'), 'teacher-expired@example.test'
  ) then raise exception 'Expired teacher invitation was still valid'; end if;
end;
$teacher_invitation_invalid$;
reset role;

insert into public.users (id, email, full_name, is_active) values
  ('50000000-0000-4000-8000-000000000008', 'teacher-revoked@example.test', 'Guru Dicabut', false),
  ('50000000-0000-4000-8000-000000000009', 'teacher-expired@example.test', 'Guru Kedaluwarsa', false),
  ('50000000-0000-4000-8000-000000000010', 'teacher-unverified@example.test', 'Guru Belum Verifikasi', false),
  ('50000000-0000-4000-8000-000000000011', 'teacher-existing-role@example.test', 'Guru Sudah Ber-role', false);
insert into auth.users (id, email, email_confirmed_at) values
  ('50000000-0000-4000-8000-000000000008', 'teacher-revoked@example.test', now()),
  ('50000000-0000-4000-8000-000000000009', 'teacher-expired@example.test', now()),
  ('50000000-0000-4000-8000-000000000010', 'teacher-unverified@example.test', null),
  ('50000000-0000-4000-8000-000000000011', 'teacher-existing-role@example.test', now());
insert into public.roles (slug, name, is_system)
values ('teacher_invitation_test_role', 'Teacher invitation test role', false)
on conflict (slug) do nothing;
insert into public.user_roles (user_id, role_id, assigned_by)
select '50000000-0000-4000-8000-000000000011', id, '50000000-0000-4000-8000-000000000001'
from public.roles where slug = 'teacher_invitation_test_role';
do $teacher_existing_role_seed$
begin
  if not exists (
    select 1 from public.user_roles
    where user_id = '50000000-0000-4000-8000-000000000011'
  ) then
    raise exception 'Existing-role fixture was not inserted';
  end if;
end;
$teacher_existing_role_seed$;

select set_config('request.jwt.claim.sub', '50000000-0000-4000-8000-000000000008', false);
select set_config('test.permissions', '', false);
set role authenticated;
do $teacher_invitation_rejected$
begin
  begin
    perform public.claim_teacher_account_invitation(current_setting('test.teacher_revoked_token'));
    raise exception 'Revoked teacher invitation was unexpectedly claimed';
  exception when no_data_found then null;
  end;
end;
$teacher_invitation_rejected$;
reset role;

select set_config('request.jwt.claim.sub', '50000000-0000-4000-8000-000000000009', false);
select set_config('test.permissions', '', false);
set role authenticated;
do $teacher_invitation_rejected$
begin
  begin
    perform public.claim_teacher_account_invitation(current_setting('test.teacher_expired_token'));
    raise exception 'Expired teacher invitation was unexpectedly claimed';
  exception when no_data_found then null;
  end;
end;
$teacher_invitation_rejected$;
reset role;

select set_config('request.jwt.claim.sub', '50000000-0000-4000-8000-000000000010', false);
select set_config('test.permissions', '', false);
set role authenticated;
do $teacher_invitation_rejected$
begin
  begin
    perform public.claim_teacher_account_invitation(current_setting('test.teacher_unverified_token'));
    raise exception 'Unverified teacher email was unexpectedly accepted';
  exception when insufficient_privilege then null;
  end;
end;
$teacher_invitation_rejected$;
reset role;

select set_config('request.jwt.claim.sub', '50000000-0000-4000-8000-000000000011', false);
select set_config('test.permissions', '', false);
set role authenticated;
do $teacher_existing_role_fixture$
begin
  if auth.uid() is distinct from '50000000-0000-4000-8000-000000000011'::uuid then
    raise exception 'Existing-role fixture JWT subject mismatch: %', auth.uid();
  end if;
end;
$teacher_existing_role_fixture$;

do $teacher_invitation_rejected$
begin
  begin
    perform public.claim_teacher_account_invitation(current_setting('test.teacher_role_token'));
    raise exception 'Account with an existing role unexpectedly claimed a teacher invitation';
  exception when insufficient_privilege then null;
  end;
end;
$teacher_invitation_rejected$;
reset role;

select set_config('request.jwt.claim.sub', '50000000-0000-4000-8000-000000000007', false);
select set_config('test.permissions', '', false);
set role authenticated;
do $teacher_invitation_rejected$
begin
  begin
    perform public.claim_teacher_account_invitation(current_setting('test.teacher_invite_token'));
    raise exception 'Previously claimed teacher invitation was unexpectedly reusable';
  exception when no_data_found then null;
  end;
end;
$teacher_invitation_rejected$;
reset role;

select set_config('request.jwt.claim.sub', '50000000-0000-4000-8000-000000000001', false);
select set_config('test.permissions', 'teacher_accounts:manage', false);
set role authenticated;
do $teacher_invitation_rejected$
begin
  begin
    perform public.create_teacher_account_invitation('40000000-0000-4000-8000-000000000001');
    raise exception 'Already-linked teacher profile unexpectedly received another invitation';
  exception when unique_violation then null;
  end;
end;
$teacher_invitation_rejected$;
reset role;

do $teacher_invitation_rejected$
begin
  if exists (select 1 from public.teacher_user_links
      where teacher_id in ('40000000-0000-4000-8000-000000000002','40000000-0000-4000-8000-000000000003',
                           '40000000-0000-4000-8000-000000000004','40000000-0000-4000-8000-000000000005')) then
    raise exception 'Rejected teacher invitation created an account link';
  end if;
  if exists (select 1 from public.teacher_account_invitations
      where token_hash in (
        extensions.digest(convert_to(current_setting('test.teacher_unverified_token'), 'UTF8'), 'sha256'),
        extensions.digest(convert_to(current_setting('test.teacher_role_token'), 'UTF8'), 'sha256')
      ) and claimed_at is not null) then
    raise exception 'Rejected unverified/existing-role account consumed its invitation';
  end if;
  if (select count(*) from public.teacher_account_invitations
      where token_hash = extensions.digest(convert_to(current_setting('test.teacher_revoked_token'), 'UTF8'), 'sha256')
        and revoked_at is not null and claimed_at is null) <> 1 then
    raise exception 'Revoked invitation state was not retained';
  end if;
end;
$teacher_invitation_rejected$;


\echo '14. Verify safe student archiving and restoration'
reset role;
insert into public.students (id, nis, full_name, gender, enrollment_year)
values ('60000000-0000-4000-8000-000000000015', 'ARCHIVE-001', 'Siswa Arsip', 'male', 2026);

select set_config('request.jwt.claim.sub', '50000000-0000-4000-8000-000000000001', false);
select set_config('test.permissions', 'students:delete', false);
set role authenticated;
select public.archive_student('60000000-0000-4000-8000-000000000015');

reset role;
do $student_archive$
begin
  if (select archived_at is null from public.students where id = '60000000-0000-4000-8000-000000000015') then
    raise exception 'Archive RPC did not mark the student as archived';
  end if;
  if not exists (select 1 from public.student_status_history where student_id = '60000000-0000-4000-8000-000000000015') then
    raise exception 'Archiving unexpectedly removed student status history';
  end if;
end;
$student_archive$;

select set_config('request.jwt.claim.sub', '50000000-0000-4000-8000-000000000001', false);
select set_config('test.permissions', 'students:update', false);
set role authenticated;
select public.restore_archived_student('60000000-0000-4000-8000-000000000015');

reset role;
do $student_archive$
begin
  if (select archived_at is not null from public.students where id = '60000000-0000-4000-8000-000000000015') then
    raise exception 'Restore RPC did not clear archived_at';
  end if;
  if (select count(*) from public.student_status_history where student_id = '60000000-0000-4000-8000-000000000015') <> 1 then
    raise exception 'Restore changed the immutable student status history';
  end if;
end;
$student_archive$;

\echo '15. Verify attendance RPC permissions and private tables'
do $attendance_migration$
begin
 if has_table_privilege('anon','public.attendance_sessions','select')
   or has_table_privilege('authenticated','public.attendance_sessions','select')
   or has_table_privilege('authenticated','public.attendance_entries','insert') then
  raise exception 'Attendance tables unexpectedly expose direct access';
 end if;
 if to_regprocedure('public.my_teacher_attendance_roster(date)') is null
   or to_regprocedure('public.save_class_attendance(uuid,date,jsonb)') is null
   or to_regprocedure('public.submit_class_attendance(uuid)') is null
   or to_regprocedure('public.my_student_attendance()') is null then
  raise exception 'Required attendance RPC is missing';
 end if;
 if not exists (select 1 from public.role_permissions rp join public.roles r on r.id=rp.role_id
   join public.permissions p on p.id=rp.permission_id where r.slug='guru' and p.code='attendance:take') then
  raise exception 'Guru role is missing attendance:take';
 end if;
end;
$attendance_migration$;

\echo '16. Verify monthly attendance summary permissions and aggregation'
reset role;
select set_config('request.jwt.claim.sub', '50000000-0000-4000-8000-000000000001', false);
insert into public.students (id,nis,full_name,gender,enrollment_year)
values
 ('60000000-0000-4000-8000-000000000016','ATT-MONTH-016','Siswa Rekap Hadir','male',2026),
 ('60000000-0000-4000-8000-000000000017','ATT-MONTH-017','Siswa Rekap Alpa','female',2026);
insert into public.student_class_enrollments(student_id,academic_year_id,class_group_id,assigned_by)
values
 ('60000000-0000-4000-8000-000000000016','10000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001'),
 ('60000000-0000-4000-8000-000000000017','10000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001');
insert into public.attendance_sessions(id,academic_year_id,class_group_id,attendance_date,status,submitted_at)
values ('70000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001','2099-02-12','submitted',now());
insert into public.attendance_entries(id,session_id,student_id,enrollment_id,status)
select
 case when st.id='60000000-0000-4000-8000-000000000016' then '80000000-0000-4000-8000-000000000001'::uuid else '80000000-0000-4000-8000-000000000002'::uuid end,
 '70000000-0000-4000-8000-000000000001',st.id,en.id,
 case when st.id='60000000-0000-4000-8000-000000000016' then 'present' else 'absent' end
from public.students st
join public.student_class_enrollments en on en.student_id=st.id
where st.id in ('60000000-0000-4000-8000-000000000016','60000000-0000-4000-8000-000000000017');

-- A draft session in the same month must not affect the finalized monthly summary.
insert into public.attendance_sessions(id,academic_year_id,class_group_id,attendance_date,status)
values ('70000000-0000-4000-8000-000000000002','10000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001','2099-02-13','draft');
insert into public.attendance_entries(id,session_id,student_id,enrollment_id,status)
select
 case when st.id='60000000-0000-4000-8000-000000000016' then '80000000-0000-4000-8000-000000000003'::uuid else '80000000-0000-4000-8000-000000000004'::uuid end,
 '70000000-0000-4000-8000-000000000002',st.id,en.id,
 case when st.id='60000000-0000-4000-8000-000000000016' then 'late' else 'sick' end
from public.students st
join public.student_class_enrollments en on en.student_id=st.id
where st.id in ('60000000-0000-4000-8000-000000000016','60000000-0000-4000-8000-000000000017');

select set_config('test.permissions','attendance:view_all',false);
set role authenticated;
do $attendance_monthly$
declare result record;
begin
 select * into result from public.admin_attendance_monthly_summary('2099-02-01');
 if result.class_group_id <> '20000000-0000-4000-8000-000000000001'
   or result.session_count <> 1 or result.student_day_count <> 2
   or result.present_count <> 1 or result.absent_count <> 1
   or result.late_count <> 0 or result.sick_count <> 0 or result.excused_count <> 0
   or result.attendance_percentage <> 50.00 then
  raise exception 'Monthly attendance aggregation returned unexpected values: %', row_to_json(result);
 end if;
 begin
  perform * from public.admin_attendance_monthly_summary('2099-02-12');
  raise exception 'Monthly attendance RPC accepted a non-first day month parameter';
 exception when invalid_parameter_value then null;
 end;
end
$attendance_monthly$;
reset role;
select set_config('request.jwt.claim.sub','50000000-0000-4000-8000-000000000002',false);
select set_config('test.permissions','',false);
set role authenticated;
do $attendance_monthly_access$
begin
 begin
  perform * from public.admin_attendance_monthly_summary('2026-11-01');
  raise exception 'User without attendance:view_all unexpectedly read monthly summary';
 exception when insufficient_privilege then null;
 end;
end
$attendance_monthly_access$;
reset role;
do $attendance_monthly_grants$
begin
 if has_function_privilege('anon','public.admin_attendance_monthly_summary(date)','execute') then
  raise exception 'anon unexpectedly can execute monthly attendance summary';
 end if;
 if not has_function_privilege('authenticated','public.admin_attendance_monthly_summary(date)','execute') then
  raise exception 'authenticated is missing monthly attendance summary RPC execute';
 end if;
end
$attendance_monthly_grants$;

\echo '15b. Verify attendance teacher draft, submit, admin correction, and lock lifecycle'
reset role;
insert into public.students (id, nis, full_name, gender, enrollment_year)
values
 ('60000000-0000-4000-8000-000000000022','ATT-RPC-022','Siswa Uji Absensi Satu','male',2026),
 ('60000000-0000-4000-8000-000000000023','ATT-RPC-023','Siswa Uji Absensi Dua','female',2026);
insert into public.student_class_enrollments(student_id,academic_year_id,class_group_id,assigned_by)
values
 ('60000000-0000-4000-8000-000000000022','10000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001'),
 ('60000000-0000-4000-8000-000000000023','10000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001');

select set_config('request.jwt.claim.sub','50000000-0000-4000-8000-000000000007',false);
select set_config('test.permissions','attendance:view_own_class,attendance:take,attendance:submit',false);
set role authenticated;
do $attendance_teacher_lifecycle$
declare
 v_session uuid;
 v_roster_count integer;
 v_fixture_count integer;
 v_complete_entries jsonb;
begin
 select count(*),count(*) filter (where r.student_id in (
   '60000000-0000-4000-8000-000000000022','60000000-0000-4000-8000-000000000023'
 ))
 into v_roster_count,v_fixture_count
 from public.my_teacher_attendance_roster((now() at time zone 'Asia/Jakarta')::date - 1) r
 where r.class_group_id='20000000-0000-4000-8000-000000000001';
 if v_fixture_count <> 2 then
  raise exception 'Linked homeroom teacher roster returned % fixture students, expected 2',v_fixture_count;
 end if;
 if v_roster_count < 2 then
  raise exception 'Linked homeroom teacher roster returned only % active students',v_roster_count;
 end if;

 select jsonb_agg(jsonb_build_object(
   'student_id',r.student_id,
   'status',case
     when r.student_id='60000000-0000-4000-8000-000000000023' then 'sick'
     else 'present'
   end,
   'note',case when r.student_id='60000000-0000-4000-8000-000000000023' then 'Surat keterangan' else null end
 ))
 into v_complete_entries
 from public.my_teacher_attendance_roster((now() at time zone 'Asia/Jakarta')::date - 1) r
 where r.class_group_id='20000000-0000-4000-8000-000000000001';

 -- Direct RPC calls must not bypass the payload contract enforced by the server action.
 begin
  perform public.save_class_attendance(
   '20000000-0000-4000-8000-000000000001',
   (now() at time zone 'Asia/Jakarta')::date - 1,
   null
  );
  raise exception 'NULL attendance payload unexpectedly accepted';
 exception when invalid_parameter_value then null;
 end;
 begin
  perform public.save_class_attendance(
   '20000000-0000-4000-8000-000000000001',
   (now() at time zone 'Asia/Jakarta')::date - 1,
   '{"student_id":"60000000-0000-4000-8000-000000000022"}'::jsonb
  );
  raise exception 'Non-array attendance payload unexpectedly accepted';
 exception when invalid_parameter_value then null;
 end;
 begin
  perform public.save_class_attendance(
   '20000000-0000-4000-8000-000000000001',
   (now() at time zone 'Asia/Jakarta')::date - 1,
   jsonb_build_array(
    jsonb_build_object('student_id','60000000-0000-4000-8000-000000000022','status','present'),
    jsonb_build_object('student_id','60000000-0000-4000-8000-000000000022','status','absent')
   )
  );
  raise exception 'Duplicate student entries unexpectedly accepted';
 exception when check_violation then null;
 end;
 begin
  perform public.save_class_attendance(
   '20000000-0000-4000-8000-000000000001',
   (now() at time zone 'Asia/Jakarta')::date - 1,
   jsonb_build_array(jsonb_build_object(
    'student_id','60000000-0000-4000-8000-000000000022','status','unknown'
   ))
  );
  raise exception 'Unknown attendance status unexpectedly accepted';
 exception when check_violation then null;
 end;
 begin
  perform public.save_class_attendance(
   '20000000-0000-4000-8000-000000000001',
   (now() at time zone 'Asia/Jakarta')::date - 1,
   jsonb_build_array(jsonb_build_object(
    'student_id','60000000-0000-4000-8000-000000000022','status','present','note',repeat('x',501)
   ))
  );
  raise exception 'Oversized attendance note unexpectedly accepted';
 exception when invalid_parameter_value then null;
 end;

 v_session:=public.save_class_attendance(
  '20000000-0000-4000-8000-000000000001',
  (now() at time zone 'Asia/Jakarta')::date - 1,
  jsonb_build_array(jsonb_build_object('student_id','60000000-0000-4000-8000-000000000022','status','present'))
 );
 perform set_config('test.attendance_session',v_session::text,false);

 begin
  perform public.submit_class_attendance(v_session);
  raise exception 'Incomplete attendance draft was unexpectedly submitted';
 exception when check_violation then
  if sqlerrm <> 'Semua siswa harus memiliki status sebelum absensi dikirim' then
   raise;
  end if;
 end;

 perform public.save_class_attendance(
  '20000000-0000-4000-8000-000000000001',
  (now() at time zone 'Asia/Jakarta')::date - 1,
  v_complete_entries
 );
 perform public.submit_class_attendance(v_session);

 begin
  perform public.save_class_attendance(
   '20000000-0000-4000-8000-000000000001',
   (now() at time zone 'Asia/Jakarta')::date - 1,
   '[]'::jsonb
  );
  raise exception 'Submitted attendance session unexpectedly accepted teacher edits';
 exception when object_not_in_prerequisite_state then null;
 end;
end
$attendance_teacher_lifecycle$;
reset role;
reset role;

select set_config('request.jwt.claim.sub','50000000-0000-4000-8000-000000000001',false);
select set_config('test.permissions','attendance:view_all,attendance:correct,attendance:lock',false);
set role authenticated;
do $attendance_admin_lifecycle$
declare
 v_session uuid:=current_setting('test.attendance_session')::uuid;
 v_entry uuid;
begin
 select entry_id into v_entry
 from public.my_teacher_attendance_roster((now() at time zone 'Asia/Jakarta')::date - 1) r
 where r.session_id=v_session and r.student_id='60000000-0000-4000-8000-000000000022';
 if v_entry is null then raise exception 'Admin roster RPC did not return the submitted attendance entry'; end if;
 perform public.correct_attendance_entry(v_entry,'late','Datang pukul 07.20','Koreksi berdasarkan bukti piket');

 perform public.set_attendance_session_lock(v_session,true,null);
 begin
  perform public.correct_attendance_entry(v_entry,'present',null,'Koreksi setelah lock');
  raise exception 'Locked attendance session unexpectedly accepted correction';
 exception when object_not_in_prerequisite_state then null;
 end;

 perform public.set_attendance_session_lock(v_session,false,'Dibuka untuk pemeriksaan lanjutan');
end
$attendance_admin_lifecycle$;
reset role;

do $attendance_admin_lifecycle_assertions$
declare
 v_session uuid:=current_setting('test.attendance_session')::uuid;
begin
 if (select status from public.attendance_sessions where id=v_session) <> 'submitted'
   or (select locked_at from public.attendance_sessions where id=v_session) is not null then
  raise exception 'Unlock did not restore submitted attendance session state';
 end if;
 if (select status from public.attendance_entries
     where session_id=v_session and student_id='60000000-0000-4000-8000-000000000022') <> 'late'
   or (select status from public.attendance_entries
     where session_id=v_session and student_id='60000000-0000-4000-8000-000000000023') <> 'sick' then
  raise exception 'Attendance correction or original second entry was not preserved';
 end if;
 if (select count(*) from public.attendance_entry_history
     where entry_id in (select id from public.attendance_entries where session_id=v_session))
    <> (select count(*) + 1 from public.attendance_entries where session_id=v_session) then
  raise exception 'Expected one correction audit and one unlock audit per entry';
 end if;
 if not exists (
  select 1 from public.attendance_entry_history
  where entry_id in (select id from public.attendance_entries where session_id=v_session)
    and old_status='present' and new_status='late'
    and reason='Koreksi berdasarkan bukti piket'
 ) then
  raise exception 'Attendance correction audit did not retain old/new values and reason';
 end if;
end
$attendance_admin_lifecycle_assertions$;

\echo '17. Verify PPDB public intake privacy and review workflow'
reset role;
do $admissions_privileges$
begin
  if has_table_privilege('anon','public.admission_applications','select')
    or has_table_privilege('anon','public.admission_applications','insert')
    or has_table_privilege('authenticated','public.admission_applications','insert') then
    raise exception 'Admission applications unexpectedly expose direct public insert/read';
  end if;
  if not has_function_privilege('anon','public.submit_admission_application(text,text,text,date,text,text,text,text,text,uuid,text)','execute')
    or not has_function_privilege('anon','public.track_admission_application(text,text)','execute') then
    raise exception 'Anonymous role is missing a public admission RPC';
  end if;
  if has_column_privilege('anon','public.admissions_settings','is_open','select') is false then
    raise exception 'Anonymous role cannot read public admission window settings';
  end if;
  if (select is_open from public.admissions_settings where id=true) is distinct from false then
    raise exception 'Admission intake must be closed by default';
  end if;
end;
$admissions_privileges$;

select set_config('request.headers','{"x-real-ip":"203.0.113.10"}',false);
set role anon;
do $admissions_closed$
begin
  begin
    perform public.submit_admission_application(
      'Calon Siswa Uji','male','Bekasi','2010-01-01','SMP Uji',
      'Jalan Pengujian nomor 1','Orang Tua Uji','081234567890',null,null,repeat('a',64)
    );
    raise exception 'Public submission unexpectedly succeeded while admissions are closed';
  exception when sqlstate '55000' then null;
  end;
end;
$admissions_closed$;
reset role;

update public.admissions_settings set is_open=true where id=true;
set role anon;
select public.submit_admission_application(
  'Calon Siswa Uji','male','Bekasi','2010-01-01','SMP Uji',
  'Jalan Pengujian nomor 1','Orang Tua Uji','081234567890',null,null,repeat('a',64)
) as admission_test_number;
-- Three submissions per guardian phone are allowed in the fixed hour window.
select public.submit_admission_application(
  'Calon Siswa Uji Dua','male','Bekasi','2010-01-02','SMP Uji',
  'Jalan Pengujian nomor 2','Orang Tua Uji','081234567890',null,null,repeat('c',64)
);
select public.submit_admission_application(
  'Calon Siswa Uji Tiga','male','Bekasi','2010-01-03','SMP Uji',
  'Jalan Pengujian nomor 3','Orang Tua Uji','081234567890',null,null,repeat('d',64)
);
do $admissions_phone_throttle$
begin
  begin
    perform public.submit_admission_application(
      'Calon Siswa Uji Empat','male','Bekasi','2010-01-04','SMP Uji',
      'Jalan Pengujian nomor 4','Orang Tua Uji','081234567890',null,null,repeat('e',64)
    );
    raise exception 'Fourth submission for the same guardian phone unexpectedly succeeded' using errcode='XX000';
  exception when sqlstate 'P0001' then null;
  end;
end;
$admissions_phone_throttle$;
-- The same network is limited independently of the supplied guardian phone.
select public.submit_admission_application(
  'Calon Siswa Uji Lima','male','Bekasi','2010-01-05','SMP Uji',
  'Jalan Pengujian nomor 5','Orang Tua Lima','081234567895',null,null,repeat('f',64)
);
select public.submit_admission_application(
  'Calon Siswa Uji Enam','male','Bekasi','2010-01-06','SMP Uji',
  'Jalan Pengujian nomor 6','Orang Tua Enam','081234567896',null,null,repeat('1',64)
);
do $admissions_ip_throttle$
begin
  begin
    perform public.submit_admission_application(
      'Calon Siswa Uji Tujuh','male','Bekasi','2010-01-07','SMP Uji',
      'Jalan Pengujian nomor 7','Orang Tua Tujuh','081234567897',null,null,repeat('2',64)
    );
    raise exception 'Sixth successful submission from one IP unexpectedly succeeded' using errcode='XX000';
  exception when sqlstate 'P0001' then null;
  end;
end;
$admissions_ip_throttle$;
do $admissions_anon_read$
begin
  begin
    perform * from public.admission_applications;
    raise exception 'Anonymous role unexpectedly read private admission applications';
  exception when insufficient_privilege then null;
  end;
end;
$admissions_anon_read$;
do $admissions_rate_limit_privacy$
begin
  if has_table_privilege('anon','public.admission_rate_limit_buckets','select')
    or has_table_privilege('anon','public.admission_rate_limit_buckets','insert')
    or has_table_privilege('authenticated','public.admission_rate_limit_buckets','select')
    or has_function_privilege('anon','public.consume_admission_rate_limit(text,text,integer,integer)','execute')
    or has_function_privilege('anon','public.admission_request_ip()','execute') then
    raise exception 'Public roles unexpectedly access PPDB rate-limit internals';
  end if;
end;
$admissions_rate_limit_privacy$;

do $admissions_tracking$
declare result jsonb; app_no text;
begin
 app_no:='SPMB-'||to_char(now() at time zone 'Asia/Jakarta','YYYY')||'-000001';
 result:=public.track_admission_application(app_no,repeat('a',64));
 if result is null or result->>'status'<>'submitted' then
  raise exception 'Valid applicant tracking credentials did not return current status';
 end if;
 if result ? 'full_name' or result ? 'guardian_phone' or result ? 'admin_notes' then
  raise exception 'Public tracking RPC exposed private applicant or admin data';
 end if;
 if jsonb_typeof(result->'status_history') <> 'array' or jsonb_array_length(result->'status_history') <> 1
   or result->'status_history'->0->>'status' <> 'submitted' then
  raise exception 'Public tracking RPC did not return the initial submitted status event';
 end if;
 if public.track_admission_application(app_no,repeat('b',64)) is not null then
  raise exception 'Incorrect tracking token unexpectedly returned an application';
 end if;
 for i in 1..8 loop
  perform public.track_admission_application(app_no,repeat('b',64));
 end loop;
 begin
  perform public.track_admission_application(app_no,repeat('b',64));
  raise exception 'Eleventh tracking attempt for one application unexpectedly succeeded' using errcode='XX000';
 exception when sqlstate 'P0001' then null;
 end;
end;
$admissions_tracking$;
select set_config('request.headers','{}',false);
do $admissions_missing_ip$
begin
  begin
    perform public.track_admission_application(
      'SPMB-'||to_char(now() at time zone 'Asia/Jakarta','YYYY')||'-000001',repeat('a',64)
    );
    raise exception 'Tracking RPC unexpectedly proceeded without ingress IP context' using errcode='XX000';
  exception when sqlstate '42501' then null;
  end;
end;
$admissions_missing_ip$;
reset role;
do $admissions_token_storage$
begin
 if (select tracking_token_hash from public.admission_applications
     where application_number='SPMB-'||to_char(now() at time zone 'Asia/Jakarta','YYYY')||'-000001')
    is distinct from extensions.digest(convert_to(repeat('a',64),'UTF8'),'sha256') then
  raise exception 'Tracking token digest was not stored correctly';
 end if;
end;
$admissions_token_storage$;

select set_config('request.jwt.claim.sub','50000000-0000-4000-8000-000000000001',false);
select set_config('test.permissions','admissions:view,admissions:verify',false);
set role authenticated;
do $admissions_verify$
declare application_id uuid;
begin
  select id into application_id from public.admission_applications
  where application_number like 'SPMB-%' order by created_at desc limit 1;
  if application_id is null then raise exception 'Verifier cannot read the submitted application'; end if;
  update public.admission_applications set status='verified'
  where id=application_id;
  begin
    update public.admission_applications set status='accepted'
    where id=application_id;
    raise exception 'Verifier unexpectedly made a final admission decision';
  exception when insufficient_privilege then null;
  end;
  if (select status from public.admission_applications where id=application_id) <> 'verified' then
    raise exception 'Rejected verifier decision changed the application status';
  end if;
  update public.admission_applications
    set admin_notes='Catatan verifikasi', reviewed_by='50000000-0000-4000-8000-000000000002',
        reviewed_at='2000-01-01T00:00:00Z'
    where id=application_id;
  if (select reviewed_by from public.admission_applications where id=application_id)
      <> '50000000-0000-4000-8000-000000000001'::uuid
    or (select reviewed_at from public.admission_applications where id=application_id)
      = '2000-01-01T00:00:00Z'::timestamptz then
    raise exception 'Verifier spoofed database-owned review metadata';
  end if;
  perform set_config('test.admission_application_id',application_id::text,false);
end;
$admissions_verify$;
reset role;
insert into public.admission_applications(
  application_number,full_name,gender,birth_place,birth_date,origin_school,address,guardian_name,guardian_phone
) values (
  'SPMB-TEST-SECOND','Calon Siswa Kedua','female','Bekasi','2010-02-01','SMP Uji',
  'Jalan Pengujian nomor 2','Orang Tua Kedua','081234567891'
);

select set_config('request.jwt.claim.sub','50000000-0000-4000-8000-000000000002',false);
select set_config('test.permissions','admissions:view,admissions:decide',false);
set role authenticated;
do $admissions_decide$
declare
  application_id uuid := current_setting('test.admission_application_id')::uuid;
  unverified_id uuid;
begin
  select id into unverified_id from public.admission_applications where application_number='SPMB-TEST-SECOND';
  begin
    update public.admission_applications set status='accepted'
    where id=unverified_id;
    raise exception 'Decision-maker accepted an unverified application';
  exception when check_violation then null;
  end;
  update public.admission_applications set status='accepted'
  where id=application_id;
  if (select status from public.admission_applications where id=application_id) <> 'accepted' then
    raise exception 'Decision-maker could not accept a verified application';
  end if;
  begin
    update public.admission_applications set status='rejected'
    where id=application_id;
    raise exception 'Terminal admission status unexpectedly changed';
  exception when check_violation then null;
  end;
end;
$admissions_decide$;
reset role;


do $admission_status_history$
declare app_id uuid := current_setting('test.admission_application_id')::uuid; history jsonb;
begin
 if has_table_privilege('anon','public.admission_status_events','select')
   or has_table_privilege('authenticated','public.admission_status_events','select') then
  raise exception 'PPDB status history table is directly readable';
 end if;
 select jsonb_agg(status order by created_at,id) into history
 from public.admission_status_events where application_id=app_id;
 if history <> '["submitted","verified","accepted"]'::jsonb then
  raise exception 'Expected submitted -> verified -> accepted history, got %',history;
 end if;
end;
$admission_status_history$;

\echo '12. Verify private PPDB document metadata permissions'
select set_config('request.jwt.claim.sub','50000000-0000-4000-8000-000000000001',false);
select set_config('test.permissions','admissions:view,admissions:documents',false);
set role authenticated;
do $admission_documents$
declare app_id uuid := current_setting('test.admission_application_id')::uuid;
begin
  if has_table_privilege('anon','public.admission_documents','select')
    or has_table_privilege('anon','public.admission_documents','insert') then
    raise exception 'Anonymous role unexpectedly has PPDB document access';
  end if;
  if not has_table_privilege('authenticated','public.admission_documents','insert') then
    raise exception 'Authenticated staff are missing document metadata insert privilege';
  end if;
  insert into public.admission_documents(
    application_id,document_type,object_path,mime_type,size_bytes,uploaded_by
  ) values (
    app_id,'family_card',app_id::text||'/00000000-0000-4000-8000-000000000001.pdf',
    'application/pdf',1024,'50000000-0000-4000-8000-000000000001'
  );
  if (select count(*) from public.admission_documents where application_id=app_id) <> 1 then
    raise exception 'Authorized staff could not read the attached document metadata';
  end if;
  perform set_config('test.permissions','admissions:view',false);
  if (select count(*) from public.admission_documents where application_id=app_id) <> 0 then
    raise exception 'Staff without admissions:documents can read private document metadata';
  end if;
end;
$admission_documents$;
reset role;

\echo '18. Verify bounded PPDB rate-limit cleanup and scheduler permissions'
do $admission_rate_limit_cleanup_setup$
begin
  insert into public.admission_rate_limit_buckets(bucket_key,window_started_at,hit_count)
  values
    (decode('25082859005bad6787a793f7380761d0c87635bb2463f834d16c9e8593df2ed1','hex'),now()-interval '49 hours',2),
    (decode('516f9e6ca7e45314c3c3ed61bde8e12b2fba857918922dee9d705ab3692c5315','hex'),now()-interval '47 hours',3);
  if has_function_privilege('anon','public.cleanup_admission_rate_limit_buckets(integer)','execute')
    or has_function_privilege('authenticated','public.cleanup_admission_rate_limit_buckets(integer)','execute')
    or not has_function_privilege('service_role','public.cleanup_admission_rate_limit_buckets(integer)','execute') then
    raise exception 'Rate-limit cleanup execution grants are not restricted to service_role';
  end if;
end;
$admission_rate_limit_cleanup_setup$;
set role anon;
do $admission_rate_limit_cleanup_anon$
begin
  begin
    perform public.cleanup_admission_rate_limit_buckets(1);
    raise exception 'Anonymous role unexpectedly executed rate-limit cleanup' using errcode='XX000';
  exception when insufficient_privilege then null;
  end;
end;
$admission_rate_limit_cleanup_anon$;
reset role;
set role service_role;
do $admission_rate_limit_cleanup_service$
declare deleted integer;
begin
  deleted:=public.cleanup_admission_rate_limit_buckets(1);
  if deleted<>1 then
    raise exception 'Expected one expired bucket per bounded cleanup call, got %',deleted;
  end if;
  if public.cleanup_admission_rate_limit_buckets(1)<>0 then
    raise exception 'Cleanup deleted rows that were not expired';
  end if;
  begin
    perform public.cleanup_admission_rate_limit_buckets(20001);
    raise exception 'Cleanup accepted a batch larger than its hard maximum' using errcode='XX000';
  exception when sqlstate '22023' then null;
  end;
end;
$admission_rate_limit_cleanup_service$;
reset role;
do $admission_rate_limit_cleanup_verify$
begin
  if exists(select 1 from public.admission_rate_limit_buckets
    where bucket_key=decode('25082859005bad6787a793f7380761d0c87635bb2463f834d16c9e8593df2ed1','hex')) then
    raise exception 'Expired rate-limit bucket was not deleted';
  end if;
  if not exists(select 1 from public.admission_rate_limit_buckets
    where bucket_key=decode('516f9e6ca7e45314c3c3ed61bde8e12b2fba857918922dee9d705ab3692c5315','hex')) then
    raise exception 'Recent rate-limit bucket was deleted prematurely';
  end if;
end;
$admission_rate_limit_cleanup_verify$;




\echo '18. Verify applicant document upload requires tracking token and one-time private storage authorization'
reset role;
select encode(extensions.gen_random_bytes(32),'hex') as applicant_upload_token \gset
insert into public.admission_applications(
 id,application_number,full_name,gender,birth_place,birth_date,origin_school,address,
 guardian_name,guardian_phone,tracking_token_hash,status
) values (
 '90000000-0000-4000-8000-000000000001','SPMB-2099-000001','Calon Siswa Upload','male',
 'Bekasi','2010-01-01','SMP Uji','Jalan Uji nomor 1','Wali Uji','081234567890',
 extensions.digest(convert_to(:'applicant_upload_token','UTF8'),'sha256'),'submitted'
);

select set_config('request.jwt.claim.sub','',false);
set role anon;
do $applicant_upload_denied$
begin
 begin
  perform public.create_admission_document_upload(
   'SPMB-2099-000001',repeat('e',64),'family_card','pdf'
  );
  raise exception 'Wrong tracking token unexpectedly created an upload authorization';
 exception when insufficient_privilege then null;
 end;
end
$applicant_upload_denied$;
select public.create_admission_document_upload(
 'SPMB-2099-000001',:'applicant_upload_token','family_card','pdf'
) as applicant_upload_path \gset
select set_config('test.applicant_upload_path', :'applicant_upload_path', false);
select set_config('test.applicant_upload_token', :'applicant_upload_token', false);

insert into storage.objects(bucket_id,name,metadata)
values('admission-docs',:'applicant_upload_path','{"mimetype":"application/pdf","size":12345}'::jsonb);

select public.finalize_admission_document_upload(
 'SPMB-2099-000001',:'applicant_upload_token',:'applicant_upload_path','application/pdf',12345
);
do $applicant_upload_denied$
begin
 begin
  perform public.finalize_admission_document_upload(
   'SPMB-2099-000001',current_setting('test.applicant_upload_token'),current_setting('test.applicant_upload_path'),'application/pdf',12345
  );
  raise exception 'One-time upload authorization unexpectedly finalized twice';
 exception when insufficient_privilege then null;
 end;
end
$applicant_upload_denied$;
reset role;

do $applicant_upload_assertions$
declare
 v_path text := current_setting('test.applicant_upload_path',true);
begin
 if not exists (
  select 1 from public.admission_documents d
  where d.application_id='90000000-0000-4000-8000-000000000001'
    and d.document_type='family_card' and d.mime_type='application/pdf'
    and d.size_bytes=12345 and d.uploaded_by is null
 ) then
  raise exception 'Applicant upload metadata was not finalized as an unowned private document';
 end if;
 if has_table_privilege('anon','public.admission_documents','select')
   or has_table_privilege('anon','public.admission_documents','insert')
   or has_table_privilege('anon','public.admission_document_upload_authorizations','select') then
  raise exception 'Anonymous role unexpectedly has direct access to applicant document metadata or authorizations';
 end if;
 if not has_function_privilege('anon','public.create_admission_document_upload(text,text,text,text)','execute')
   or not has_function_privilege('anon','public.finalize_admission_document_upload(text,text,text,text,integer)','execute') then
  raise exception 'Anonymous applicant upload RPC permissions are missing';
 end if;
 if exists (
  select 1 from storage.objects o
  where o.bucket_id='admission-docs'
    and not exists(select 1 from public.admission_documents d where d.object_path=o.name)
    and not exists(select 1 from public.admission_document_upload_authorizations u where u.object_path=o.name)
 ) then
  raise exception 'Unexpected unregistered document object in the private bucket fixture';
 end if;
end
$applicant_upload_assertions$;
reset role;

\echo 'Database migration assertions passed.'

-- Match the audited hosted Supabase state: service_role has full access
-- to all five public sequences. Hardening migrations must leave it untouched.
GRANT ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA public TO service_role;

\echo '6. Configure audited pre-hardening public default privileges'
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  GRANT EXECUTE ON FUNCTIONS TO anon, authenticated, service_role;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public
  GRANT EXECUTE ON FUNCTIONS TO anon, authenticated, service_role;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  GRANT SELECT, INSERT, UPDATE, DELETE, MAINTAIN ON TABLES TO anon, authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  GRANT ALL PRIVILEGES ON TABLES TO service_role;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public
  GRANT ALL PRIVILEGES ON TABLES TO anon, authenticated, service_role;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  GRANT ALL PRIVILEGES ON SEQUENCES TO anon, authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public
  GRANT ALL PRIVILEGES ON SEQUENCES TO anon, authenticated;

\echo '7. Apply public ACL hardening migrations A and B'
\i supabase/migrations/20261205160000_harden_public_default_privileges.sql
\i supabase/migrations/20261205160100_harden_public_routine_acl.sql
\i supabase/migrations/20261205160200_harden_legacy_relation_acl.sql

\echo '8. Verify hardening ACLs, platform defaults, and trigger behavior'
\i docs/sql-drafts/20261205_harden_public_acl_local_test.sql
\echo '9. Verify manual rollback restores the audited pre-hardening ACL state'
\i docs/sql-drafts/20261205_harden_public_acl_rollback.sql
\i docs/sql-drafts/20261205_harden_public_acl_rollback_test.sql

\echo '10. Reapply A/B/C and verify the final hardened state again'
\i supabase/migrations/20261205160000_harden_public_default_privileges.sql
\i supabase/migrations/20261205160100_harden_public_routine_acl.sql
\i supabase/migrations/20261205160200_harden_legacy_relation_acl.sql
\i docs/sql-drafts/20261205_harden_public_acl_local_test.sql
\echo '11. Apply admin membership management and run regression assertions'
\i supabase/migrations/20261205170000_admin_user_membership_management.sql
\i supabase/migrations/20261206094129_prevent_teacher_admin_role_assignment.sql
\i supabase/migrations/20261207003448_allow_teacher_admin_membership.sql
\i tests/database/admin_user_membership.sql
\echo '12. Harden activity log RPC and run permission regression'
\i supabase/migrations/20261205180000_harden_activity_log_rpc.sql
\i tests/database/activity_log_security.sql


\echo '14. Verify admin sekolah can access website settings'
\i tests/database/admin_school_settings_permissions.sql

\echo 'Seed the minimal Admin Sekolah role and department publication permission for the isolated fixture'
INSERT INTO public.roles (slug,name,is_system)
VALUES ('admin_sekolah','Admin Sekolah',true)
ON CONFLICT (slug) DO NOTHING;
INSERT INTO public.permissions (code,module,action)
VALUES
 ('departments:publish','departments','publish'),
 ('teachers:publish','teachers','publish'),
 ('facilities:publish','facilities','publish')
ON CONFLICT (code) DO NOTHING;
\echo '15. Verify Admin Sekolah department publication permission'
\i supabase/migrations/20261207010535_grant_admin_school_department_publication.sql
\i tests/database/admin_school_department_publication.sql

\echo '16. Verify Admin Sekolah teacher and facility publication permissions'
\i tests/database/admin_school_teacher_facility_publication.sql

\echo '13. Verify student attendance history requires the active portal permission'
\i supabase/migrations/20261206071449_require_student_portal_permission_for_attendance.sql
reset role;
select set_config('request.jwt.claim.sub','50000000-0000-4000-8000-000000000003',false);
select set_config('test.permissions','',false);
set role authenticated;
do $student_attendance_permission_denied$
begin
  if exists (select 1 from public.my_student_attendance()) then
    raise exception 'Student without student_portal:view unexpectedly read attendance history';
  end if;
end;
$student_attendance_permission_denied$;
reset role;
select set_config('test.permissions','student_portal:view',false);
set role authenticated;
do $student_attendance_permission_allowed$
begin
  if (select count(*) from public.my_student_attendance()) < 2 then
    raise exception 'Student with student_portal:view did not receive the linked attendance history';
  end if;
end;
$student_attendance_permission_allowed$;
reset role;

\echo '19. Verify Stage 1A tenant identity and membership constraints'
\i tests/database/tenant_identity_membership.sql

\echo '20. Verify Stage 1C tenant context and scoped permissions'
\i tests/database/tenant_context_helpers.sql

\echo 'Prepare minimal tenant-owned table fixtures omitted by the focused legacy database suite'
-- The isolated suite intentionally does not replay every production feature migration.
-- Create skeletal relations only for absent tenant-owned tables so the additive
-- ownership migration can be tested against the complete expected table inventory.
do $tenant_scope_fixtures$
declare
  table_name text;
begin
  foreach table_name in array array[
    'school_settings','school_profiles','site_settings','achievements',
    'announcements','events','facilities','galleries','gallery_images',
    'news','news_categories','student_portal_accounts',
    'student_portal_invitations','student_portal_registration_requests',
    'teacher_user_links','admission_status_events',
    'admission_document_upload_authorizations'
  ] loop
    if to_regclass(format('public.%I', table_name)) is null then
      execute format(
        'create table public.%I (id uuid primary key default gen_random_uuid())',
        table_name
      );
    end if;
  end loop;
end;
$tenant_scope_fixtures$;

\echo '21. Verify Stage 2B additive school ownership columns'
\i tests/database/tenant_school_scope_columns.sql

\echo '22. Verify Stage 2C composite tenant identity keys'
\i tests/database/tenant_composite_identity_keys.sql

\echo '23. Verify Stage 2D same-school composite foreign keys'
\i tests/database/tenant_composite_foreign_keys.sql

\echo '24. Verify two-school RBAC isolation and platform-role separation'
\i tests/database/tenant_two_school_rbac_isolation.sql

\echo '25. Verify platform session and school membership remain separate'
\i tests/database/platform_session_isolation.sql
