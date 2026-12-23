\echo '22. Verify Stage 2C composite tenant identity keys'
\i supabase/migrations/20261219141052_tenant_composite_identity_keys.sql

do $tenant_composite_identity_assertions$
declare
  expected_tables text[] := array[
    'school_settings',
    'school_profiles',
    'admissions_settings',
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
    'student_portal_registration_requests',
    'admission_applications',
    'admission_documents',
    'admission_status_events',
    'admission_document_upload_authorizations',
    'activity_logs'
  ];
  v_table_name text;
  v_column_names text[];
  v_count integer := 0;
begin
  foreach v_table_name in array expected_tables loop
    select array_agg(a.attname::text order by k.ordinality)
      into v_column_names
    from pg_constraint c
    join pg_class r on r.oid = c.conrelid
    join pg_namespace n on n.oid = r.relnamespace
    cross join lateral unnest(c.conkey) with ordinality as k(attnum, ordinality)
    join pg_attribute a on a.attrelid = r.oid and a.attnum = k.attnum
    where n.nspname = 'public'
      and r.relname = v_table_name
      and c.conname = v_table_name || '_school_id_id_key'
      and c.contype = 'u';

    if v_column_names is distinct from array['school_id','id']::text[] then
      raise exception 'Expected UNIQUE (school_id, id) on public.%, got %', v_table_name, v_column_names;
    end if;
    v_count := v_count + 1;
  end loop;

  if v_count <> 28 then
    raise exception 'Expected 28 composite tenant identity keys, got %', v_count;
  end if;

  if exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name=any(expected_tables)
      and column_name='school_id' and is_nullable <> 'YES'
  ) then
    raise exception 'Stage 2C unexpectedly made a legacy school_id NOT NULL';
  end if;
end;
$tenant_composite_identity_assertions$;

\echo 'Composite tenant identity key assertions passed.'
