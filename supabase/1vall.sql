-- 1 vs All ratings. Run once in Supabase, after ratings.sql.
-- Fixed points, not an ELO formula. With n teammates:
--   the solo wins: solo +10 x n, each teammate -10   (1v3: +30 and -10)
--   the team wins: solo  -3 x n, each teammate  +3   (1v3:  -9 and  +3)

-- p_solo: the seat id of the player who stood alone. Host only, once.
create or replace function koul_finish_1vall(p_code uuid, p_match uuid, p_solo text, p_solo_won boolean)
returns boolean language plpgsql security definer set search_path = public as $$
declare m koul_matches; n int; mates int;
begin
  select * into m from koul_matches where id = p_match for update;
  if not found or m.finished_at is not null
     or m.host is distinct from (select id from koul_accounts where code = p_code) then
    return false;
  end if;
  select count(*), count(*) filter (where seat <> p_solo) into n, mates
  from koul_match_players where match_id = p_match;
  update koul_matches set finished_at = now() where id = p_match;
  -- Both sides must have entered the match.
  if mates < 1 or n <> mates + 1 then return false; end if;

  update koul_match_players set
    place = case when (seat = p_solo) = p_solo_won then 1 else 2 end,
    players = n,
    delta = case
      when seat = p_solo then mates * (case when p_solo_won then 10 else -3 end)
      else case when p_solo_won then -10 else 3 end
    end
  where match_id = p_match;

  update koul_accounts a set rating = greatest(100, a.rating + p.delta),
    games = a.games + 1, wins = a.wins + (p.place = 1)::int
  from koul_match_players p
  where p.match_id = p_match and p.account_id = a.id and p.delta is not null;
  update koul_match_players p set rating = a.rating
  from koul_accounts a where p.match_id = p_match and p.account_id = a.id;
  return true;
end $$;
