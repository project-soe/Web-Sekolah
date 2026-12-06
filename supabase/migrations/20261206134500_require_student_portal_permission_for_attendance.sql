-- Require the active student portal permission before exposing attendance history.
-- Keep the same SECURITY DEFINER/search_path and EXECUTE grants as the original RPC.
create or replace function public.my_student_attendance()
returns table(attendance_date date, class_name text, status text, note text)
language sql
stable
security definer
set search_path = ''
as $$
  select
    s.attendance_date,
    cg.name,
    e.status,
    e.note
  from public.student_portal_accounts spa
  join public.attendance_entries e on e.student_id = spa.student_id
  join public.attendance_sessions s
    on s.id = e.session_id
   and s.status in ('submitted', 'locked')
  join public.class_groups cg on cg.id = s.class_group_id
  where spa.user_id = (select auth.uid())
    and public.has_permission('student_portal:view')
  order by s.attendance_date desc;
$$;

comment on function public.my_student_attendance() is
  'Returns finalized attendance only for the authenticated user with student_portal:view permission.';
