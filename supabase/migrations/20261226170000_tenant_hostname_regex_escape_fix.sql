-- Correct hostname consecutive-dot validation without backslash escaping.
-- The production definition inspected on 2026-12-26 contained an over-escaped
-- regex (`\\\\.\\\\.`) that did not reject values such as `a..b`.
-- Bracket expressions avoid SQL/JSON/client escaping ambiguity.

do $hostname_validation_preflight$
begin
  if exists (
    select 1
    from public.school_domains
    where hostname ~ '[.][.]'
  ) then
    raise exception
      'Cannot harden school hostname validation: existing consecutive-dot hostnames require explicit review';
  end if;
end;
$hostname_validation_preflight$;

alter table public.school_domains
  drop constraint if exists school_domains_hostname_format;

alter table public.school_domains
  add constraint school_domains_hostname_format check (
    hostname = lower(hostname)
    and hostname = btrim(hostname)
    and length(hostname) between 1 and 253
    and hostname !~ '[/:?#@]'
    and hostname ~ '^[a-z0-9](?:[a-z0-9.-]*[a-z0-9])?$'
    and hostname !~ '[.][.]'
  );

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
    and p_hostname !~ '[.][.]'
    and d.hostname = p_hostname
    and d.status = 'verified'
    and d.verified_at is not null
    and s.status = 'active'
  limit 1;
$$;
