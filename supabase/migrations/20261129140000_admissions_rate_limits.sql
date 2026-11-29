-- Database-enforced throttling for public PPDB submission and tracking RPCs.
-- Only one-way digests of network/application identifiers are persisted.
create table public.admission_rate_limit_buckets (
  bucket_key bytea primary key,
  window_started_at timestamptz not null,
  hit_count integer not null check (hit_count > 0)
);
alter table public.admission_rate_limit_buckets enable row level security;
revoke all on public.admission_rate_limit_buckets from public, anon, authenticated;

create or replace function public.admission_request_ip()
returns text
language plpgsql
security definer
set search_path=''
as $$
declare headers jsonb; candidate text; normalized text;
begin
  begin
    headers := nullif(current_setting('request.headers', true), '')::jsonb;
  exception when others then
    return null;
  end;
  candidate := coalesce(headers->>'x-real-ip', split_part(coalesce(headers->>'x-forwarded-for',''), ',', 1));
  candidate := nullif(btrim(candidate), '');
  if candidate is null then return null; end if;
  begin
    normalized := (candidate::inet)::text;
  exception when invalid_text_representation then
    return null;
  end;
  return normalized;
end;
$$;
revoke all on function public.admission_request_ip() from public, anon, authenticated;

create or replace function public.consume_admission_rate_limit(
  p_scope text, p_identifier text, p_max_hits integer, p_window_seconds integer
)
returns boolean
language plpgsql
security definer
set search_path=''
as $$
declare bucket bytea; hits integer; started timestamptz;
begin
  if p_scope is null or p_scope !~ '^[a-z_]{1,32}$'
    or p_identifier is null or char_length(p_identifier) not between 1 and 300
    or p_max_hits < 1 or p_max_hits > 10000
    or p_window_seconds < 1 or p_window_seconds > 86400 then
    raise exception 'Invalid admission rate-limit configuration' using errcode='22023';
  end if;
  bucket := extensions.digest(convert_to(p_scope || ':' || p_identifier, 'UTF8'), 'sha256');
  insert into public.admission_rate_limit_buckets(bucket_key, window_started_at, hit_count)
  values(bucket, now(), 1)
  on conflict (bucket_key) do update set
    window_started_at = case
      when public.admission_rate_limit_buckets.window_started_at
        <= now() - make_interval(secs => p_window_seconds) then now()
      else public.admission_rate_limit_buckets.window_started_at
    end,
    hit_count = case
      when public.admission_rate_limit_buckets.window_started_at
        <= now() - make_interval(secs => p_window_seconds) then 1
      else public.admission_rate_limit_buckets.hit_count + 1
    end
  returning hit_count, window_started_at into hits, started;
  return hits <= p_max_hits;
end;
$$;
revoke all on function public.consume_admission_rate_limit(text,text,integer,integer) from public, anon, authenticated;

-- Replace only the two public RPCs; their signatures and successful response
-- contracts remain unchanged.
create or replace function public.submit_admission_application(
  p_full_name text,p_gender text,p_birth_place text,p_birth_date date,
  p_origin_school text,p_address text,p_guardian_name text,p_guardian_phone text,
  p_email text,p_department_id uuid,p_tracking_token text
)
returns text
language plpgsql
security definer
set search_path=''
as $$
declare
  cfg public.admissions_settings%rowtype;
  app_no text;
  token_hash bytea;
  client_ip text;
  normalized_phone text;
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

  client_ip := public.admission_request_ip();
  if client_ip is null then
    raise exception 'Konteks jaringan tidak tersedia' using errcode='42501';
  end if;
  if not public.consume_admission_rate_limit('submit_ip',client_ip,5,3600) then
    raise exception 'Terlalu banyak pengajuan dari jaringan ini. Coba lagi nanti.' using errcode='P0001';
  end if;
  normalized_phone := regexp_replace(p_guardian_phone,'\s+','','g');
  if not public.consume_admission_rate_limit('submit_phone',normalized_phone,3,3600) then
    raise exception 'Nomor kontak telah mencapai batas pengajuan. Coba lagi nanti.' using errcode='P0001';
  end if;

  token_hash:=extensions.digest(convert_to(p_tracking_token,'UTF8'),'sha256');
  app_no:='SPMB-'||to_char(now() at time zone 'Asia/Jakarta','YYYY')||'-'||
    lpad(nextval('public.admission_application_number_seq')::text,6,'0');
  insert into public.admission_applications(
    application_number,full_name,gender,birth_place,birth_date,origin_school,address,
    guardian_name,guardian_phone,email,department_id,tracking_token_hash
  ) values (
    app_no,btrim(p_full_name),p_gender,btrim(p_birth_place),p_birth_date,btrim(p_origin_school),
    btrim(p_address),btrim(p_guardian_name),normalized_phone,
    nullif(lower(btrim(p_email)),''),p_department_id,token_hash
  );
  return app_no;
end;
$$;
revoke all on function public.submit_admission_application(text,text,text,date,text,text,text,text,text,uuid,text) from public;
grant execute on function public.submit_admission_application(text,text,text,date,text,text,text,text,text,uuid,text) to anon, authenticated;

create or replace function public.track_admission_application(
  p_application_number text,p_tracking_token text
)
returns jsonb
language plpgsql
security definer
set search_path=''
as $$
declare result jsonb; client_ip text;
begin
  if p_application_number is null or p_application_number !~ '^SPMB-[0-9]{4}-[0-9]{6}$'
    or p_tracking_token is null or p_tracking_token !~ '^[0-9a-f]{64}$' then
    return null;
  end if;
  client_ip := public.admission_request_ip();
  if client_ip is null then
    raise exception 'Konteks jaringan tidak tersedia' using errcode='42501';
  end if;
  if not public.consume_admission_rate_limit('track_ip',client_ip,30,60)
    or not public.consume_admission_rate_limit('track_application',p_application_number,10,60) then
    raise exception 'Terlalu banyak percobaan pelacakan. Coba lagi sebentar.' using errcode='P0001';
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

comment on table public.admission_rate_limit_buckets is
  'Private hashed fixed-window counters for public PPDB RPC abuse protection; identifiers are not stored in plaintext.';
comment on function public.admission_request_ip() is
  'Reads the trusted ingress client address from PostgREST request headers and normalizes it; missing/invalid context fails closed.';
