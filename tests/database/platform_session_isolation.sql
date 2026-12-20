\\echo '25. Verify platform session is isolated from school membership'
\\i supabase/migrations/20261220100000_platform_access_rpc.sql

-- The fixtures below already exist from tenant_two_school_rbac_isolation.sql.
insert into public.platform_user_roles (user_id, role_code)
values
 ('c2000000-0000-4000-8000-000000000001', 'super_admin'),
 ('c2000000-0000-4000-8000-000000000002', 'platform_support')
on conflict do nothing;

select set_config('request.jwt.claim.sub', 'c2000000-0000-4000-8000-000000000001', false);
do $platform_admin_session$
declare
 v_access jsonb := public.my_platform_access();
begin
 if v_access is null
   or not (v_access -> 'role_codes' @> '["super_admin"]'::jsonb)
   or (v_access -> 'role_codes' @> '["platform_support"]'::jsonb) then
  raise exception 'Super-admin platform session returned an incorrect role set: %', v_access;
 end if;

 -- Platform role does not create school membership in Beta.
 if public.my_school_access('c1000000-0000-4000-8000-000000000002') is not null then
  raise exception 'Platform role unexpectedly created school membership';
 end if;
end;
$platform_admin_session$;

select set_config('request.jwt.claim.sub', 'c2000000-0000-4000-8000-000000000002', false);
do $platform_support_session$
declare
 v_access jsonb := public.my_platform_access();
begin
 if v_access is null
   or not (v_access -> 'role_codes' @> '["platform_support"]'::jsonb)
   or (v_access -> 'role_codes' @> '["super_admin"]'::jsonb) then
  raise exception 'Platform-support session returned an incorrect role set: %', v_access;
 end if;

 -- Platform support has no automatic membership in Alpha.
 if public.my_school_access('c1000000-0000-4000-8000-000000000001') is not null then
  raise exception 'Platform support unexpectedly received school membership';
 end if;
end;
$platform_support_session$;

select set_config('request.jwt.claim.sub', '', false);
do $anonymous_platform_session$
begin
 if public.my_platform_access() is not null then
  raise exception 'Anonymous caller unexpectedly received platform roles';
 end if;
end;
$anonymous_platform_session$;

do $platform_rpc_acl$
begin
 if has_function_privilege('anon', 'public.my_platform_access()', 'EXECUTE') then
  raise exception 'Anonymous role unexpectedly has EXECUTE on platform access RPC';
 end if;
 if not has_function_privilege('authenticated', 'public.my_platform_access()', 'EXECUTE') then
  raise exception 'Authenticated role is missing EXECUTE on platform access RPC';
 end if;
end;
$platform_rpc_acl$;

\\echo 'Platform session isolation assertions passed.'
