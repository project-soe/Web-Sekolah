\echo '19. Verify additive tenant identity, multi-school membership, and isolation constraints'
\i supabase/migrations/20261216092532_tenant_identity_membership.sql

-- The isolated bootstrap catalog omits platform roles; seed the legacy role used by the trigger assertion.
insert into public.roles (slug, name, is_system)
values ('super_admin', 'Super Admin', true)
on conflict (slug) do nothing;

-- Deterministic fixture: one global user belongs to two different schools.
insert into public.schools (id, slug, name, status) values
 ('a1000000-0000-4000-8000-000000000001', 'sekolah-alpha', 'Sekolah Alpha', 'active'),
 ('a1000000-0000-4000-8000-000000000002', 'sekolah-beta', 'Sekolah Beta', 'active');

insert into public.school_domains (
 id, school_id, hostname, status, verified_at, is_primary
) values
 ('a2000000-0000-4000-8000-000000000001',
  'a1000000-0000-4000-8000-000000000001',
  'alpha.example.test', 'verified', now(), true),
 ('a2000000-0000-4000-8000-000000000002',
  'a1000000-0000-4000-8000-000000000002',
  'beta.example.test', 'verified', now(), true);

insert into public.school_domains (school_id, hostname, status)
values ('a1000000-0000-4000-8000-000000000001', 'pending.alpha.example.test', 'pending');

insert into public.school_memberships (
 id, school_id, user_id, status, joined_at
) values
 ('a3000000-0000-4000-8000-000000000001',
  'a1000000-0000-4000-8000-000000000001',
  '50000000-0000-4000-8000-000000000001', 'active', now()),
 ('a3000000-0000-4000-8000-000000000002',
  'a1000000-0000-4000-8000-000000000002',
  '50000000-0000-4000-8000-000000000001', 'active', now());

insert into public.school_membership_roles (school_id, membership_id, role_id)
select 'a1000000-0000-4000-8000-000000000001',
       'a3000000-0000-4000-8000-000000000001', id
from public.roles where slug = 'admin_sekolah';

insert into public.school_membership_roles (school_id, membership_id, role_id)
select 'a1000000-0000-4000-8000-000000000002',
       'a3000000-0000-4000-8000-000000000002', id
from public.roles where slug = 'guru';

do $tenant_identity_assertions$
declare
 v_memberships integer;
 v_alpha_role text;
 v_beta_role text;
 v_platform_role_id uuid;
begin
 select count(*) into v_memberships
 from public.school_memberships
 where user_id = '50000000-0000-4000-8000-000000000001'
   and status = 'active';
 if v_memberships <> 2 then
  raise exception 'Expected one global user to have two active school memberships; got %', v_memberships;
 end if;

 select r.slug into v_alpha_role
 from public.school_membership_roles mr
 join public.roles r on r.id = mr.role_id
 where mr.school_id = 'a1000000-0000-4000-8000-000000000001';
 select r.slug into v_beta_role
 from public.school_membership_roles mr
 join public.roles r on r.id = mr.role_id
 where mr.school_id = 'a1000000-0000-4000-8000-000000000002';
 if v_alpha_role <> 'admin_sekolah' or v_beta_role <> 'guru' then
  raise exception 'School-specific roles were not isolated: alpha %, beta %', v_alpha_role, v_beta_role;
 end if;

 if not exists (
   select 1 from public.school_domains
   where hostname = 'alpha.example.test' and status = 'verified'
     and verified_at is not null and is_primary
 ) then
  raise exception 'Verified primary hostname fixture was not persisted';
 end if;

 if (select count(*) from public.school_domains
     where school_id = 'a1000000-0000-4000-8000-000000000001' and is_primary) <> 1 then
  raise exception 'School Alpha must have exactly one primary domain';
 end if;

 select id into v_platform_role_id from public.roles
 where slug in ('super_admin','superadmin')
 order by case slug when 'super_admin' then 0 else 1 end
 limit 1;
 if v_platform_role_id is null then
  raise exception 'Expected a legacy platform super-admin role in the global role catalog';
 end if;
end;
$tenant_identity_assertions$;

-- Composite FK must reject a membership from Alpha paired with Beta's school_id.
do $tenant_identity_rejections$
declare
 v_role_id uuid;
begin
 select id into v_role_id from public.roles where slug = 'guru';
 begin
  insert into public.school_membership_roles (school_id, membership_id, role_id)
  values ('a1000000-0000-4000-8000-000000000002',
          'a3000000-0000-4000-8000-000000000001', v_role_id);
  raise exception 'Cross-school role assignment unexpectedly succeeded';
 exception when foreign_key_violation then null;
 end;

 -- Platform roles cannot be assigned to a school membership.
 begin
  insert into public.school_membership_roles (school_id, membership_id, role_id)
  select 'a1000000-0000-4000-8000-000000000001',
         'a3000000-0000-4000-8000-000000000001', id
  from public.roles
  where slug in ('super_admin','superadmin')
  order by case slug when 'super_admin' then 0 else 1 end
  limit 1;
  raise exception 'Platform role unexpectedly entered school membership';
 exception when raise_exception then
  if sqlerrm = 'Platform role unexpectedly entered school membership' then
   raise;
  end if;
 end;

 -- Only one primary domain is allowed for each school.
 begin
  insert into public.school_domains (school_id, hostname, status, verified_at, is_primary)
  values ('a1000000-0000-4000-8000-000000000001',
          'second-primary.alpha.example.test', 'verified', now(), true);
  raise exception 'Second primary domain unexpectedly succeeded';
 exception when unique_violation then null;
 end;

 -- A hostname cannot be claimed by two schools.
 begin
  insert into public.school_domains (school_id, hostname, status)
  values ('a1000000-0000-4000-8000-000000000002',
          'alpha.example.test', 'pending');
  raise exception 'Duplicate hostname unexpectedly succeeded';
 exception when unique_violation then null;
 end;
end;
$tenant_identity_rejections$;

insert into public.platform_user_roles (user_id, role_code)
values ('50000000-0000-4000-8000-000000000001', 'super_admin');

do $tenant_identity_privileges$
begin
 if not (
   select bool_and(relrowsecurity)
   from pg_class c
   join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public'
     and c.relname in (
       'schools','school_domains','school_memberships',
       'school_membership_roles','platform_user_roles'
     )
 ) then
  raise exception 'Every new tenant identity table must have RLS enabled';
 end if;

 if has_table_privilege('anon','public.schools','select')
   or has_table_privilege('anon','public.school_domains','select')
   or has_table_privilege('anon','public.school_memberships','select')
   or has_table_privilege('anon','public.school_membership_roles','select')
   or has_table_privilege('anon','public.platform_user_roles','select')
   or has_table_privilege('authenticated','public.schools','select')
   or has_table_privilege('authenticated','public.school_domains','select')
   or has_table_privilege('authenticated','public.school_memberships','select')
   or has_table_privilege('authenticated','public.school_membership_roles','select')
   or has_table_privilege('authenticated','public.platform_user_roles','select') then
  raise exception 'New tenant identity tables unexpectedly grant direct reads to anon/authenticated';
 end if;
end;
$tenant_identity_privileges$;

\echo 'Tenant identity and membership assertions passed.'
