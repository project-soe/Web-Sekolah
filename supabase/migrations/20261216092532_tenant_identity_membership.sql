-- Stage 1A: additive tenant identity and membership foundation.
-- This migration intentionally does not backfill legacy user_roles or alter existing authorization.

create table public.schools (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique,
  name text not null,
  status text not null default 'provisioning'
    check (status in ('provisioning', 'active', 'suspended', 'archived')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint schools_slug_format check (
    slug = lower(slug)
    and slug ~ '^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$'
  ),
  constraint schools_name_nonempty check (length(btrim(name)) > 0)
);

create table public.school_domains (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools(id) on delete cascade,
  hostname text not null unique,
  status text not null default 'pending'
    check (status in ('pending', 'verified', 'disabled')),
  verification_token_hash text,
  verification_method text not null default 'dns_txt'
    check (verification_method in ('dns_txt', 'http_file', 'manual')),
  verified_at timestamptz,
  is_primary boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint school_domains_hostname_format check (
    hostname = lower(hostname)
    and hostname = btrim(hostname)
    and length(hostname) between 1 and 253
    and hostname !~ '[/:?#@]'
    and hostname ~ '^[a-z0-9](?:[a-z0-9.-]*[a-z0-9])?$'
    and hostname !~ '\.\.'
  ),
  constraint school_domains_verified_timestamp check (
    (status = 'verified' and verified_at is not null)
    or (status <> 'verified' and verified_at is null)
  ),
  constraint school_domains_school_id_id_unique unique (school_id, id)
);

create unique index school_domains_one_primary_per_school
  on public.school_domains (school_id)
  where is_primary;

create index school_domains_school_status_idx
  on public.school_domains (school_id, status);

create table public.school_memberships (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools(id) on delete cascade,
  user_id uuid not null references public.users(id) on delete restrict,
  status text not null default 'invited'
    check (status in ('invited', 'active', 'suspended', 'revoked')),
  invited_by uuid references public.users(id) on delete set null,
  joined_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint school_memberships_school_user_unique unique (school_id, user_id),
  constraint school_memberships_school_id_id_unique unique (school_id, id),
  constraint school_memberships_joined_at_consistency check (
    status <> 'active' or joined_at is not null
  )
);

create index school_memberships_user_status_idx
  on public.school_memberships (user_id, status);

create index school_memberships_school_status_idx
  on public.school_memberships (school_id, status);

create table public.school_membership_roles (
  school_id uuid not null,
  membership_id uuid not null,
  role_id uuid not null references public.roles(id) on delete restrict,
  assigned_by uuid references public.users(id) on delete set null,
  created_at timestamptz not null default now(),
  primary key (school_id, membership_id, role_id),
  constraint school_membership_roles_membership_fk
    foreign key (school_id, membership_id)
    references public.school_memberships(school_id, id)
    on delete cascade
);

create index school_membership_roles_role_idx
  on public.school_membership_roles (role_id);

create table public.platform_user_roles (
  user_id uuid not null references public.users(id) on delete restrict,
  role_code text not null
    check (role_code in ('super_admin', 'superadmin', 'platform_support')),
  assigned_by uuid references public.users(id) on delete set null,
  created_at timestamptz not null default now(),
  primary key (user_id, role_code)
);

create index platform_user_roles_role_code_idx
  on public.platform_user_roles (role_code);

-- School-level assignments must never contain platform-wide roles.
create function public.prevent_platform_role_in_school_membership()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  role_slug text;
begin
  select r.slug
    into role_slug
    from public.roles as r
   where r.id = new.role_id;

  if role_slug is null then
    raise exception 'Unknown role id for school membership';
  end if;

  if role_slug in ('super_admin', 'superadmin', 'platform_support') then
    raise exception 'Platform roles cannot be assigned to school memberships';
  end if;

  return new;
end;
$$;

revoke all on function public.prevent_platform_role_in_school_membership() from public, anon, authenticated;

create trigger school_membership_roles_reject_platform_roles
before insert or update of role_id
on public.school_membership_roles
for each row
execute function public.prevent_platform_role_in_school_membership();

-- RLS is enabled immediately. No anon/authenticated grants or policies are added
-- until tenant-aware authorization and access paths are implemented in later stages.
alter table public.schools enable row level security;
alter table public.school_domains enable row level security;
alter table public.school_memberships enable row level security;
alter table public.school_membership_roles enable row level security;
alter table public.platform_user_roles enable row level security;

comment on table public.schools is
  'Tenant registry for the shared Web Sekolah application. Stage 1A foundation.';
comment on table public.school_domains is
  'Verified hostnames mapped to a school tenant; hostname normalization is performed by the application.';
comment on table public.school_memberships is
  'User membership in a school tenant. A global user may have memberships in multiple schools.';
comment on table public.school_membership_roles is
  'School-scoped role assignments. Platform roles are rejected by trigger.';
comment on table public.platform_user_roles is
  'Platform-wide roles, intentionally separate from school membership roles.';
