-- Wrap auth.uid() as (select auth.uid()) in RLS policies so Postgres
-- evaluates it once per query instead of once per row
-- (Supabase advisor 0003_auth_rls_initplan).

alter policy "Update own profile" on public.profiles
  using ((select auth.uid()) = id) with check ((select auth.uid()) = id);

alter policy "Insert own profile" on public.profiles
  with check ((select auth.uid()) = id);

alter policy "Select own stats" on public.user_stats
  using ((select auth.uid()) = user_id);

alter policy "Insert own stats" on public.user_stats
  with check ((select auth.uid()) = user_id);

alter policy "Update own stats" on public.user_stats
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

alter policy "Delete own stats" on public.user_stats
  using ((select auth.uid()) = user_id);

alter policy "Update own profile name" on public.profile_names
  using ((select auth.uid()) = id) with check ((select auth.uid()) = id);
