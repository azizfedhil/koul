-- Extended points matches: ELO gains and losses count 1.33 times, in every mode.
-- Run once in Supabase, after ratings.sql, 1v1.sql and 1vall.sql.
alter table koul_matches add column if not exists extended boolean not null default false;

-- Host only, before the result is reported.
create or replace function koul_extend(p_code uuid, p_match uuid)
returns boolean language plpgsql security definer set search_path = public as $$
begin
  update koul_matches set extended = true
  where id = p_match and finished_at is null
    and host = (select id from koul_accounts where code = p_code);
  return found;
end $$;

-- Scales each ELO change as the finish functions write it (rounded to a whole number).
create or replace function koul_scale_delta()
returns trigger language plpgsql set search_path = public as $$
begin
  if exists (select 1 from koul_matches where id = new.match_id and extended) then
    new.delta := round(new.delta * 1.33);
  end if;
  return new;
end $$;

drop trigger if exists koul_extended_delta on koul_match_players;
create trigger koul_extended_delta before update of delta on koul_match_players
for each row when (new.delta is not null) execute function koul_scale_delta();
