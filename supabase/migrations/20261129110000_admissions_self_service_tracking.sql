-- Self-service PPDB status tracking with a high-entropy bearer token.
-- Only a SHA-256 digest is stored; the raw token is shown to the applicant once.
alter table public.admission_applications
  add column tracking_token_hash bytea;

create unique index admission_applications_tracking_token_hash_idx
  on public.admission_applications(tracking_token_hash)
  where tracking_token_hash is not null;

drop function public.submit_admission_application(text,text,text,date,text,text,text,text,text,uuid);

create function public.submit_admission_application(
  p_full_name text,p_gender text,p_birth_place text,p_birth_date date,
  p_origin_school text,p_address text,p_guardian_name text,p_guardian_phone text,
  p_email text,p_department_id uuid,p_tracking_token text
)
returns text
language plpgsql
security definer
set search_path=''
as $$
declare cfg public.admissions_settings%rowtype; app_no text; token_hash bytea;
begin
 select * into cfg from public.admissions_settings where id=true;
 if not found or not cfg.is_open or (cfg.opens_at is not null and now()<cfg.opens_at)
   or (cfg.closes_at is not null and now()>=cfg.closes_at) then
   raise exception 'Pendaftaran sedang tidak dibuka' using errcode='55000';
 end if;
 if p_tracking_token is null or p_tracking_token !~ '^[0-9a-f]{64}$' then
   raise exception 'Token pelacakan tidak valid' using errcode='22023';
 end if;
 if p_full_name is null or char_length(btrim(p_full_name)) not between 2 and 150
 or p_gender is null or p_gender not in('male','female')
 or p_birth_place is null or char_length(btrim(p_birth_place)) not between 2 and 100
 or p_birth_date is null or p_birth_date>=current_date
 or p_origin_school is null or char_length(btrim(p_origin_school)) not between 2 and 200
 or p_address is null or char_length(btrim(p_address)) not between 5 and 1000
 or p_guardian_name is null or char_length(btrim(p_guardian_name)) not between 2 and 150
 or p_guardian_phone is null or p_guardian_phone !~ '^[0-9+(). -]{8,30}$'
 or (p_email is not null and (char_length(p_email)>254 or p_email !~* '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$')) then
   raise exception 'Data pendaftaran tidak valid' using errcode='22023';
 end if;
 if p_department_id is not null and not exists(
   select 1 from public.departments d where d.id=p_department_id and d.is_published
 ) then
   raise exception 'Program keahlian tidak tersedia' using errcode='22023';
 end if;
 token_hash:=extensions.digest(convert_to(p_tracking_token,'UTF8'),'sha256');
 app_no:='SPMB-'||to_char(now() at time zone 'Asia/Jakarta','YYYY')||'-'||
   lpad(nextval('public.admission_application_number_seq')::text,6,'0');
 insert into public.admission_applications(
   application_number,full_name,gender,birth_place,birth_date,origin_school,address,
   guardian_name,guardian_phone,email,department_id,tracking_token_hash
 ) values (
   app_no,btrim(p_full_name),p_gender,btrim(p_birth_place),p_birth_date,btrim(p_origin_school),
   btrim(p_address),btrim(p_guardian_name),regexp_replace(p_guardian_phone,'\s+','','g'),
   nullif(lower(btrim(p_email)),''),p_department_id,token_hash
 );
 return app_no;
end;
$$;

revoke all on function public.submit_admission_application(text,text,text,date,text,text,text,text,text,uuid,text) from public;
grant execute on function public.submit_admission_application(text,text,text,date,text,text,text,text,text,uuid,text) to anon,authenticated;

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
   'reviewed_at',a.reviewed_at
 ) into result
 from public.admission_applications a
 where a.application_number=p_application_number
   and a.tracking_token_hash=extensions.digest(convert_to(p_tracking_token,'UTF8'),'sha256');
 return result;
end;
$$;
revoke all on function public.track_admission_application(text,text) from public;
grant execute on function public.track_admission_application(text,text) to anon,authenticated;

comment on column public.admission_applications.tracking_token_hash is
  'SHA-256 digest of a 256-bit applicant tracking token; raw token is never persisted.';
comment on function public.track_admission_application(text,text) is
  'Returns only application number, status and timestamps after bearer-token verification; never exposes applicant PII or admin notes.';
