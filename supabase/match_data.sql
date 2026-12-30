-- Match records for training the bots. Run once in Supabase: SQL Editor > New query > paste > Run.
create table if not exists koul_match_data (
  id uuid primary key,
  created_at timestamptz not null default now(),
  data jsonb not null
);
-- No policies on purpose: the app can add a record, but never read one.
alter table koul_match_data enable row level security;

create or replace function koul_log_match(p_id uuid, p_data jsonb)
returns boolean language plpgsql security definer set search_path = public as $$
begin
  if jsonb_typeof(p_data -> 'moves') is distinct from 'array'
     or octet_length(p_data::text) > 2000000 then
    return false;
  end if;
  insert into koul_match_data (id, data) values (p_id, p_data) on conflict (id) do nothing;
  return true;
end $$;
grant execute on function koul_log_match(uuid, jsonb) to anon, authenticated;
