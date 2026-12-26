\echo 'Verify Stage 1C trusted hostname resolution and scoped school permissions'
\i supabase/migrations/20261219093359_tenant_context_helpers.sql
\i supabase/migrations/20261219093521_tenant_hostname_validation_hardening.sql
\i supabase/migrations/20261226170000_tenant_hostname_regex_escape_fix.sql

insert into public.schools (id, slug, name, status) values
 ('b1000000-0000-4000-8000-000000000001', 'context-alpha', 'Context Alpha', 'active'),
 ('b1000000-0000-4000-8000-000000000002', 'context-beta', 'Context Beta', 'active')
on conflict (id) do nothing;

insert into public.school_domains (school_id, hostname, status, verified_at, is_primary) values
 ('b1000000-0000-4000-8000-000000000001', 'alpha.context.example.test', 'verified', now(), true),
 ('b1000000-0000-4000-8000-000000000002', 'beta.context.example.test', 'verified', now(), true),
 ('b1000000-0000-4000-8000-000000000001', 'pending.context.example.test', 'pending', null, false)
on conflict (hostname) do nothing;

insert into public.users (id, email, full_name, is_active, deleted_at)
values
 ('60000000-0000-4000-8000-000000000001', 'tenant-context-alpha@example.test', 'Tenant Context Alpha', true, null),
 ('60000000-0000-4000-8000-000000000002', 'tenant-context-no-membership@example.test', 'Tenant Context No Membership', true, null)
on conflict (id) do nothing;

insert into public.roles (slug, name, is_system) values
 ('admin_sekolah', 'Admin Sekolah', true),
 ('guru', 'Guru', true)
on conflict (slug) do nothing;

insert into public.permissions (code, module, action) values
 ('tenancy:alpha_view', 'tenancy', 'alpha_view'),
 ('tenancy:beta_view', 'tenancy', 'beta_view')
on conflict (code) do nothing;

insert into public.role_permissions (role_id, permission_id)
select r.id, p.id
from public.roles r
cross join public.permissions p
where (r.slug = 'admin_sekolah' and p.code = 'tenancy:alpha_view')
   or (r.slug = 'guru' and p.code = 'tenancy:beta_view')
on conflict do nothing;

insert into public.school_memberships (id, school_id, user_id, status, joined_at) values
 ('b2000000-0000-4000-8000-000000000001', 'b1000000-0000-4000-8000-000000000001',
  '60000000-0000-4000-8000-000000000001', 'active', now()),
 ('b2000000-0000-4000-8000-000000000002', 'b1000000-0000-4000-8000-000000000002',
  '60000000-0000-4000-8000-000000000001', 'active', now())
on conflict (id) do nothing;

insert into public.school_membership_roles (school_id, membership_id, role_id)
select 'b1000000-0000-4000-8000-000000000001',
       'b2000000-0000-4000-8000-000000000001', id
from public.roles where slug = 'admin_sekolah'
on conflict do nothing;

insert into public.school_membership_roles (school_id, membership_id, role_id)
select 'b1000000-0000-4000-8000-000000000002',
       'b2000000-0000-4000-8000-000000000002', id
from public.roles where slug = 'guru'
on conflict do nothing;

select set_config('request.jwt.claim.sub', '60000000-0000-4000-8000-000000000001', false);

do $tenant_context_assertions$
declare
 v_access_a jsonb;
 v_access_b jsonb;
begin
 if (select count(*) from public.resolve_school_by_hostname('alpha.context.example.test')) <> 1 then
  raise exception 'Verified active hostname did not resolve';
 end if;
 if (select count(*) from public.resolve_school_by_hostname('pending.context.example.test')) <> 0 then
  raise exception 'Pending hostname must not resolve';
 end if;
 if (select count(*) from public.resolve_school_by_hostname('bad..context.example.test')) <> 0 then
  raise exception 'Malformed consecutive-dot hostname must not resolve';
 end if;
 begin
  insert into public.school_domains (school_id, hostname, status)
  values ('b1000000-0000-4000-8000-000000000001', 'bad..context.example.test', 'pending');
  raise exception 'Malformed consecutive-dot hostname unexpectedly passed the database constraint';
 exception when check_violation then null;
 end;
 if (select count(*) from public.resolve_school_by_hostname('alpha.context.example.test:443')) <> 0 then
  raise exception 'Resolver must reject a hostname containing a port';
 end if;
 if (select count(*) from public.resolve_school_by_hostname('unknown.context.example.test')) <> 0 then
  raise exception 'Unknown hostname unexpectedly resolved';
 end if;

 v_access_a := public.my_school_access('b1000000-0000-4000-8000-000000000001');
 v_access_b := public.my_school_access('b1000000-0000-4000-8000-000000000002');
 if v_access_a is null or v_access_b is null then
  raise exception 'Active user should receive access context for both memberships';
 end if;
 if v_access_a->'roles' <> '["admin_sekolah"]'::jsonb
    or v_access_b->'roles' <> '["guru"]'::jsonb then
  raise exception 'Membership roles are not scoped to their respective schools';
 end if;

 if not public.has_school_permission('b1000000-0000-4000-8000-000000000001', 'tenancy:alpha_view')
    or public.has_school_permission('b1000000-0000-4000-8000-000000000001', 'tenancy:beta_view') then
  raise exception 'Alpha permission check did not remain tenant-scoped';
 end if;
 if not public.has_school_permission('b1000000-0000-4000-8000-000000000002', 'tenancy:beta_view')
    or public.has_school_permission('b1000000-0000-4000-8000-000000000002', 'tenancy:alpha_view') then
  raise exception 'Beta permission check did not remain tenant-scoped';
 end if;
end;
$tenant_context_assertions$;

-- Suspended and revoked memberships must lose context and permission immediately.
update public.school_memberships
set status = 'suspended'
where id = 'b2000000-0000-4000-8000-000000000002';
do $tenant_context_suspended$
begin
 if public.my_school_access('b1000000-0000-4000-8000-000000000002') is not null
    or public.has_school_permission('b1000000-0000-4000-8000-000000000002', 'tenancy:beta_view') then
  raise exception 'Suspended membership unexpectedly retained access';
 end if;
end;
$tenant_context_suspended$;

update public.school_memberships
set status = 'revoked'
where id = 'b2000000-0000-4000-8000-000000000001';
do $tenant_context_revoked$
begin
 if public.my_school_access('b1000000-0000-4000-8000-000000000001') is not null
    or public.has_school_permission('b1000000-0000-4000-8000-000000000001', 'tenancy:alpha_view') then
  raise exception 'Revoked membership unexpectedly retained access';
 end if;
end;
$tenant_context_revoked$;

-- An authenticated account without a membership must never gain a school context.
select set_config('request.jwt.claim.sub', '60000000-0000-4000-8000-000000000002', false);
do $tenant_context_no_membership$
begin
 if public.my_school_access('b1000000-0000-4000-8000-000000000001') is not null
    or public.has_school_permission('b1000000-0000-4000-8000-000000000001', 'tenancy:alpha_view') then
  raise exception 'User without membership unexpectedly gained school access';
 end if;
end;
$tenant_context_no_membership$;

do $tenant_context_grants$
begin
 if has_function_privilege('anon', 'public.my_school_access(uuid)', 'EXECUTE')
    or has_function_privilege('anon', 'public.has_school_permission(uuid,text)', 'EXECUTE') then
  raise exception 'Tenant membership helpers must not be executable by anon';
 end if;
 if not has_function_privilege('authenticated', 'public.my_school_access(uuid)', 'EXECUTE')
    or not has_function_privilege('authenticated', 'public.has_school_permission(uuid,text)', 'EXECUTE') then
  raise exception 'Authenticated role must be able to execute scoped access helpers';
 end if;
end;
$tenant_context_grants$;

\echo 'Stage 1C tenant context assertions passed.'
