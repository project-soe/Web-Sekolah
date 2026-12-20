-- Stage 3A: separate platform-session lookup.
-- This function returns only the calling active user's platform role codes.
-- It does not grant school membership or tenant permissions.

create or replace function public.my_platform_access()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when count(pur.role_code) = 0 then null
    else jsonb_build_object(
      'role_codes',
      jsonb_agg(pur.role_code order by pur.role_code)
    )
  end
  from public.users as u
  join public.platform_user_roles as pur on pur.user_id = u.id
  where (select auth.uid()) is not null
    and u.id = (select auth.uid())
    and u.is_active
    and u.deleted_at is null;
$$;

revoke all on function public.my_platform_access() from public, anon;
grant execute on function public.my_platform_access() to authenticated, service_role;

comment on function public.my_platform_access() is
  'Returns only the calling active user platform role codes; does not imply school membership or permissions.';
