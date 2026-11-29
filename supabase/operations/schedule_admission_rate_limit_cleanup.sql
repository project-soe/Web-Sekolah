-- Run once after enabling the Supabase pg_cron extension.
-- Idempotently installs/replaces the hourly cleanup schedule.
do $$
declare existing_job_id bigint;
begin
  if to_regnamespace('cron') is null then
    raise exception 'pg_cron is not enabled. Enable the cron extension, then rerun this script.';
  end if;

  execute 'select jobid from cron.job where jobname = $1'
    into existing_job_id using 'admission-rate-limit-cleanup';

  if existing_job_id is not null then
    execute 'select cron.unschedule($1)' using existing_job_id;
  end if;

  execute 'select cron.schedule($1, $2, $3)'
    using 'admission-rate-limit-cleanup',
          '17 * * * *',
          'select public.cleanup_admission_rate_limit_buckets(5000);';
end;
$$;

-- Verify after installation:
-- select jobid, jobname, schedule, command, active
-- from cron.job where jobname = 'admission-rate-limit-cleanup';
