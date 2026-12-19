\echo '21. Verify additive school scope columns are nullable, indexed, and tenant-FK constrained'
\i supabase/migrations/20261219093600_additive_school_scope_columns.sql

do $tenant_school_scope_assertions$
declare
  expected_tables text[] := array[
    'school_settings',
    'school_profiles',
    'admissions_settings',
    'site_settings',
    'achievements',
    'announcements',
    'events',
    'facilities',
    'galleries',
    'gallery_images',
    'news',
    'news_categories',
    'academic_years',
    'departments',
    'teachers',
    'students',
    'class_groups',
    'student_class_enrollments',
    'student_class_history',
    'student_status_history',
    'attendance_sessions',
    'attendance_entries',
    'attendance_entry_history',
    'student_portal_accounts',
    'student_portal_invitations',
    'student_portal_registration_requests',
    'teacher_user_links',
    'teacher_account_invitations',
    'admission_applications',
    'admission_documents',
    'admission_status_events',
    'admission_document_upload_authorizations',
    'activity_logs'
  ];
  table_name text;
begin
  foreach table_name in array expected_tables loop
    if not exists (
      select 1 from information_schema.columns as col
      where col.table_schema='public'
        and col.table_name=tenant_school_scope_assertions.table_name
        and col.column_name='school_id'
        and col.is_nullable='YES'
        and col.data_type='uuid'
    ) then
      raise exception 'Expected nullable UUID school_id on public.%', table_name;
    end if;

    if not exists (
      select 1 from pg_constraint c
      join pg_class r on r.oid=c.conrelid
      join pg_namespace n on n.oid=r.relnamespace
      where n.nspname='public' and r.relname=table_name
        and c.conname=table_name || '_school_id_fkey' and c.contype='f'
    ) then
      raise exception 'Expected school_id foreign key on public.%', table_name;
    end if;

    if to_regclass(format('public.%I', table_name || '_school_id_idx')) is null then
      raise exception 'Expected school_id index on public.%', table_name;
    end if;
  end loop;

  if exists (
    select 1 from public.admission_rate_limit_buckets
    where bucket_key is null
  ) then
    raise exception 'Global rate limit bucket unexpectedly changed';
  end if;

  if exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='admission_rate_limit_buckets'
      and column_name='school_id'
  ) then
    raise exception 'Global rate limit bucket must remain outside this tenant-column stage';
  end if;
end;
$tenant_school_scope_assertions$;

\echo 'Additive school scope column assertions passed.'
