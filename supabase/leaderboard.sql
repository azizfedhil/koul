-- Leaderboard. Run once in Supabase, after ratings.sql. Never returns codes or ids.
create or replace function koul_leaderboard(p_code uuid)
returns json language sql stable security definer set search_path = public as $$
  select coalesce(json_agg(t order by t.rank, t.name), '[]'::json) from (
    select rank() over (order by rating desc) as rank,
      coalesce(nullif(name, ''), '—') as name, rating, games, wins, code = p_code as me
    from koul_accounts
    where name <> '' or games > 0
  ) t
$$;
grant execute on function koul_leaderboard(uuid) to anon, authenticated;
