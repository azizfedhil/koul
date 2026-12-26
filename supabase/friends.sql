-- Friends. Run once in Supabase, after ratings.sql.
alter table koul_accounts add column if not exists friend_code text unique;

create table if not exists koul_friends (
  from_id uuid not null references koul_accounts on delete cascade,
  to_id uuid not null references koul_accounts on delete cascade,
  accepted boolean not null default false,
  primary key (from_id, to_id)
);
alter table koul_friends enable row level security;

create or replace function koul_friend_list(p_code uuid)
returns json language plpgsql security definer set search_path = public as $$
declare a koul_accounts; tries int := 0;
begin
  insert into koul_accounts (code) values (p_code) on conflict (code) do nothing;
  select * into a from koul_accounts where code = p_code;
  -- The friend code is safe to share: it cannot open the account.
  while a.friend_code is null and tries < 10 loop
    tries := tries + 1;
    begin
      update koul_accounts set friend_code = (
        select string_agg(substr('ABCDEFGHJKLMNPQRSTUVWXYZ23456789', 1 + floor(random() * 32)::int, 1), '')
        from generate_series(1, 6))
      where id = a.id and friend_code is null;
    exception when unique_violation then null;
    end;
    select * into a from koul_accounts where id = a.id;
  end loop;
  return json_build_object('friend_code', a.friend_code,
    'requests', coalesce((
      select json_agg(json_build_object('code', o.friend_code, 'name', o.name, 'rating', o.rating) order by o.name)
      from koul_friends f join koul_accounts o on o.id = f.from_id
      where f.to_id = a.id and not f.accepted), '[]'::json),
    'friends', coalesce((
      select json_agg(json_build_object('code', o.friend_code, 'name', o.name, 'rating', o.rating) order by o.rating desc)
      from koul_friends f join koul_accounts o on o.id = case when f.from_id = a.id then f.to_id else f.from_id end
      where f.accepted and a.id in (f.from_id, f.to_id)), '[]'::json));
end $$;

create or replace function koul_friend_add(p_code uuid, p_friend text)
returns text language plpgsql security definer set search_path = public as $$
declare me uuid; other uuid;
begin
  perform koul_friend_list(p_code);  -- makes sure the sender has a friend code
  select id into me from koul_accounts where code = p_code;
  select id into other from koul_accounts where friend_code = upper(p_friend);
  if other is null then return 'not_found'; end if;
  if me = other then return 'self'; end if;
  if exists (select 1 from koul_friends where accepted
             and ((from_id = me and to_id = other) or (from_id = other and to_id = me))) then
    return 'already';
  end if;
  update koul_friends set accepted = true where from_id = other and to_id = me;
  if found then return 'accepted'; end if;
  insert into koul_friends (from_id, to_id) values (me, other) on conflict do nothing;
  return 'sent';
end $$;

-- Accept a request, or with p_accept false: decline it or remove a friend.
create or replace function koul_friend_answer(p_code uuid, p_friend text, p_accept boolean)
returns text language plpgsql security definer set search_path = public as $$
declare me uuid; other uuid;
begin
  select id into me from koul_accounts where code = p_code;
  select id into other from koul_accounts where friend_code = upper(p_friend);
  if p_accept then
    update koul_friends set accepted = true where from_id = other and to_id = me;
    if found then delete from koul_friends where from_id = me and to_id = other; end if;
  else
    delete from koul_friends
    where (from_id = me and to_id = other) or (from_id = other and to_id = me);
  end if;
  return 'ok';
end $$;
