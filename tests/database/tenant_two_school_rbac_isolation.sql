\\echo '24. Verify two-school RBAC isolation and platform-role separation'

insert into public.roles (slug, name, is_system)
values ('super_admin', 'Super Admin', true)
on conflict (slug) do nothing;

insert into public.permissions (code, module, action)
values
 ('tenancy_test:alpha_manage', 'tenancy_test', 'alpha_manage'),
 ('tenancy_test:beta_manage', 'tenancy_test', 'beta_manage')
on conflict (code) do nothing;

insert into public.role_permissions (role_id, permission_id)
select r.id, p.id
from public.roles r
cross join public.permissions p
where (r.slug = 'admin_sekolah' and p.code = 'tenancy_test:alpha_manage')
   or (r.slug = 'guru' and p.code = 'tenancy_test:beta_manage')
on conflict do nothing;

insert into public.schools (id, slug, name, status) values
 ('c1000000-0000-4000-8000-000000000001', 'rbac-alpha', 'RBAC Alpha', 'active'),
 ('c1000000-0000-4000-8000-000000000002', 'rbac-beta', 'RBAC Beta', 'active')
on conflict (id) do nothing;

insert into public.users (id, email, full_name, is_active, deleted_at) values
 ('c2000000-0000-4000-8000-000000000001', 'rbac-alpha@example.test', 'RBAC Alpha User', true, null),
 ('c2000000-0000-4000-8000-000000000002', 'rbac-beta@example.test', 'RBAC Beta User', true, null)
on conflict (id) do nothing;

insert into public.school_memberships (id, school_id, user_id, status, joined_at) values
 ('c3000000-0000-4000-8000-000000000001', 'c1000000-0000-4000-8000-000000000001', 'c2000000-0000-4000-8000-000000000001', 'active', now()),
 ('c3000000-0000-4000-8000-000000000002', 'c1000000-0000-4000-8000-000000000002', 'c2000000-0000-4000-8000-000000000002', 'active', now())
on conflict (id) do nothing;

insert into public.school_membership_roles (school_id, membership_id, role_id)
select 'c1000000-0000-4000-8000-000000000001',
       'c3000000-0000-4000-8000-000000000001', id
from public.roles where slug = 'admin_sekolah'
on conflict do nothing;

insert into public.school_membership_roles (school_id, membership_id, role_id)
select 'c1000000-0000-4000-8000-000000000002',
       'c3000000-0000-4000-8000-000000000002', id
from public.roles where slug = 'guru'
on conflict do nothing;

-- A user who belongs only to Alpha must not obtain Beta access by supplying Beta's ID.
select set_config('request.jwt.claim.sub', 'c2000000-0000-4000-8000-000000000001', false);
do $alpha_isolation$
begin
 if public.my_school_access('c1000000-0000-4000-8000-000000000001') is null then
  raise exception 'Alpha member did not receive Alpha access';
 end if;
 if public.my_school_access('c1000000-0000-4000-8000-000000000002') is not null then
  raise exception 'Alpha-only member obtained Beta access';
 end if;
 if not public.has_school_permission('c1000000-0000-4000-8000-000000000001', 'tenancy_test:alpha_manage') then
  raise exception 'Alpha admin permission was not granted in Alpha';
 end if;
 if public.has_school_permission('c1000000-0000-4000-8000-000000000002', 'tenancy_test:beta_manage') then
  raise exception 'Alpha-only member obtained Beta permission';
 end if;
end;
$alpha_isolation$;

-- Beta member receives only Beta's role and permission.
select set_config('request.jwt.claim.sub', 'c2000000-0000-4000-8000-000000000002', false);
do $beta_isolation$
begin
 if public.my_school_access('c1000000-0000-4000-8000-000000000002') is null then
  raise exception 'Beta member did not receive Beta access';
 end if;
 if public.my_school_access('c1000000-0000-4000-8000-000000000001') is not null then
  raise exception 'Beta-only member obtained Alpha access';
 end if;
 if not public.has_school_permission('c1000000-0000-4000-8000-000000000002', 'tenancy_test:beta_manage') then
  raise exception 'Beta teacher permission was not granted in Beta';
 end if;
 if public.has_school_permission('c1000000-0000-4000-8000-000000000001', 'tenancy_test:alpha_manage') then
  raise exception 'Beta-only member obtained Alpha permission';
 end if;
end;
$beta_isolation$;

-- Platform identity is stored separately and cannot be assigned as a school role.
insert into public.platform_user_roles (user_id, role_code)
values ('c2000000-0000-4000-8000-000000000001', 'super_admin')
on conflict do nothing;

do $platform_role_separation$
declare
 v_platform_role_id uuid;
 v_rejected boolean := false;
begin
 select id into v_platform_role_id from public.roles where slug = 'super_admin';
 if not exists (
  select 1 from public.platform_user_roles
  where user_id = 'c2000000-0000-4000-8000-000000000001'
    and role_code = 'super_admin'
 ) then
  raise exception 'Platform role assignment was not stored in platform_user_roles';
 end if;

 begin
  insert into public.school_membership_roles (school_id, membership_id, role_id)
  values (
   'c1000000-0000-4000-8000-000000000001',
   'c3000000-0000-4000-8000-000000000001',
   v_platform_role_id
  );
 exception when raise_exception then
  v_rejected := true;
 end;

 if not v_rejected then
  raise exception 'Platform role was unexpectedly accepted as a school membership role';
 end if;
end;
$platform_role_separation$;

\\echo 'Two-school RBAC isolation assertions passed.'
