-- Scope row-level security to the row owner.
--
-- The previous policies checked only the role (authenticated), never row
-- ownership, so any signed-in user could update anyone's profile (coins,
-- levels, username), read/modify/delete anyone's user_stats, and rename any
-- profile_names entry. Client code only ever touches the user's own rows,
-- so scoping these is not a behavior change for legitimate use.
-- (The games table is intentionally left open for anonymous PvP; locking it
-- down requires moving gameplay writes behind validated RPCs - future work.)

-- profiles: write own row only (SELECT stays open to authenticated users,
-- used for opponent display in multiplayer)
drop policy if exists "Update (authenticated)" on public.profiles;
create policy "Update own profile" on public.profiles
  for update to authenticated
  using (auth.uid() = id) with check (auth.uid() = id);

drop policy if exists "Insert (authenticated)" on public.profiles;
create policy "Insert own profile" on public.profiles
  for insert to authenticated
  with check (auth.uid() = id);

-- user_stats: all access limited to own rows
drop policy if exists "Select (Authenticated)" on public.user_stats;
create policy "Select own stats" on public.user_stats
  for select to authenticated
  using (auth.uid() = user_id);

drop policy if exists "Insert (Authenticated)" on public.user_stats;
create policy "Insert own stats" on public.user_stats
  for insert to authenticated
  with check (auth.uid() = user_id);

drop policy if exists "Update (Authenticated)" on public.user_stats;
create policy "Update own stats" on public.user_stats
  for update to authenticated
  using (auth.uid() = user_id) with check (auth.uid() = user_id);

drop policy if exists "Delete (authenticated)" on public.user_stats;
create policy "Delete own stats" on public.user_stats
  for delete to authenticated
  using (auth.uid() = user_id);

-- profile_names: rename own entry only (public SELECT stays)
drop policy if exists "Allow update (private)" on public.profile_names;
create policy "Update own profile name" on public.profile_names
  for update to authenticated
  using (auth.uid() = id) with check (auth.uid() = id);

-- Pin search_path on functions that lacked it (Supabase advisor 0011)
alter function public.update_username_in_profile_names() set search_path = public;
alter function public.handle_new_user() set search_path = public;
alter function public.update_heartbeat(game_id text, user_id text) set search_path = public;
alter function public.clean_up_old_games() set search_path = public;

-- Auth trigger functions are not API endpoints (advisors 0028/0029)
revoke execute on function public.handle_new_user() from public, anon, authenticated;
revoke execute on function public.handle_new_user_name() from public, anon, authenticated;
