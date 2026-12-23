-- Stage 2C: provide composite tenant identity keys for future same-school foreign keys.
-- This is additive only: legacy primary keys and global unique constraints remain intact.
-- school_id stays nullable; no legacy rows are assigned to a tenant in this migration.

do $tenant_composite_identity_keys$
declare
  v_table_name text;
begin
  foreach v_table_name in array array[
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
  ] loop
    if not exists (
      select 1
      from pg_constraint c
      join pg_class r on r.oid = c.conrelid
      join pg_namespace n on n.oid = r.relnamespace
      where n.nspname = 'public'
        and r.relname = v_table_name
        and c.conname = v_table_name || '_school_id_id_key'
        and c.contype = 'u'
    ) then
      execute format(
        'alter table public.%I add constraint %I unique (school_id, id)',
        v_table_name,
        v_table_name || '_school_id_id_key'
      );
    end if;
  end loop;
end;
$tenant_composite_identity_keys$;
