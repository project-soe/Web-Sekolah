alter table public.school_settings
  add column if not exists establishment_decree_number text check (char_length(establishment_decree_number) <= 100),
  add column if not exists establishment_decree_date date,
  add column if not exists establishment_issuer text check (char_length(establishment_issuer) <= 200),
  add column if not exists operational_decree_number text check (char_length(operational_decree_number) <= 100),
  add column if not exists operational_decree_date date,
  add column if not exists operational_valid_until date,
  add column if not exists operational_issuer text check (char_length(operational_issuer) <= 200),
  add column if not exists accreditation_status text check (accreditation_status in ('A','B','C','Tidak Terakreditasi','Belum Terakreditasi')),
  add column if not exists accreditation_score numeric(5,2) check (accreditation_score between 0 and 100),
  add column if not exists accreditation_decree_number text check (char_length(accreditation_decree_number) <= 100),
  add column if not exists accreditation_date date,
  add column if not exists accreditation_valid_until date,
  add column if not exists accreditation_issuer text check (char_length(accreditation_issuer) <= 200);

comment on column public.school_settings.establishment_decree_number is 'Nomor SK pendirian sekolah.';
comment on column public.school_settings.operational_decree_number is 'Nomor SK izin operasional sekolah.';
comment on column public.school_settings.accreditation_status is 'Peringkat/status akreditasi sekolah.';
