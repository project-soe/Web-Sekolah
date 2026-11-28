-- PPDB/SPMB: public intake is disabled until an authorized operator opens it.
create sequence public.admission_application_number_seq;

create table public.admissions_settings (
  id boolean primary key default true check (id),
  is_open boolean not null default false,
  opens_at timestamptz,
  closes_at timestamptz,
  instructions text not null default '' check (char_length(instructions) <= 10000),
  updated_at timestamptz not null default now(),
  updated_by uuid references public.users(id) on delete set null,
  check (closes_at is null or opens_at is null or closes_at > opens_at)
);
insert into public.admissions_settings (id, is_open) values (true, false);
create trigger admissions_settings_updated_at before update on public.admissions_settings
  for each row execute function public.set_updated_at();

create table public.admission_applications (
  id uuid primary key default gen_random_uuid(),
  application_number text not null unique,
  full_name text not null check (char_length(btrim(full_name)) between 2 and 150),
  gender text not null check (gender in ('male','female')) ,
  birth_place text not null check (char_length(btrim(birth_place)) between 2 and 100),
  birth_date date not null,
  origin_school text not null check (char_length(btrim(origin_school)) between 2 and 200),
  address text not null check (char_length(btrim(address)) between 5 and 1000),
  guardian_name text not null check (char_length(btrim(guardian_name)) between 2 and 150),
  guardian_phone text not null check (char_length(btrim(guardian_phone)) between 8 and 30),
  email text check (email is null or (char_length(email) <= 254 and email ~* '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$')),
  department_id uuid references public.departments(id) on delete set null,
  status text not null default 'submitted'
    check (status in ('submitted','verified','accepted','rejected','waitlisted')) ,
  admin_notes text check (admin_notes is null or char_length(admin_notes) <= 3000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewed_by uuid references public.users(id) on delete set null
);
create index admission_applications_status_created_idx
  on public.admission_applications(status, created_at desc);
create index admission_applications_name_idx
  on public.admission_applications using gin (full_name extensions.gin_trgm_ops);
create trigger admission_applications_updated_at before update on public.admission_applications
  for each row execute function public.set_updated_at();

alter table public.admissions_settings enable row level security;
alter table public.admission_applications enable row level security;
revoke all on public.admissions_settings, public.admission_applications from anon, authenticated;
grant select on public.admissions_settings to anon, authenticated;
grant update (is_open, opens_at, closes_at, instructions, updated_by) on public.admissions_settings to authenticated;
grant select, update (status, admin_notes, reviewed_at, reviewed_by) on public.admission_applications to authenticated;
create policy admissions_settings_public_read on public.admissions_settings
  for select to anon, authenticated using (true);
create policy admissions_settings_update on public.admissions_settings
  for update to authenticated using (public.has_permission('admissions:update'))
  with check (public.has_permission('admissions:update'));
create policy admission_applications_admin_read on public.admission_applications
  for select to authenticated using (public.has_permission('admissions:view'));
create policy admission_applications_admin_update on public.admission_applications
  for update to authenticated using (public.has_permission('admissions:verify') or public.has_permission('admissions:decide'))
  with check (public.has_permission('admissions:verify') or public.has_permission('admissions:decide'));

create or replace function public.submit_admission_application(
  p_full_name text, p_gender text, p_birth_place text, p_birth_date date,
  p_origin_school text, p_address text, p_guardian_name text,
  p_guardian_phone text, p_email text, p_department_id uuid
) returns text
language plpgsql security definer set search_path = '' as $$
declare
  cfg public.admissions_settings%rowtype;
  application_no text;
begin
  select * into cfg from public.admissions_settings where id = true;
  if not found or not cfg.is_open
    or (cfg.opens_at is not null and now() < cfg.opens_at)
    or (cfg.closes_at is not null and now() >= cfg.closes_at) then
    raise exception 'Pendaftaran sedang tidak dibuka' using errcode = '55000';
  end if;
  if p_full_name is null or char_length(btrim(p_full_name)) not between 2 and 150
    or p_gender not in ('male','female')
    or p_birth_place is null or char_length(btrim(p_birth_place)) not between 2 and 100
    or p_birth_date is null or p_birth_date >= current_date
    or p_origin_school is null or char_length(btrim(p_origin_school)) not between 2 and 200
    or p_address is null or char_length(btrim(p_address)) not between 5 and 1000
    or p_guardian_name is null or char_length(btrim(p_guardian_name)) not between 2 and 150
    or p_guardian_phone is null or p_guardian_phone !~ '^[0-9+(). -]{8,30}$'
    or (p_email is not null and (char_length(p_email) > 254 or p_email !~* '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$')) then
    raise exception 'Data pendaftaran tidak valid' using errcode = '22023';
  end if;
  if p_department_id is not null and not exists (
    select 1 from public.departments d where d.id = p_department_id and d.is_published
  ) then
    raise exception 'Program keahlian tidak tersedia' using errcode = '22023';
  end if;
  application_no := 'SPMB-' || to_char(now() at time zone 'Asia/Jakarta', 'YYYY') || '-' ||
    lpad(nextval('public.admission_application_number_seq')::text, 6, '0');
  insert into public.admission_applications (
    application_number, full_name, gender, birth_place, birth_date, origin_school,
    address, guardian_name, guardian_phone, email, department_id
  ) values (
    application_no, btrim(p_full_name), p_gender, btrim(p_birth_place), p_birth_date,
    btrim(p_origin_school), btrim(p_address), btrim(p_guardian_name),
    regexp_replace(p_guardian_phone, '\s+', '', 'g'), nullif(lower(btrim(p_email)), ''), p_department_id
  );
  return application_no;
end;
$$;
revoke all on function public.submit_admission_application(text,text,text,date,text,text,text,text,text,uuid) from public, authenticated;
grant execute on function public.submit_admission_application(text,text,text,date,text,text,text,text,text,uuid) to anon;
comment on table public.admission_applications is
  'Data pribadi pendaftar PPDB/SPMB; tidak boleh dibaca oleh anon atau pendaftar lain.';
comment on function public.submit_admission_application(text,text,text,date,text,text,text,text,text,uuid) is
  'Public intake endpoint. Validates application window and writes without exposing applicant rows.';
