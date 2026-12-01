-- Tenant migration preflight (READ ONLY)
-- Run in Supabase Dashboard > SQL Editor against the CURRENT production project.
-- Every statement below is SELECT-only. It does not expose row contents, PII, tokens,
-- object filenames, secrets, or passwords, and does not change database state.
-- Save/export each result set for analysis before any tenant migration is designed.
--
-- IMPORTANT:
-- 1. Do not run db push, migration repair, DDL, or UPDATE based on this report.
-- 2. pg_stat_user_tables.n_live_tup is an estimate, not an exact count.
-- 3. Storage output groups object counts by bucket and first path segment only.
-- 4. If a query is denied by dashboard role permissions, record that result; do not
--    switch to a broader credential or expose service_role keys in the browser.

-- A. Confirm remote migration history relation exists.
select to_regclass('supabase_migrations.schema_migrations') as migration_history_relation;

-- A1. Run ONLY if the relation above is not null.
-- This lists applied migration versions, not SQL contents.
-- select version from supabase_migrations.schema_migrations order by version;

-- B. Public application tables, estimated rows, RLS state, and tenant_id presence.
select
  n.nspname as schema_name,
  c.relname as table_name,
  c.reltuples::bigint as estimated_live_rows,
  c.relrowsecurity as rls_enabled,
  c.relforcerowsecurity as rls_forced,
  exists (
    select 1
    from pg_attribute a
    where a.attrelid = c.oid
      and a.attname = 'tenant_id'
      and a.attnum > 0
      and not a.attisdropped
  ) as has_tenant_id
from pg_class c
join pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'public'
  and c.relkind in ('r', 'p')
order by c.relname;

-- C. Public table columns: types, nullability, and defaults (no row data).
select
  table_name,
  ordinal_position,
  column_name,
  data_type,
  udt_name,
  is_nullable,
  column_default
from information_schema.columns
where table_schema = 'public'
order by table_name, ordinal_position;

-- D. Foreign keys and their complete definitions.
select
  conrelid::regclass::text as source_table,
  conname as constraint_name,
  confrelid::regclass::text as referenced_table,
  pg_get_constraintdef(oid, true) as definition,
  convalidated as validated
from pg_constraint
where contype = 'f'
  and connamespace = 'public'::regnamespace
order by source_table, constraint_name;

-- E. Unique and primary-key constraints (important for tenant-scoped uniqueness).
select
  conrelid::regclass::text as table_name,
  conname as constraint_name,
  contype as constraint_type,
  pg_get_constraintdef(oid, true) as definition,
  convalidated as validated
from pg_constraint
where contype in ('p', 'u')
  and connamespace = 'public'::regnamespace
order by table_name, constraint_name;

-- F. Unique indexes, including standalone unique indexes not represented above.
select
  schemaname,
  tablename,
  indexname,
  indexdef
from pg_indexes
where schemaname = 'public'
  and indexdef ilike 'create unique%'
order by tablename, indexname;

-- G. Current RLS policies. Expressions are schema logic, not table contents.
select
  schemaname,
  tablename,
  policyname,
  permissive,
  roles,
  cmd,
  qual,
  with_check
from pg_policies
where schemaname in ('public', 'storage')
order by schemaname, tablename, policyname;

-- H. Non-internal triggers on public tables.
select
  event_object_schema as schema_name,
  event_object_table as table_name,
  trigger_name,
  action_timing,
  event_manipulation,
  action_orientation,
  action_statement
from information_schema.triggers
where event_object_schema = 'public'
order by event_object_table, trigger_name, event_manipulation;

-- I. Public functions/procedures: signature, SECURITY DEFINER, and configured search_path.
-- This is for tenant-boundary impact mapping, not a replacement for the previous security audit.
select
  n.nspname as schema_name,
  p.proname as routine_name,
  pg_get_function_identity_arguments(p.oid) as identity_arguments,
  p.prokind as routine_kind,
  p.prosecdef as security_definer,
  p.proconfig as function_settings
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
order by p.proname, identity_arguments;

-- J. Storage buckets and public/private mode.
select id as bucket_id, name, public, file_size_limit, allowed_mime_types
from storage.buckets
order by id;

-- K. Storage object counts grouped by bucket and first path segment only.
-- No object names or metadata are returned.
select
  bucket_id,
  case
    when position('/' in name) > 0 then split_part(name, '/', 1)
    else '(root)'
  end as first_path_segment,
  count(*) as object_count
from storage.objects
group by bucket_id,
  case
    when position('/' in name) > 0 then split_part(name, '/', 1)
    else '(root)'
  end
order by bucket_id, first_path_segment;

-- L. Storage object aggregate totals per bucket.
select bucket_id, count(*) as object_count
from storage.objects
group by bucket_id
order by bucket_id;

-- M. Statistics freshness and approximate row counts.
select
  schemaname,
  relname as table_name,
  n_live_tup as estimated_live_rows,
  n_dead_tup as estimated_dead_rows,
  last_analyze,
  last_autoanalyze
from pg_stat_user_tables
where schemaname in ('public', 'storage')
order by schemaname, relname;
