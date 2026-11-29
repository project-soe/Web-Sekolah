-- Retain only active/recent PPDB rate-limit windows and expose a bounded
-- cleanup entry point to trusted schedulers (never to public API roles).
create or replace function public.cleanup_admission_rate_limit_buckets(
  p_batch_size integer default 5000
)
returns integer
language plpgsql
security definer
set search_path=''
as $$
declare deleted_count integer;
begin
  if p_batch_size is null or p_batch_size < 1 or p_batch_size > 20000 then
    raise exception 'Invalid cleanup batch size' using errcode='22023';
  end if;

  with expired as (
    select bucket_key
    from public.admission_rate_limit_buckets
    where window_started_at < now() - interval '48 hours'
    order by window_started_at, bucket_key
    limit p_batch_size
    for update skip locked
  )
  delete from public.admission_rate_limit_buckets b
  using expired e
  where b.bucket_key=e.bucket_key;

  get diagnostics deleted_count = row_count;
  return deleted_count;
end;
$$;

revoke all on function public.cleanup_admission_rate_limit_buckets(integer) from public, anon, authenticated;
grant execute on function public.cleanup_admission_rate_limit_buckets(integer) to service_role;

comment on function public.cleanup_admission_rate_limit_buckets(integer) is
  'Deletes at most p_batch_size inactive PPDB rate-limit buckets older than 48 hours. Intended for a trusted scheduled job; execute as service_role.';
