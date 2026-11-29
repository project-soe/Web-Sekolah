-- Private PPDB document attachments for authorized admissions staff.
create table public.admission_documents (
  id uuid primary key default gen_random_uuid(),
  application_id uuid not null references public.admission_applications(id) on delete cascade,
  document_type text not null check (document_type in ('identity_card','family_card','birth_certificate','diploma','photo','other')),
  object_path text not null unique check (object_path ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}\.(pdf|jpg|png|webp)$'),
  mime_type text not null check (mime_type in ('application/pdf','image/jpeg','image/png','image/webp')),
  size_bytes integer not null check (size_bytes between 1 and 2097152),
  uploaded_by uuid not null references public.users(id) on delete restrict,
  created_at timestamptz not null default now()
);
create index admission_documents_application_idx
  on public.admission_documents(application_id, created_at desc);

alter table public.admission_documents enable row level security;
revoke all on public.admission_documents from anon, authenticated;
grant select, insert, delete on public.admission_documents to authenticated;

create policy admission_documents_staff_read on public.admission_documents
  for select to authenticated using (public.has_permission('admissions:documents'));
create policy admission_documents_staff_insert on public.admission_documents
  for insert to authenticated with check (
    public.has_permission('admissions:documents')
    and uploaded_by = (select auth.uid())
    and exists (select 1 from public.admission_applications a where a.id = application_id)
  );
create policy admission_documents_staff_delete on public.admission_documents
  for delete to authenticated using (public.has_permission('admissions:delete'));

-- Storage writes are scoped to an existing application folder. Reads are
-- limited to registered objects, so arbitrary bucket paths cannot be listed.
drop policy if exists admission_docs_select on storage.objects;
create policy admission_docs_select on storage.objects for select to authenticated
  using (
    bucket_id = 'admission-docs'
    and public.has_permission('admissions:documents')
    and exists (select 1 from public.admission_documents d where d.object_path = name)
  );
create policy admission_docs_insert on storage.objects for insert to authenticated
  with check (
    bucket_id = 'admission-docs'
    and public.has_permission('admissions:documents')
    and (storage.foldername(name))[1] ~ '^[0-9a-f-]{36}$'
    and exists (
      select 1 from public.admission_applications a
      where a.id::text = (storage.foldername(name))[1]
    )
  );
drop policy if exists admission_docs_delete on storage.objects;
create policy admission_docs_delete on storage.objects for delete to authenticated
  using (
    bucket_id = 'admission-docs'
    and public.has_permission('admissions:delete')
    and exists (select 1 from public.admission_documents d where d.object_path = name)
  );

comment on table public.admission_documents is
  'Metadata dokumen PPDB; file disimpan privat dan hanya dapat diakses petugas dengan admissions:documents.';
