-- Stage 2B: additive school ownership keys only.
-- All columns remain nullable during the compatibility period. No legacy row is
-- assigned to a tenant here, and no existing RLS policy or application behavior changes.
-- Rate-limit buckets intentionally remain globally keyed until the layered abuse
-- control design (global + per-tenant) is implemented.

do $tenant_school_scope_columns$
declare
  table_name text;
begin
  foreach table_name in array array[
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
  ]
  loop
    execute format(
      'alter table public.%I add column if not exists school_id uuid',
      table_name
    );

    if not exists (
      select 1
      from pg_constraint c
      join pg_class r on r.oid = c.conrelid
      join pg_namespace n on n.oid = r.relnamespace
      where n.nspname = 'public'
        and r.relname = table_name
        and c.conname = table_name || '_school_id_fkey'
    ) then
      execute format(
        'alter table public.%I add constraint %I foreign key (school_id) references public.schools(id) on delete restrict',
        table_name,
        table_name || '_school_id_fkey'
      );
    end if;

    execute format(
      'create index if not exists %I on public.%I (school_id)',
      table_name || '_school_id_idx',
      table_name
    );
  end loop;
end;
$tenant_school_scope_columns$;

comment on column public.activity_logs.school_id is
  'Nullable tenant scope for school actions; NULL is reserved for explicitly platform-scoped actions.';
comment on column public.admission_rate_limit_buckets.bucket_key is
  'Global abuse-control bucket key. Per-tenant rate limits will be layered separately; do not replace the global control.';
