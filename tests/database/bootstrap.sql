-- Minimal Supabase-compatible PostgreSQL fixture for isolated migration tests.
-- This database is ephemeral and contains no production data.

create role anon nologin;
create role authenticated nologin;
create role service_role nologin bypassrls;
create role supabase_admin nologin;

create schema auth;
create schema extensions;
create schema graphql_public;
grant create on schema public to supabase_admin;
-- Mirror production default sequence grants for the trusted backend role.
-- Migration A/C must not remove service_role access.
alter default privileges for role postgres in schema public
  grant all on sequences to service_role;
alter default privileges for role supabase_admin in schema public
  grant all on sequences to service_role;
create extension pg_trgm with schema extensions;
create extension pgcrypto with schema extensions;

create table auth.users (
  id uuid primary key,
  email text,
  email_confirmed_at timestamptz
);

create or replace function auth.uid()
returns uuid
language sql
stable
as $$
  select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid;
$$;

grant usage on schema auth to authenticated;
grant execute on function auth.uid() to authenticated;

create table public.users (
  id uuid primary key,
  email text,
  full_name text,
  is_active boolean not null default false,
  deleted_at timestamptz
);
grant update on public.users to authenticated;

-- Simulate the users status trigger installed by the RBAC foundation migration.
-- Later feature migrations replace this function while keeping the trigger attached.
create or replace function public.guard_user_update()
returns trigger language plpgsql as $stub$
begin
  return new;
end;
$stub$;
create trigger users_guard before update on public.users
  for each row execute function public.guard_user_update();

create table public.roles (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique,
  name text not null,
  description text,
  is_system boolean not null default false
);

create table public.permissions (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  module text not null,
  action text not null
);

create table public.role_permissions (
  role_id uuid not null references public.roles(id) on delete cascade,
  permission_id uuid not null references public.permissions(id) on delete cascade,
  primary key (role_id, permission_id)
);

create table public.user_roles (
  user_id uuid not null references public.users(id) on delete cascade,
  role_id uuid not null references public.roles(id) on delete cascade,
  assigned_by uuid references public.users(id) on delete set null,
  created_at timestamptz not null default now(),
  primary key (user_id, role_id)
);
-- Simulate legacy direct membership DML grants so the membership migration proves it revokes them.
grant insert, update, delete on public.user_roles to authenticated;

create table public.departments (
  id uuid primary key,
  name text,
  is_published boolean not null default true
);

create table public.teachers (
  id uuid primary key,
  email text
);

create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

-- Deterministic permission fixture: tests can switch the JWT-like permission
-- list per session without creating production RBAC identities.
create or replace function public.has_permission(perm text)
returns boolean
language sql
stable
as $$
  select coalesce(
    perm = any(string_to_array(coalesce(current_setting('test.permissions', true), ''), ',')),
    false
  );
$$;

grant usage on schema public to anon, authenticated;
grant execute on function public.has_permission(text) to authenticated;

-- Minimal private Storage schema used by migrations that define object policies.
-- Supabase provides these objects in hosted environments; the isolated
-- PostgreSQL test database needs compatible names and function signatures.
create schema storage;
create table storage.objects (
  id uuid primary key default gen_random_uuid(),
  bucket_id text not null,
  name text not null,
  metadata jsonb not null default '{}'::jsonb
);
alter table storage.objects enable row level security;
grant usage on schema storage to authenticated, anon;
grant select, insert, update, delete on storage.objects to authenticated;
grant insert, delete on storage.objects to anon;

create or replace function storage.foldername(name text)
returns text[]
language sql
immutable
as $$
  select case
    when position('/' in name) = 0 then array[]::text[]
    else string_to_array(regexp_replace(name, '/[^/]*$', ''), '/')
  end;
$$;
grant execute on function storage.foldername(text) to authenticated;

-- Simulate the platform event trigger that enforces RLS on new public tables.
-- It is fixture-only because the hosted Supabase platform owns this trigger.
create or replace function public.rls_auto_enable()
returns event_trigger
language plpgsql
security definer
set search_path = pg_catalog
as $$
declare
  cmd record;
  tbl name;
begin
  for cmd in
    select * from pg_event_trigger_ddl_commands()
    where command_tag in ('CREATE TABLE', 'CREATE TABLE AS', 'SELECT INTO')
      and object_type in ('table', 'partitioned table')
  loop
    if cmd.schema_name = 'public' then
      select c.relname into tbl from pg_catalog.pg_class c where c.oid = cmd.objid;
      execute format('alter table if exists %I.%I enable row level security', cmd.schema_name, tbl);
    end if;
  end loop;
end;
$$;
create event trigger ensure_rls
on ddl_command_end
when tag in ('CREATE TABLE', 'CREATE TABLE AS', 'SELECT INTO')
execute function public.rls_auto_enable();

-- Production ACL audit found this legacy public table with MAINTAIN granted
-- to authenticated. Include it in the isolated fixture so migration C tests
-- the complete audited table list rather than silently omitting the object.
create table public.activity_logs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid,
  action text not null,
  module text not null,
  entity_type text,
  entity_id text,
  summary text not null,
  changes jsonb,
  created_at timestamptz not null default now()
);
grant maintain on table public.activity_logs to authenticated;
