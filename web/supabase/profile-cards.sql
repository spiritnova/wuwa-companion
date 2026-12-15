-- WuWa Companion online: profile cards (namecard, title, favourite resonators, birthday, UID).
-- Run this once in Supabase, after schema.sql: SQL Editor > New query > paste > Run.
--
-- Who can do what:
--   profile_cards  you write your own card; you and your accepted friends can read it.
--                  Someone who only sent you a request can't: your UID and birthday stay with friends.
--
-- The app works without this table too (cards then show only the name and picture).

create table public.profile_cards (
  owner uuid primary key references public.profiles (id) on delete cascade,
  namecard integer check (namecard between 80060000 and 80099999),
  title integer check (title between 100000 and 119999),
  favs text[] check (favs is null or (cardinality(favs) <= 3 and octet_length(array_to_string(favs, '|')) <= 200)),
  bday text check (bday ~ '^(0[1-9]|1[0-2])-(0[1-9]|[12][0-9]|3[01])$'),
  uid text check (uid ~ '^[0-9]{6,12}$'),
  updated_at timestamptz not null default now()
);

alter table public.profile_cards enable row level security;

create policy "cards: read own and friends'" on public.profile_cards for select to authenticated
  using (owner = (select auth.uid()) or public.is_friend(owner));
create policy "cards: add own" on public.profile_cards for insert to authenticated
  with check (owner = (select auth.uid()));
create policy "cards: edit own" on public.profile_cards for update to authenticated
  using (owner = (select auth.uid())) with check (owner = (select auth.uid()));
create policy "cards: delete own" on public.profile_cards for delete to authenticated
  using (owner = (select auth.uid()));

grant select, insert, update, delete on public.profile_cards to authenticated;

create function public.cards_touch() returns trigger
language plpgsql set search_path = '' as $$
begin
  new.updated_at := now();
  return new;
end $$;
create trigger profile_cards_touch before insert or update on public.profile_cards
  for each row execute function public.cards_touch();
