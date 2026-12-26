-- Lobby invites and in-game ratings. Run once in Supabase, after ratings.sql and friends.sql.
alter table koul_accounts add column if not exists seen_at timestamptz;

create table if not exists koul_invites (
  from_id uuid not null references koul_accounts on delete cascade,
  to_id uuid not null references koul_accounts on delete cascade,
  room text not null,
  sent_at timestamptz not null default now(),
  primary key (from_id, to_id)
);
alter table koul_invites enable row level security;

-- Marks me as available. With p_take, hands over my newest invite, once.
create or replace function koul_inbox(p_code uuid, p_take boolean)
returns json language plpgsql security definer set search_path = public as $$
declare me uuid; inv record;
begin
  update koul_accounts set seen_at = now() where code = p_code returning id into me;
  if me is null or not p_take then return null; end if;
  delete from koul_invites where to_id = me and sent_at < now() - interval '2 minutes';
  select i.from_id, i.room, a.name into inv
  from koul_invites i join koul_accounts a on a.id = i.from_id
  where i.to_id = me order by i.sent_at desc limit 1;
  if not found then return null; end if;
  delete from koul_invites where from_id = inv.from_id and to_id = me;
  return json_build_object('name', inv.name, 'room', inv.room);
end $$;

create or replace function koul_invite_list(p_code uuid)
returns json language sql security definer set search_path = public as $$
  select coalesce(json_agg(json_build_object('code', o.friend_code, 'name', o.name, 'rating', o.rating,
      'online', coalesce(o.seen_at > now() - interval '20 seconds', false))
    order by o.seen_at > now() - interval '20 seconds' desc nulls last, o.rating desc), '[]'::json)
  from koul_accounts me
  join koul_friends f on f.accepted and me.id in (f.from_id, f.to_id)
  join koul_accounts o on o.id = case when f.from_id = me.id then f.to_id else f.from_id end
  where me.code = p_code
$$;

-- Only accepted friends can be invited.
create or replace function koul_invite(p_code uuid, p_friend text, p_room text)
returns boolean language plpgsql security definer set search_path = public as $$
declare me uuid; other uuid;
begin
  select id into me from koul_accounts where code = p_code;
  select id into other from koul_accounts where friend_code = upper(p_friend);
  if not exists (select 1 from koul_friends where accepted
                 and ((from_id = me and to_id = other) or (from_id = other and to_id = me))) then
    return false;
  end if;
  insert into koul_invites (from_id, to_id, room) values (me, other, upper(left(p_room, 6)))
  on conflict (from_id, to_id) do update set room = excluded.room, sent_at = now();
  return true;
end $$;

-- Ratings of everyone in a match; delta is filled in once it has finished.
create or replace function koul_match_ratings(p_match uuid)
returns json language sql security definer set search_path = public as $$
  select json_build_object(
    'done', exists (select 1 from koul_matches where id = p_match and finished_at is not null),
    'players', coalesce((
      select json_agg(json_build_object('seat', p.seat, 'rating', coalesce(p.rating, a.rating), 'delta', p.delta))
      from koul_match_players p join koul_accounts a on a.id = p.account_id
      where p.match_id = p_match), '[]'::json))
$$;
