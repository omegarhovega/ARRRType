-- Lock down the public total_games counter.
--
-- The original "Public (Update)" RLS policy allowed anyone holding the public
-- anon key (which ships in the JS bundle) to UPDATE total_games to arbitrary
-- values; the counter was vandalized to 500,000,000+ this way. Writes now go
-- through a SECURITY DEFINER function that can only record one game at a
-- time, with bounded inputs.

-- 1. Remove direct write access for API roles
drop policy if exists "Public (Update)" on "public"."total_games";
revoke insert, update, delete, truncate on table "public"."total_games" from anon, authenticated;

-- 2. Replace the old (unused, unvalidated) increment helper
drop function if exists public.increment_total_games();

create or replace function public.record_game(
  time_elapsed_ms bigint,
  wpm_bucket integer default null,
  gross_wpm_bucket integer default null,
  accuracy_bucket integer default null
) returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  -- A single game may add between 0 and 30 minutes of play time.
  if time_elapsed_ms is null or time_elapsed_ms < 0 or time_elapsed_ms > 1800000 then
    raise exception 'invalid time_elapsed_ms';
  end if;

  -- Bucket indexes must be supplied together (game modes without WPM stats
  -- supply none) and must be valid 0-based indexes into the 20 buckets.
  if (wpm_bucket is null) <> (gross_wpm_bucket is null)
     or (wpm_bucket is null) <> (accuracy_bucket is null) then
    raise exception 'bucket indexes must be supplied together';
  end if;

  if wpm_bucket is not null and (
       wpm_bucket not between 0 and 19
       or gross_wpm_bucket not between 0 and 19
       or accuracy_bucket not between 0 and 19) then
    raise exception 'bucket index out of range';
  end if;

  update public.total_games
  set total_count = total_count + 1,
      total_time  = total_time + time_elapsed_ms,
      -- Postgres arrays are 1-based; client indexes are 0-based.
      wpmbuckets = case when wpm_bucket is null then wpmbuckets
                        else wpmbuckets[1:wpm_bucket]
                             || (wpmbuckets[wpm_bucket + 1] + 1)
                             || wpmbuckets[wpm_bucket + 2:20] end,
      grosswpmbuckets = case when gross_wpm_bucket is null then grosswpmbuckets
                        else grosswpmbuckets[1:gross_wpm_bucket]
                             || (grosswpmbuckets[gross_wpm_bucket + 1] + 1)
                             || grosswpmbuckets[gross_wpm_bucket + 2:20] end,
      accuracybuckets = case when accuracy_bucket is null then accuracybuckets
                        else accuracybuckets[1:accuracy_bucket]
                             || (accuracybuckets[accuracy_bucket + 1] + 1)
                             || accuracybuckets[accuracy_bucket + 2:20] end
  where id = 1;
end;
$$;

-- Only the API roles may call it; it runs with the owner's privileges.
revoke all on function public.record_game(bigint, integer, integer, integer) from public;
grant execute on function public.record_game(bigint, integer, integer, integer) to anon, authenticated;

-- 3. Reset the vandalized counter to an honest estimate.
-- The WPM histogram (only incremented by stat-recording games) summed to
-- 7,590 at the time of the fix; games without stats also count, so ~8,000
-- is a conservative estimate. Adjust if better data is available.
update public.total_games set total_count = 8000 where id = 1 and total_count > 100000;
