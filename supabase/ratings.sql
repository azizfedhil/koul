-- Accounts and ELO. Run once in Supabase: SQL Editor > New query > paste > Run.
create table if not exists koul_accounts (
  id uuid primary key default gen_random_uuid(),
  code uuid not null unique,            -- the player's secret account code
  name text not null default '',
  rating int not null default 1000,
  games int not null default 0,
  wins int not null default 0
);
create table if not exists koul_matches (
  id uuid primary key,
  host uuid references koul_accounts,
  finished_at timestamptz
);
create table if not exists koul_match_players (
  match_id uuid references koul_matches on delete cascade,
  account_id uuid references koul_accounts on delete cascade,
  seat text not null,
  place int,
  players int,
  delta int,
  rating int,
  primary key (match_id, account_id),
  unique (match_id, seat)
);
-- No policies on purpose: the app can only reach these through the functions below.
alter table koul_accounts enable row level security;
alter table koul_matches enable row level security;
alter table koul_match_players enable row level security;

create or replace function koul_me(p_code uuid, p_name text default '', p_create boolean default true)
returns json language plpgsql security definer set search_path = public as $$
declare a koul_accounts;
begin
  if p_create then
    insert into koul_accounts (code) values (p_code) on conflict (code) do nothing;
  end if;
  update koul_accounts set name = left(p_name, 12) where code = p_code and p_name <> '';
  select * into a from koul_accounts where code = p_code;
  if not found then return null; end if;
  return json_build_object('rating', a.rating, 'games', a.games, 'wins', a.wins,
    'history', coalesce((select json_agg(h) from (
      select m.finished_at::date as day, p.place, p.players, p.delta, p.rating
      from koul_match_players p join koul_matches m on m.id = p.match_id
      where p.account_id = a.id and p.delta is not null
      order by m.finished_at desc limit 20) h), '[]'::json));
end $$;

-- Every player enters the match with their own code, so nobody can rate a stranger.
create or replace function koul_join(p_code uuid, p_match uuid, p_seat text, p_host boolean, p_name text)
returns boolean language plpgsql security definer set search_path = public as $$
declare me uuid;
begin
  perform koul_me(p_code, p_name);
  select id into me from koul_accounts where code = p_code;
  insert into koul_matches (id) values (p_match) on conflict do nothing;
  if p_host then
    update koul_matches set host = me where id = p_match and host is null;
  end if;
  if exists (select 1 from koul_matches where id = p_match and finished_at is null) then
    insert into koul_match_players (match_id, account_id, seat) values (p_match, me, p_seat)
    on conflict do nothing;
  end if;
  return true;
end $$;

-- p_order: seat ids from the winner down to the first one out. Host only, once.
create or replace function koul_finish(p_code uuid, p_match uuid, p_order text[])
returns boolean language plpgsql security definer set search_path = public as $$
declare m koul_matches; n int;
begin
  select * into m from koul_matches where id = p_match for update;
  if not found or m.finished_at is not null
     or m.host is distinct from (select id from koul_accounts where code = p_code) then
    return false;
  end if;
  update koul_match_players p set place = o.i, players = cardinality(p_order)
  from unnest(p_order) with ordinality o(seat, i)
  where p.match_id = p_match and p.seat = o.seat;
  get diagnostics n = row_count;
  update koul_matches set finished_at = now() where id = p_match;
  if n < 2 then return false; end if;

  -- Multiplayer ELO: each pair counts as a duel, K = 32 shared over the opponents.
  update koul_match_players p set delta = d.delta
  from (
    select x.account_id, round(32.0 / count(*) *
      sum((x.place < y.place)::int - 1 / (1 + power(10, (b.rating - a.rating) / 400.0)))) as delta
    from koul_match_players x
    join koul_match_players y on y.match_id = x.match_id and y.account_id <> x.account_id
    join koul_accounts a on a.id = x.account_id
    join koul_accounts b on b.id = y.account_id
    where x.match_id = p_match and x.place is not null and y.place is not null
    group by x.account_id
  ) d
  where p.match_id = p_match and p.account_id = d.account_id;

  update koul_accounts a set rating = greatest(100, a.rating + p.delta),
    games = a.games + 1, wins = a.wins + (p.place = 1)::int
  from koul_match_players p
  where p.match_id = p_match and p.account_id = a.id and p.delta is not null;
  update koul_match_players p set rating = a.rating
  from koul_accounts a where p.match_id = p_match and p.account_id = a.id;
  return true;
end $$;
