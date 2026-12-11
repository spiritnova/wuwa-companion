-- WuWa Companion online: accounts, friends and shared builds.
-- Run this once in Supabase: SQL Editor > New query > paste > Run.
--
-- Who can do what:
--   profiles       everyone signed in sees their own profile and the people they share a friend link with
--   friendships    you see the links you're part of; changes go through the functions below
--   shared_builds  you write your own builds; your accepted friends can read them; nobody else can
--   login_codes    no direct access; only put_login_code / take_login_code touch it
--
-- Sign-in handoff (the app opens from a file, so it can't receive the login itself):
--   1. the app makes a random pair id and a PKCE secret, and opens Supabase's sign-in with the secret's hash
--   2. after Discord/Google, Supabase sends the browser to the website with a one-time code
--   3. the website stores that code under the pair id (put_login_code)
--   4. the app picks it up (take_login_code) and swaps it for a session using the secret only it has
--   The stored code is useless without that secret, and it's deleted on pick-up or after 10 minutes.

-- ---------- profiles ----------
create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  username text not null unique check (username ~ '^[a-z0-9_]{3,20}$'),
  display_name text not null check (char_length(display_name) between 1 and 30),
  avatar text check (char_length(avatar) <= 60),
  created_at timestamptz not null default now()
);

-- ---------- friendships ----------
-- one row per pair: requester asked, addressee answers. Declining or removing deletes the row.
create table public.friendships (
  requester uuid not null references public.profiles (id) on delete cascade,
  addressee uuid not null references public.profiles (id) on delete cascade,
  status text not null default 'pending' check (status in ('pending', 'accepted')),
  created_at timestamptz not null default now(),
  accepted_at timestamptz,
  primary key (requester, addressee),
  check (requester <> addressee)
);
create unique index friendships_one_per_pair on public.friendships (least(requester, addressee), greatest(requester, addressee));
create index friendships_addressee on public.friendships (addressee);

-- ---------- shared builds ----------
-- one row per shared character: the raw build (echoes, stats, weapon). Each app grades them itself.
create table public.shared_builds (
  owner uuid not null references public.profiles (id) on delete cascade,
  char_key text not null check (char_length(char_key) between 1 and 80),
  data jsonb not null check (jsonb_typeof(data) = 'object' and octet_length(data::text) <= 65536),
  app_version text check (char_length(app_version) <= 20),
  updated_at timestamptz not null default now(),
  primary key (owner, char_key)
);

-- ---------- login handoff ----------
create table public.login_codes (
  pair text primary key check (pair ~ '^[0-9a-f]{32,64}$'),
  code text not null check (char_length(code) between 8 and 200),
  created_at timestamptz not null default now()
);

-- ---------- row level security ----------
alter table public.profiles enable row level security;
alter table public.friendships enable row level security;
alter table public.shared_builds enable row level security;
alter table public.login_codes enable row level security;

-- true when the signed-in user and `other` are accepted friends
create function public.is_friend(other uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.friendships f
    where f.status = 'accepted'
      and ((f.requester = (select auth.uid()) and f.addressee = other)
        or (f.addressee = (select auth.uid()) and f.requester = other)));
$$;

create policy "profiles: read own and linked" on public.profiles for select to authenticated
  using (id = (select auth.uid()) or exists (
    select 1 from public.friendships f
    where (f.requester = (select auth.uid()) and f.addressee = profiles.id)
       or (f.addressee = (select auth.uid()) and f.requester = profiles.id)));
create policy "profiles: create own" on public.profiles for insert to authenticated
  with check (id = (select auth.uid()));
create policy "profiles: edit own" on public.profiles for update to authenticated
  using (id = (select auth.uid())) with check (id = (select auth.uid()));

create policy "friendships: read own links" on public.friendships for select to authenticated
  using ((select auth.uid()) in (requester, addressee));

create policy "builds: read own and friends'" on public.shared_builds for select to authenticated
  using (owner = (select auth.uid()) or public.is_friend(owner));
create policy "builds: add own" on public.shared_builds for insert to authenticated
  with check (owner = (select auth.uid()));
create policy "builds: edit own" on public.shared_builds for update to authenticated
  using (owner = (select auth.uid())) with check (owner = (select auth.uid()));
create policy "builds: delete own" on public.shared_builds for delete to authenticated
  using (owner = (select auth.uid()));

-- ---------- table access for the Data API (RLS above still decides which rows) ----------
grant select, insert on public.profiles to authenticated;
grant update (username, display_name, avatar) on public.profiles to authenticated;
grant select on public.friendships to authenticated;
grant select, insert, update, delete on public.shared_builds to authenticated;
-- login_codes: no grants on purpose

-- ---------- keep builds tidy ----------
create function public.builds_touch() returns trigger
language plpgsql set search_path = '' as $$
begin
  if tg_op = 'INSERT' and (select count(*) from public.shared_builds b where b.owner = new.owner) >= 300 then
    raise exception 'too many shared builds';
  end if;
  new.updated_at := now();
  return new;
end $$;
create trigger shared_builds_touch before insert or update on public.shared_builds
  for each row execute function public.builds_touch();

-- ---------- friend functions (called from the app) ----------
-- returns: sent, accepted (they had already asked you), already_sent, already_friends, not_found, self, no_profile, too_many
create function public.send_friend_request(p_username text) returns text
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  them uuid;
  st text;
begin
  if me is null then raise exception 'not signed in'; end if;
  if not exists (select 1 from public.profiles where id = me) then return 'no_profile'; end if;
  select id into them from public.profiles where username = lower(trim(p_username));
  if them is null then return 'not_found'; end if;
  if them = me then return 'self'; end if;
  select status into st from public.friendships where requester = me and addressee = them;
  if st = 'accepted' then return 'already_friends'; end if;
  if st = 'pending' then return 'already_sent'; end if;
  select status into st from public.friendships where requester = them and addressee = me;
  if st = 'accepted' then return 'already_friends'; end if;
  if st = 'pending' then
    update public.friendships set status = 'accepted', accepted_at = now() where requester = them and addressee = me;
    return 'accepted';
  end if;
  if (select count(*) from public.friendships where requester = me and status = 'pending') >= 50
     or (select count(*) from public.friendships where status = 'accepted' and me in (requester, addressee)) >= 300 then
    return 'too_many';
  end if;
  insert into public.friendships (requester, addressee) values (me, them);
  return 'sent';
end $$;

-- returns: accepted, declined, not_found, too_many
create function public.answer_friend_request(p_from uuid, p_accept boolean) returns text
language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'not signed in'; end if;
  if not exists (select 1 from public.friendships where requester = p_from and addressee = me and status = 'pending') then
    return 'not_found';
  end if;
  if not p_accept then
    delete from public.friendships where requester = p_from and addressee = me and status = 'pending';
    return 'declined';
  end if;
  if (select count(*) from public.friendships where status = 'accepted' and me in (requester, addressee)) >= 300 then
    return 'too_many';
  end if;
  update public.friendships set status = 'accepted', accepted_at = now()
    where requester = p_from and addressee = me and status = 'pending';
  return 'accepted';
end $$;

-- removes a friend, or cancels a request you sent
create function public.remove_friend(p_other uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'not signed in'; end if;
  delete from public.friendships
    where (requester = me and addressee = p_other) or (requester = p_other and addressee = me);
end $$;

-- "Delete my online data": removes the account; profile, friend links and shared builds go with it
create function public.delete_my_account() returns void
language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'not signed in'; end if;
  delete from auth.users where id = me;
end $$;

-- ---------- login handoff functions (called by the website and the app, before sign-in) ----------
create function public.put_login_code(p_pair text, p_code text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  delete from public.login_codes where created_at < now() - interval '10 minutes';
  if (select count(*) from public.login_codes) >= 500 then raise exception 'busy, try again in a few minutes'; end if;
  insert into public.login_codes (pair, code) values (lower(p_pair), p_code) on conflict (pair) do nothing;
end $$;

create function public.take_login_code(p_pair text) returns text
language plpgsql security definer set search_path = '' as $$
declare c text;
begin
  delete from public.login_codes
    where pair = lower(p_pair) and created_at > now() - interval '10 minutes'
    returning code into c;
  return c;
end $$;

-- ---------- who may call which function ----------
-- Postgres lets everyone run new functions by default, so take that away first
revoke execute on function public.is_friend(uuid) from public, anon;
revoke execute on function public.builds_touch() from public, anon, authenticated;
revoke execute on function public.send_friend_request(text) from public, anon;
revoke execute on function public.answer_friend_request(uuid, boolean) from public, anon;
revoke execute on function public.remove_friend(uuid) from public, anon;
revoke execute on function public.delete_my_account() from public, anon;
revoke execute on function public.put_login_code(text, text) from public;
revoke execute on function public.take_login_code(text) from public;

grant execute on function public.is_friend(uuid) to authenticated;
grant execute on function public.send_friend_request(text) to authenticated;
grant execute on function public.answer_friend_request(uuid, boolean) to authenticated;
grant execute on function public.remove_friend(uuid) to authenticated;
grant execute on function public.delete_my_account() to authenticated;
grant execute on function public.put_login_code(text, text) to anon, authenticated;
grant execute on function public.take_login_code(text) to anon, authenticated;
