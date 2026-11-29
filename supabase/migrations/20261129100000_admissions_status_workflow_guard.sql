-- Enforce the admissions review workflow at the database boundary.
-- A verifier may only move submitted applications to verified; final decisions
-- require the separate admissions:decide permission and a verified application.
create or replace function public.guard_admission_application_review()
returns trigger
language plpgsql
set search_path = ''
as $function$
begin
  if new.status is distinct from old.status then
    if old.status = 'submitted' and new.status = 'verified' then
      if not public.has_permission('admissions:verify') then
        raise exception 'Tidak memiliki izin verifikasi PPDB' using errcode = '42501';
      end if;
    elsif old.status = 'verified' and new.status in ('accepted', 'rejected', 'waitlisted') then
      if not public.has_permission('admissions:decide') then
        raise exception 'Tidak memiliki izin keputusan PPDB' using errcode = '42501';
      end if;
    else
      raise exception 'Perpindahan status pengajuan tidak diizinkan' using errcode = '23514';
    end if;

    new.reviewed_at := now();
    new.reviewed_by := (select auth.uid());
  else
    -- Review metadata is system-owned; notes-only updates cannot spoof it.
    new.reviewed_at := old.reviewed_at;
    new.reviewed_by := old.reviewed_by;
  end if;

  return new;
end;
$function$;

revoke all on function public.guard_admission_application_review() from public, anon, authenticated;
create trigger admission_applications_review_guard
  before update on public.admission_applications
  for each row execute function public.guard_admission_application_review();

comment on function public.guard_admission_application_review() is
  'Memastikan verifikasi dan keputusan PPDB mengikuti urutan status serta permission terpisah pada database.';
