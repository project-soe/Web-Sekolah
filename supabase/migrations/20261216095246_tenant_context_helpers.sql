-- Stage 1C: trusted tenant resolution and membership-scoped access helpers.
-- Hostname selects a tenant only; it never grants membership or permission.
-- Legacy global RBAC remains unchanged until a separately reviewed cutover.

create or replace function public.resolve_school_by_hostname(p_hostname text)
returns table (school_id uuid, school_slug text, school_name text)
language sql
stable
security definer
set search_path = ''
as $$
  select s.id, s.slug, s.name
  from public.school_domains as d
  join public.schools as s on s.id = d.school_id
  where p_hostname is not null
    and p_hostname = lower(btrim(p_hostname))
    and length(p_hostname) between 1 and 253
    and p_hostname !~ '[/:?#@]'
    and p_hostname ~ '^[a-z0-9](?:[a-z0-9.-]*[a-z0-9])?$'
    and p_hostname !~ '\.\.'
    and d.hostname = p_hostname
    and d.status = 'verified'
    and d.verified_at is not null
    and s.status = 'active'
  limit 1;
$$;

create or replace function public.my_school_access(p_school_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'school_id', s.id,
    'school_slug', s.slug,
    'school_name', s.name,
    'membership_id', m.id,
    'roles', coalesce((
      select jsonb_agg(distinct r.slug order by r.slug)
      from public.school_membership_roles as mr
      join public.roles as r on r.id = mr.role_id
      where mr.school_id = s.id
        and mr.membership_id = m.id
    ), '[]'::jsonb),
    'permissions', coalesce((
      select jsonb_agg(distinct p.code order by p.code)
      from public.school_membership_roles as mr
      join public.role_permissions as rp on rp.role_id = mr.role_id
      join public.permissions as p on p.id = rp.permission_id
      where mr.school_id = s.id
        and mr.membership_id = m.id
    ), '[]'::jsonb)
  )
  from public.schools as s
  join public.school_memberships as m on m.school_id = s.id
  join public.users as u on u.id = m.user_id
  where s.id = p_school_id
    and s.status = 'active'
    and m.status = 'active'
    and m.user_id = (select auth.uid())
    and u.is_active
    and u.deleted_at is null
  limit 1;
$$;

create or replace function public.has_school_permission(
  p_school_id uuid,
  p_permission_code text
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.schools as s
    join public.school_memberships as m on m.school_id = s.id
    join public.users as u on u.id = m.user_id
    join public.school_membership_roles as mr
      on mr.school_id = m.school_id
     and mr.membership_id = m.id
    join public.role_permissions as rp on rp.role_id = mr.role_id
    join public.permissions as p on p.id = rp.permission_id
    where s.id = p_school_id
      and s.status = 'active'
      and m.status = 'active'
      and m.user_id = (select auth.uid())
      and u.is_active
      and u.deleted_at is null
      and p.code = p_permission_code
      and p_permission_code is not null
      and length(p_permission_code) > 0
  );
$$;

-- No PUBLIC execute. Hostname lookup is intentionally public but returns only
-- the active tenant's public identity; access helpers are authenticated-only.
revoke all on function public.resolve_school_by_hostname(text) from public;
revoke all on function public.my_school_access(uuid) from public, anon;
revoke all on function public.has_school_permission(uuid, text) from public, anon;

grant execute on function public.resolve_school_by_hostname(text)
  to anon, authenticated, service_role;
grant execute on function public.my_school_access(uuid),
  public.has_school_permission(uuid, text)
  to authenticated, service_role;

comment on function public.resolve_school_by_hostname(text) is
  'Resolves an active school from a verified hostname. Hostname resolution is not authorization.';
comment on function public.my_school_access(uuid) is
  'Returns the calling authenticated user membership, roles and permissions for one active school; NULL when not an active member.';
comment on function public.has_school_permission(uuid, text) is
  'Checks one permission against the calling user active membership in the specified active school.';
