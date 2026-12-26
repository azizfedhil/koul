-- 1v1 ratings. Run once in Supabase, after ratings.sql.
-- The app calls this once per match (not per round). It is koul_finish for two
-- players with the ELO change multiplied by 1.75, so K is 56 instead of 32.

-- p_order: the two seat ids, winner first. Host only, once.
create or replace function koul_finish_1v1(p_code uuid, p_match uuid, p_order text[])
returns boolean language plpgsql security definer set search_path = public as $$
declare m koul_matches; n int;
begin
  if cardinality(p_order) is distinct from 2 then return false; end if;
  select * into m from koul_matches where id = p_match for update;
  if not found or m.finished_at is not null
     or m.host is distinct from (select id from koul_accounts where code = p_code) then
    return false;
  end if;
  update koul_match_players p set place = o.i, players = 2
  from unnest(p_order) with ordinality o(seat, i)
  where p.match_id = p_match and p.seat = o.seat;
  get diagnostics n = row_count;
  update koul_matches set finished_at = now() where id = p_match;
  if n <> 2 then return false; end if;

  update koul_match_players p set delta = d.delta
  from (
    select x.account_id, round(1.75 * 32.0 *
      ((x.place < y.place)::int - 1 / (1 + power(10, (b.rating - a.rating) / 400.0)))) as delta
    from koul_match_players x
    join koul_match_players y on y.match_id = x.match_id and y.account_id <> x.account_id
    join koul_accounts a on a.id = x.account_id
    join koul_accounts b on b.id = y.account_id
    where x.match_id = p_match and x.place is not null and y.place is not null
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
