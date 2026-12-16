-- Replace the v1 policies with owner-based Row Level Security.
--
-- Identity: Supabase trusts Clerk as a third-party auth provider, so every request
-- from a signed-in user carries a Clerk JWT. Its `sub` claim is the Clerk user id,
-- the same value v1 stores in companions.author and session_history.user_id.
--
-- `(select auth.jwt() ->> 'sub')` is wrapped in a sub-select on purpose: Postgres
-- then evaluates it once per query instead of once per row.

-- 1. Drop the v1 policies --------------------------------------------------------
-- "Clerk" allowed any signed-in user to insert/update/delete any row.
-- "All" let signed-out visitors read every user's session history.
drop policy if exists "All"   on public.companions;
drop policy if exists "Clerk" on public.companions;
drop policy if exists "All"   on public.session_history;
drop policy if exists "Clerk" on public.session_history;

-- 2. companions: public library, owner-only writes -------------------------------
create policy "companions are readable by everyone"
  on public.companions for select
  to anon, authenticated
  using (true);

create policy "users create companions as themselves"
  on public.companions for insert
  to authenticated
  with check (author = (select auth.jwt() ->> 'sub'));

create policy "users update their own companions"
  on public.companions for update
  to authenticated
  using (author = (select auth.jwt() ->> 'sub'))
  with check (author = (select auth.jwt() ->> 'sub'));

create policy "users delete their own companions"
  on public.companions for delete
  to authenticated
  using (author = (select auth.jwt() ->> 'sub'));

-- 3. session_history: private to its owner ---------------------------------------
create policy "users read their own sessions"
  on public.session_history for select
  to authenticated
  using (user_id = (select auth.jwt() ->> 'sub'));

create policy "users record their own sessions"
  on public.session_history for insert
  to authenticated
  with check (user_id = (select auth.jwt() ->> 'sub'));

create policy "users delete their own sessions"
  on public.session_history for delete
  to authenticated
  using (user_id = (select auth.jwt() ->> 'sub'));
-- No update policy: a finished session is never edited.

-- 4. Defence in depth: signed-out visitors can only read companions --------------
revoke insert, update, delete, truncate on public.companions from anon;
revoke all on public.session_history from anon;

-- 5. Column fixes ----------------------------------------------------------------
-- A random default can never match a real companion, so require the caller to set it.
alter table public.session_history alter column companion_id drop default;

-- Fill the owner columns from the JWT when the caller omits them.
alter table public.companions      alter column author  set default (auth.jwt() ->> 'sub');
alter table public.session_history alter column user_id set default (auth.jwt() ->> 'sub');
