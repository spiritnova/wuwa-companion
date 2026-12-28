-- Gacha Hub: one profile per game (your name in that game, and its UID if you choose to show it).
-- Run this in Supabase, after schema.sql and profile-cards.sql: SQL Editor > New query > paste > Run.
-- Running it a second time is harmless.
--
-- Who can do what:
--   game_profiles  you write your own. Your accepted friends can read the ones you show, nobody else can.
--   games_played   someone with an open friend request (sent or received) learns only WHICH games you show:
--                  no name, no UID.
--
-- The UID is only ever sent when you turn it on. The Wuthering Waves one stays in profile_cards, where the WuWa app keeps it,
-- so there is a single switch for it.

create table if not exists public.game_profiles (
  owner uuid not null references public.profiles (id) on delete cascade,
  game text not null check (game ~ '^[a-z0-9]{2,20}$'),
  name text check (char_length(name) between 1 and 30),
  uid text check (uid is null or (uid ~ '^[0-9]{6,15}$' and game <> 'wuwa')),
  shown boolean not null default true,
  updated_at timestamptz not null default now(),
  primary key (owner, game)
);

alter table public.game_profiles enable row level security;

drop policy if exists "games: read own and friends'" on public.game_profiles;
create policy "games: read own and friends'" on public.game_profiles for select to authenticated
  using (owner = (select auth.uid()) or (shown and public.is_friend(owner)));
drop policy if exists "games: add own" on public.game_profiles;
create policy "games: add own" on public.game_profiles for insert to authenticated
  with check (owner = (select auth.uid()));
drop policy if exists "games: edit own" on public.game_profiles;
create policy "games: edit own" on public.game_profiles for update to authenticated
  using (owner = (select auth.uid())) with check (owner = (select auth.uid()));
drop policy if exists "games: delete own" on public.game_profiles;
create policy "games: delete own" on public.game_profiles for delete to authenticated
  using (owner = (select auth.uid()));

revoke all on public.game_profiles from anon;
grant select, insert, update, delete on public.game_profiles to authenticated;

create or replace function public.game_profiles_touch() returns trigger
language plpgsql set search_path = '' as $$
begin
  if tg_op = 'INSERT' and (select count(*) from public.game_profiles g where g.owner = new.owner) >= 60 then
    raise exception 'too many games';
  end if;
  new.updated_at := now();
  return new;
end $$;
drop trigger if exists game_profiles_touch on public.game_profiles;
create trigger game_profiles_touch before insert or update on public.game_profiles
  for each row execute function public.game_profiles_touch();

-- which games the people you share a friend link with play, open requests included
create or replace function public.games_played() returns table (owner uuid, game text)
language sql stable security definer set search_path = '' as $$
  select g.owner, g.game from public.game_profiles g
  where g.shown and exists (
    select 1 from public.friendships f
    where (f.requester = (select auth.uid()) and f.addressee = g.owner)
       or (f.addressee = (select auth.uid()) and f.requester = g.owner));
$$;

revoke execute on function public.game_profiles_touch() from public, anon, authenticated;
revoke execute on function public.games_played() from public, anon;
grant execute on function public.games_played() to authenticated;
