-- Private, append-only status history for applicant-facing PPDB tracking.
create table public.admission_status_events (
  id bigint generated always as identity primary key,
  application_id uuid not null references public.admission_applications(id) on delete cascade,
  status text not null check (status in ('submitted','verified','accepted','rejected','waitlisted')),
  created_at timestamptz not null default now()
);
create index admission_status_events_application_created_idx
  on public.admission_status_events(application_id, created_at, id);
alter table public.admission_status_events enable row level security;
revoke all on public.admission_status_events from public, anon, authenticated;

create or replace function public.record_admission_status_event()
returns trigger
language plpgsql
security definer
set search_path=''
as $$
begin
  if tg_op = 'INSERT' then
    insert into public.admission_status_events(application_id,status,created_at)
    values(new.id,new.status,new.created_at);
  elsif new.status is distinct from old.status then
    insert into public.admission_status_events(application_id,status,created_at)
    values(new.id,new.status,coalesce(new.reviewed_at,now()));
  end if;
  return new;
end;
$$;
revoke all on function public.record_admission_status_event() from public, anon, authenticated;
create trigger admission_applications_status_history
  after insert or update of status on public.admission_applications
  for each row execute function public.record_admission_status_event();

create or replace function public.track_admission_application(
  p_application_number text,p_tracking_token text
)
returns jsonb
language plpgsql
security definer
set search_path=''
as $$
declare result jsonb;
begin
 if p_application_number is null or p_application_number !~ '^SPMB-[0-9]{4}-[0-9]{6}$'
 or p_tracking_token is null or p_tracking_token !~ '^[0-9a-f]{64}$' then
   return null;
 end if;
 select jsonb_build_object(
   'application_number',a.application_number,
   'status',a.status,
   'created_at',a.created_at,
   'reviewed_at',a.reviewed_at,
   'status_history',coalesce((
     select jsonb_agg(jsonb_build_object('status',e.status,'created_at',e.created_at) order by e.created_at,e.id)
     from public.admission_status_events e where e.application_id=a.id
   ),'[]'::jsonb)
 ) into result
 from public.admission_applications a
 where a.application_number=p_application_number
   and a.tracking_token_hash=extensions.digest(convert_to(p_tracking_token,'UTF8'),'sha256');
 return result;
end;
$$;
revoke all on function public.track_admission_application(text,text) from public;
grant execute on function public.track_admission_application(text,text) to anon,authenticated;

comment on table public.admission_status_events is
  'Append-only PPDB status transitions; no applicant PII or internal notes are stored.';
comment on function public.track_admission_application(text,text) is
  'Returns only application number, current status, timestamps and status history after bearer-token verification.';
