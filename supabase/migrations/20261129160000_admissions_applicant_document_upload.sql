-- Applicant self-service PPDB document uploads.
-- Upload authorization is a short-lived, single-object capability created only
-- after the application number + 256-bit tracking token have been verified.
alter table public.admission_documents
  alter column uploaded_by drop not null;

create table public.admission_document_upload_authorizations (
  id uuid primary key default gen_random_uuid(),
  application_id uuid not null references public.admission_applications(id) on delete cascade,
  document_type text not null check (document_type in ('identity_card','family_card','birth_certificate','diploma','photo','other')),
  object_path text not null unique check (object_path ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}[.](pdf|jpg|png|webp)$'),
  expires_at timestamptz not null default (now() + interval '15 minutes'),
  used_at timestamptz,
  created_at timestamptz not null default now()
);
create index admission_document_upload_authorizations_application_idx
  on public.admission_document_upload_authorizations(application_id, created_at desc);
alter table public.admission_document_upload_authorizations enable row level security;
revoke all on public.admission_document_upload_authorizations from anon, authenticated;

create or replace function public.create_admission_document_upload(
  p_application_number text,
  p_tracking_token text,
  p_document_type text,
  p_extension text
)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  app public.admission_applications%rowtype;
  path text;
  document_count integer;
  type_count integer;
  pending_count integer;
begin
  if p_application_number is null or p_application_number !~ '^SPMB-[0-9]{4}-[0-9]{6}$'
    or p_tracking_token is null or p_tracking_token !~ '^[0-9a-f]{64}$'
    or p_document_type is null or p_document_type not in ('identity_card','family_card','birth_certificate','diploma','photo','other')
    or p_extension is null or p_extension not in ('pdf','jpg','png','webp') then
    raise exception 'Data unggah tidak valid' using errcode = '22023';
  end if;

  select * into app
  from public.admission_applications a
  where a.application_number = p_application_number
    and a.tracking_token_hash = extensions.digest(convert_to(p_tracking_token,'UTF8'),'sha256')
  for update;

  if not found or app.status not in ('submitted','verified') then
    raise exception 'Akses unggah tidak diizinkan' using errcode = '42501';
  end if;

  select count(*) into document_count
  from public.admission_documents d where d.application_id = app.id;
  select count(*) into type_count
  from public.admission_documents d
  where d.application_id = app.id and d.document_type = p_document_type;
  select count(*) into pending_count
  from public.admission_document_upload_authorizations u
  where u.application_id = app.id and u.used_at is null and u.expires_at > now();

  if document_count >= 12 or type_count >= 3 or pending_count >= 3 then
    raise exception 'Batas unggah dokumen tercapai' using errcode = 'P0001';
  end if;

  path := app.id::text || '/' || gen_random_uuid()::text || '.' || p_extension;
  insert into public.admission_document_upload_authorizations(application_id,document_type,object_path)
  values(app.id,p_document_type,path);
  return path;
end;
$$;

create or replace function public.finalize_admission_document_upload(
  p_application_number text,
  p_tracking_token text,
  p_object_path text,
  p_mime_type text,
  p_size_bytes integer
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  app public.admission_applications%rowtype;
  authorization public.admission_document_upload_authorizations%rowtype;
begin
  if p_application_number is null or p_application_number !~ '^SPMB-[0-9]{4}-[0-9]{6}$'
    or p_tracking_token is null or p_tracking_token !~ '^[0-9a-f]{64}$'
    or p_object_path is null
    or p_mime_type is null or p_mime_type not in ('application/pdf','image/jpeg','image/png','image/webp')
    or p_size_bytes is null or p_size_bytes not between 1 and 2097152 then
    raise exception 'Data dokumen tidak valid' using errcode = '22023';
  end if;

  select * into app
  from public.admission_applications a
  where a.application_number = p_application_number
    and a.tracking_token_hash = extensions.digest(convert_to(p_tracking_token,'UTF8'),'sha256')
  for update;
  if not found or app.status not in ('submitted','verified') then
    raise exception 'Akses unggah tidak diizinkan' using errcode = '42501';
  end if;

  select * into authorization
  from public.admission_document_upload_authorizations u
  where u.application_id = app.id
    and u.object_path = p_object_path
    and u.used_at is null
    and u.expires_at > now()
  for update;
  if not found then
    raise exception 'Otorisasi unggah tidak ditemukan atau kedaluwarsa' using errcode = '42501';
  end if;
  if not exists (
    select 1 from storage.objects o
    where o.bucket_id = 'admission-docs'
      and o.name = p_object_path
      and o.metadata ->> 'mimetype' = p_mime_type
      and (o.metadata ->> 'size')::bigint = p_size_bytes
      and (o.metadata ->> 'size')::bigint between 1 and 2097152
  ) then
    raise exception 'File belum tersedia di penyimpanan' using errcode = 'P0002';
  end if;

  insert into public.admission_documents(
    application_id,document_type,object_path,mime_type,size_bytes,uploaded_by
  ) values (
    app.id,authorization.document_type,p_object_path,p_mime_type,p_size_bytes,null
  );
  update public.admission_document_upload_authorizations
  set used_at = now()
  where id = authorization.id;
  return true;
end;
$$;

create or replace function public.can_upload_admission_document(p_object_path text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.admission_document_upload_authorizations u
    where u.object_path = p_object_path
      and u.used_at is null
      and u.expires_at > now()
  );
$$;

create or replace function public.can_cleanup_admission_document_upload(p_object_path text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.admission_document_upload_authorizations u
    where u.object_path = p_object_path
      and u.used_at is null
  );
$$;

revoke all on function public.create_admission_document_upload(text,text,text,text) from public;
revoke all on function public.finalize_admission_document_upload(text,text,text,text,integer) from public;
revoke all on function public.can_upload_admission_document(text) from public;
revoke all on function public.can_cleanup_admission_document_upload(text) from public;
grant execute on function public.create_admission_document_upload(text,text,text,text) to anon, authenticated;
grant execute on function public.finalize_admission_document_upload(text,text,text,text,integer) to anon, authenticated;
grant execute on function public.can_upload_admission_document(text) to anon, authenticated;
grant execute on function public.can_cleanup_admission_document_upload(text) to anon, authenticated;

-- Storage object writes are granted at SQL level but remain constrained by the
-- exact-path RLS policies below and the existing private bucket configuration.
grant usage on schema storage to anon;
grant insert, delete on storage.objects to anon, authenticated;

-- Applicant can upload only the exact random path authorized for their token.
-- Anonymous users receive no SELECT, UPDATE, or public URL access.
drop policy if exists admission_docs_applicant_insert on storage.objects;
create policy admission_docs_applicant_insert on storage.objects
  for insert to anon, authenticated
  with check (
    bucket_id = 'admission-docs'
    and public.can_upload_admission_document(name)
    and (metadata ->> 'size')::bigint between 1 and 2097152
    and metadata ->> 'mimetype' in ('application/pdf','image/jpeg','image/png','image/webp')
  );

drop policy if exists admission_docs_applicant_cleanup on storage.objects;
create policy admission_docs_applicant_cleanup on storage.objects
  for delete to anon, authenticated
  using (
    bucket_id = 'admission-docs'
    and public.can_cleanup_admission_document_upload(name)
  );

comment on table public.admission_document_upload_authorizations is
  'Kapabilitas unggah PPDB sekali pakai, berumur 15 menit, diterbitkan setelah verifikasi token pelacakan.';
comment on function public.create_admission_document_upload(text,text,text,text) is
  'Memverifikasi nomor pendaftaran dan token rahasia sebelum menerbitkan satu path Storage acak untuk unggah dokumen privat.';
comment on function public.finalize_admission_document_upload(text,text,text,text,integer) is
  'Mencatat metadata file privat hanya setelah token, otorisasi sekali pakai, dan objek Storage diverifikasi.';
),
  expires_at timestamptz not null default (now() + interval '15 minutes'),
  used_at timestamptz,
  created_at timestamptz not null default now()
);
create index admission_document_upload_authorizations_application_idx
  on public.admission_document_upload_authorizations(application_id, created_at desc);
alter table public.admission_document_upload_authorizations enable row level security;
revoke all on public.admission_document_upload_authorizations from anon, authenticated;

create or replace function public.create_admission_document_upload(
  p_application_number text,
  p_tracking_token text,
  p_document_type text,
  p_extension text
)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  app public.admission_applications%rowtype;
  path text;
  document_count integer;
  type_count integer;
  pending_count integer;
begin
  if p_application_number is null or p_application_number !~ '^SPMB-[0-9]{4}-[0-9]{6}$'
    or p_tracking_token is null or p_tracking_token !~ '^[0-9a-f]{64}$'
    or p_document_type is null or p_document_type not in ('identity_card','family_card','birth_certificate','diploma','photo','other')
    or p_extension is null or p_extension not in ('pdf','jpg','png','webp') then
    raise exception 'Data unggah tidak valid' using errcode = '22023';
  end if;

  select * into app
  from public.admission_applications a
  where a.application_number = p_application_number
    and a.tracking_token_hash = extensions.digest(convert_to(p_tracking_token,'UTF8'),'sha256')
  for update;

  if not found or app.status not in ('submitted','verified') then
    raise exception 'Akses unggah tidak diizinkan' using errcode = '42501';
  end if;

  select count(*) into document_count
  from public.admission_documents d where d.application_id = app.id;
  select count(*) into type_count
  from public.admission_documents d
  where d.application_id = app.id and d.document_type = p_document_type;
  select count(*) into pending_count
  from public.admission_document_upload_authorizations u
  where u.application_id = app.id and u.used_at is null and u.expires_at > now();

  if document_count >= 12 or type_count >= 3 or pending_count >= 3 then
    raise exception 'Batas unggah dokumen tercapai' using errcode = 'P0001';
  end if;

  path := app.id::text || '/' || gen_random_uuid()::text || '.' || p_extension;
  insert into public.admission_document_upload_authorizations(application_id,document_type,object_path)
  values(app.id,p_document_type,path);
  return path;
end;
$$;

create or replace function public.finalize_admission_document_upload(
  p_application_number text,
  p_tracking_token text,
  p_object_path text,
  p_mime_type text,
  p_size_bytes integer
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  app public.admission_applications%rowtype;
  authorization public.admission_document_upload_authorizations%rowtype;
begin
  if p_application_number is null or p_application_number !~ '^SPMB-[0-9]{4}-[0-9]{6}$'
    or p_tracking_token is null or p_tracking_token !~ '^[0-9a-f]{64}$'
    or p_object_path is null
    or p_mime_type is null or p_mime_type not in ('application/pdf','image/jpeg','image/png','image/webp')
    or p_size_bytes is null or p_size_bytes not between 1 and 2097152 then
    raise exception 'Data dokumen tidak valid' using errcode = '22023';
  end if;

  select * into app
  from public.admission_applications a
  where a.application_number = p_application_number
    and a.tracking_token_hash = extensions.digest(convert_to(p_tracking_token,'UTF8'),'sha256')
  for update;
  if not found or app.status not in ('submitted','verified') then
    raise exception 'Akses unggah tidak diizinkan' using errcode = '42501';
  end if;

  select * into authorization
  from public.admission_document_upload_authorizations u
  where u.application_id = app.id
    and u.object_path = p_object_path
    and u.used_at is null
    and u.expires_at > now()
  for update;
  if not found then
    raise exception 'Otorisasi unggah tidak ditemukan atau kedaluwarsa' using errcode = '42501';
  end if;
  if not exists (
    select 1 from storage.objects o
    where o.bucket_id = 'admission-docs'
      and o.name = p_object_path
      and o.metadata ->> 'mimetype' = p_mime_type
      and (o.metadata ->> 'size')::bigint = p_size_bytes
      and (o.metadata ->> 'size')::bigint between 1 and 2097152
  ) then
    raise exception 'File belum tersedia di penyimpanan' using errcode = 'P0002';
  end if;

  insert into public.admission_documents(
    application_id,document_type,object_path,mime_type,size_bytes,uploaded_by
  ) values (
    app.id,authorization.document_type,p_object_path,p_mime_type,p_size_bytes,null
  );
  update public.admission_document_upload_authorizations
  set used_at = now()
  where id = authorization.id;
  return true;
end;
$$;

create or replace function public.can_upload_admission_document(p_object_path text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.admission_document_upload_authorizations u
    where u.object_path = p_object_path
      and u.used_at is null
      and u.expires_at > now()
  );
$$;

create or replace function public.can_cleanup_admission_document_upload(p_object_path text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.admission_document_upload_authorizations u
    where u.object_path = p_object_path
      and u.used_at is null
  );
$$;

revoke all on function public.create_admission_document_upload(text,text,text,text) from public;
revoke all on function public.finalize_admission_document_upload(text,text,text,text,integer) from public;
revoke all on function public.can_upload_admission_document(text) from public;
revoke all on function public.can_cleanup_admission_document_upload(text) from public;
grant execute on function public.create_admission_document_upload(text,text,text,text) to anon, authenticated;
grant execute on function public.finalize_admission_document_upload(text,text,text,text,integer) to anon, authenticated;
grant execute on function public.can_upload_admission_document(text) to anon, authenticated;
grant execute on function public.can_cleanup_admission_document_upload(text) to anon, authenticated;

-- Storage object writes are granted at SQL level but remain constrained by the
-- exact-path RLS policies below and the existing private bucket configuration.
grant usage on schema storage to anon;
grant insert, delete on storage.objects to anon, authenticated;

-- Applicant can upload only the exact random path authorized for their token.
-- Anonymous users receive no SELECT, UPDATE, or public URL access.
drop policy if exists admission_docs_applicant_insert on storage.objects;
create policy admission_docs_applicant_insert on storage.objects
  for insert to anon, authenticated
  with check (
    bucket_id = 'admission-docs'
    and public.can_upload_admission_document(name)
    and (metadata ->> 'size')::bigint between 1 and 2097152
    and metadata ->> 'mimetype' in ('application/pdf','image/jpeg','image/png','image/webp')
  );

drop policy if exists admission_docs_applicant_cleanup on storage.objects;
create policy admission_docs_applicant_cleanup on storage.objects
  for delete to anon, authenticated
  using (
    bucket_id = 'admission-docs'
    and public.can_cleanup_admission_document_upload(name)
  );

comment on table public.admission_document_upload_authorizations is
  'Kapabilitas unggah PPDB sekali pakai, berumur 15 menit, diterbitkan setelah verifikasi token pelacakan.';
comment on function public.create_admission_document_upload(text,text,text,text) is
  'Memverifikasi nomor pendaftaran dan token rahasia sebelum menerbitkan satu path Storage acak untuk unggah dokumen privat.';
comment on function public.finalize_admission_document_upload(text,text,text,text,integer) is
  'Mencatat metadata file privat hanya setelah token, otorisasi sekali pakai, dan objek Storage diverifikasi.';
