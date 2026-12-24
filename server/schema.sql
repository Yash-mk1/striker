-- IRONX player database (Supabase). Run once on an empty project.
-- The phone never writes to a table: it calls sync_player() and open_crate(), and the server decides
-- what a match pays, what a crate costs and what drops. Prices, odds and skins must match scripts/core/crates.gd
-- and scripts/fx/gun_skins.gd (tests/online_tests.gd compares them).
begin;

-- ------------------------------------------------------------ what exists
create table public.guns (id text primary key);
create table public.finishes (id text primary key, tier text not null check (tier in ('common', 'rare', 'epic', 'legendary')));
create table public.crates (id text primary key, price int not null check (price > 0));
create table public.crate_odds (
  crate text not null references public.crates, tier text not null, weight int not null check (weight > 0),
  primary key (crate, tier));
create table public.game_settings (
  only_row boolean primary key default true check (only_row),
  welcome_cb int not null default 1000,
  match_cap int not null default 2500,        -- most CB one match can pay
  day_cap int not null default 15000,         -- most CB one day of matches can pay
  import_cap int not null default 50000,      -- most CB brought over from before the server existed
  import_until timestamptz not null);         -- after this, new players start fresh

-- ------------------------------------------------------------ players
create table public.players (
  id uuid primary key references auth.users on delete cascade,
  name text not null default 'Player',
  created_at timestamptz not null default now(),
  last_seen timestamptz not null default now());
create table public.wallets (
  player_id uuid primary key references public.players on delete cascade,
  cb int not null check (cb >= 0));
create table public.wallet_log (
  id bigint generated always as identity primary key,
  player_id uuid not null references public.players on delete cascade,
  amount int not null, reason text not null, ref uuid,
  created_at timestamptz not null default now());
create index on public.wallet_log (player_id, created_at desc);
create table public.owned_skins (
  player_id uuid not null references public.players on delete cascade,
  gun text not null references public.guns, finish text not null references public.finishes,
  source text not null, created_at timestamptz not null default now(),
  primary key (player_id, gun, finish));
create index on public.owned_skins (gun);
create index on public.owned_skins (finish);
create table public.matches (
  player_id uuid not null references public.players on delete cascade,
  id uuid not null, played_at timestamptz not null, received_at timestamptz not null default now(),
  mode text, map text, agent text, result text, kills int, deaths int, assists int, rounds int,
  cb int not null, details jsonb not null,
  primary key (player_id, id));
create index on public.matches (player_id, played_at);
create table public.crate_opens (
  player_id uuid not null references public.players on delete cascade,
  id uuid not null, crate text not null references public.crates, price int not null,
  tier text not null, gun text not null references public.guns, finish text not null references public.finishes,
  created_at timestamptz not null default now(),
  primary key (player_id, id));
create index on public.crate_opens (crate);
create index on public.crate_opens (gun);
create index on public.crate_opens (finish);

-- Nobody reaches the tables from outside, only through the two functions at the end.
do $$ declare t text; begin
  foreach t in array array['guns', 'finishes', 'crates', 'crate_odds', 'game_settings', 'players', 'wallets', 'wallet_log',
      'owned_skins', 'matches', 'crate_opens'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from public, anon, authenticated', t);
  end loop;
end $$;

-- ------------------------------------------------------------ helpers (private)
create schema ironx;
revoke all on schema ironx from public;

-- A whole number out of a match report, kept inside 0..top whatever was sent.
create function ironx.num(m jsonb, k text, top int) returns int language sql immutable set search_path = '' as $$
  select case when jsonb_typeof(m -> k) = 'number' then least(top, greatest(0, floor((m ->> k)::numeric)))::int else 0 end $$;

-- What a match pays: the same sum as Career.xp_for() in the game, from numbers a real match can reach.
create function ironx.reward(m jsonb, cap int) returns int language plpgsql immutable set search_path = '' as $$
declare
  ffa boolean := coalesce(m ->> 'mode', '') = 'deathmatch';
  r int := ironx.num(m, 'rounds', case m ->> 'mode' when 'standard' then 40 when 'swiftplay' then 9 when 'blitz' then 7 else 0 end);
  res text := coalesce(m ->> 'result', '');
  cb int := 100;
begin
  if ffa then
    cb := cb + 15 * ironx.num(m, 'kills', 30) + case when res = 'W' then 150 else 0 end;
  elsif r > 0 then
    cb := cb + 10 * r + 20 * ironx.num(m, 'kills', r * 5) + 10 * ironx.num(m, 'assists', r * 5)
      + 30 * least(r * 2, ironx.num(m, 'plants', r) + ironx.num(m, 'defuses', r))
      + case res when 'W' then 200 when 'D' then 80 else 0 end;
  else
    return 0;
  end if;
  if m -> 'mvp' = 'true'::jsonb then cb := cb + 50; end if;
  return least(cb, cap);
end $$;

create function ironx.state(p uuid) returns jsonb language sql stable set search_path = '' as $$
  select jsonb_build_object(
    'cb', (select w.cb from public.wallets w where w.player_id = p),
    'opened', (select count(*) from public.crate_opens c where c.player_id = p),
    'owned', coalesce((select jsonb_object_agg(g.gun, g.l) from
      (select o.gun, jsonb_agg(o.finish order by o.created_at, o.finish) l from public.owned_skins o where o.player_id = p group by o.gun) g), '{}'::jsonb)) $$;

-- ------------------------------------------------------------ what the game calls

-- Signs the player in on the server: creates them the first time (bringing over what the phone already had), pays the
-- matches it sends (each one once, however often it is sent) and returns balance and skins.
create function public.sync_player(p_name text, p_matches jsonb default '[]', p_import jsonb default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  s public.game_settings;
  m jsonb;
  nm text := left(coalesce(nullif(btrim(p_name), ''), 'Player'), 16);
  born timestamptz;
  at_ timestamptz;
  start int;
  pay int;
  paid int;
begin
  if uid is null then raise exception 'not signed in' using errcode = '28000'; end if;
  select * into s from public.game_settings;
  insert into public.players (id, name) values (uid, nm) on conflict (id) do nothing;
  if found then
    start := s.welcome_cb;
    if jsonb_typeof(p_import) = 'object' and now() < s.import_until then
      start := case when jsonb_typeof(p_import -> 'cb') = 'number' then ironx.num(p_import, 'cb', s.import_cap) else start end;
      if jsonb_typeof(p_import -> 'owned') = 'object' then
        insert into public.owned_skins (player_id, gun, finish, source)
          select distinct uid, g.id, f.id, 'import'
          from jsonb_each(p_import -> 'owned') e
          join public.guns g on g.id = e.key
          cross join lateral jsonb_array_elements_text(case when jsonb_typeof(e.value) = 'array' then e.value else '[]' end) x
          join public.finishes f on f.id = x;
      end if;
    end if;
    insert into public.wallets (player_id, cb) values (uid, start);
    insert into public.wallet_log (player_id, amount, reason) values (uid, start, 'start');
  else
    update public.players set name = nm, last_seen = now() where id = uid;
  end if;
  perform 1 from public.wallets where player_id = uid for update;      -- one call at a time per player
  select created_at into born from public.players where id = uid;

  if jsonb_typeof(p_matches) = 'array' then
    for m in select x from jsonb_array_elements(p_matches) x limit 50 loop
      continue when coalesce(m ->> 'id', '') !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$';
      -- When it was played, never before the player existed or in the future (so a day's cap can't be dodged)
      at_ := greatest(born, least(now(), to_timestamp(ironx.num(m, 't', 2147483647))));
      pay := ironx.reward(m, s.match_cap);
      select coalesce(sum(x.cb), 0) into paid from public.matches x
        where x.player_id = uid and x.played_at >= date_trunc('day', at_) and x.played_at < date_trunc('day', at_) + interval '1 day';
      pay := least(pay, greatest(0, s.day_cap - paid));
      insert into public.matches (player_id, id, played_at, mode, map, agent, result, kills, deaths, assists, rounds, cb, details)
        values (uid, (m ->> 'id')::uuid, at_, left(m ->> 'mode', 24), left(m ->> 'map', 24), left(m ->> 'agent', 24), left(m ->> 'result', 1),
          ironx.num(m, 'kills', 999), ironx.num(m, 'deaths', 999), ironx.num(m, 'assists', 999), ironx.num(m, 'rounds', 99), pay,
          case when length(m::text) < 2000 then m else '{}' end)
        on conflict do nothing;
      if found and pay > 0 then
        update public.wallets set cb = cb + pay where player_id = uid;
        insert into public.wallet_log (player_id, amount, reason, ref) values (uid, pay, 'match', (m ->> 'id')::uuid);
      end if;
    end loop;
  end if;
  return ironx.state(uid);
end $$;

-- Pays for a crate and rolls it. p_request is made up by the phone for one tap: asking again with the same one
-- (the answer got lost on the way) returns the same skin and takes nothing.
create function public.open_crate(p_crate text, p_request uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  have int;
  cost int;
  o public.crate_opens;
begin
  if uid is null then raise exception 'not signed in' using errcode = '28000'; end if;
  if p_request is null then return jsonb_build_object('error', 'request'); end if;
  select cb into have from public.wallets where player_id = uid for update;
  if not found then return jsonb_build_object('error', 'player'); end if;
  select * into o from public.crate_opens where player_id = uid and id = p_request;
  if not found then
    select price into cost from public.crates where id = p_crate;
    if not found then return jsonb_build_object('error', 'crate'); end if;
    if have < cost then return jsonb_build_object('error', 'cb', 'state', ironx.state(uid)); end if;
    o.player_id := uid; o.id := p_request; o.crate := p_crate; o.price := cost; o.created_at := now();
    -- A rarity by its weight, among those with a skin left to win; then any missing skin of that rarity.
    select c.tier into o.tier from public.crate_odds c
      where c.crate = p_crate and exists (
        select 1 from public.guns g cross join public.finishes f where f.tier = c.tier and not exists (
          select 1 from public.owned_skins s where s.player_id = uid and s.gun = g.id and s.finish = f.id))
      order by -ln(1.0 - random()) / c.weight limit 1;
    if o.tier is null then return jsonb_build_object('error', 'owned', 'state', ironx.state(uid)); end if;
    select g.id, f.id into o.gun, o.finish from public.guns g cross join public.finishes f
      where f.tier = o.tier and not exists (
        select 1 from public.owned_skins s where s.player_id = uid and s.gun = g.id and s.finish = f.id)
      order by random() limit 1;
    insert into public.crate_opens select o.*;
    insert into public.owned_skins (player_id, gun, finish, source) values (uid, o.gun, o.finish, 'crate');
    update public.wallets set cb = cb - cost where player_id = uid;
    insert into public.wallet_log (player_id, amount, reason, ref) values (uid, -cost, 'crate', p_request);
  end if;
  return jsonb_build_object('gun', o.gun, 'finish', o.finish, 'tier', o.tier, 'crate', o.crate, 'state', ironx.state(uid));
end $$;

revoke all on all functions in schema ironx from public;
revoke all on function public.sync_player(text, jsonb, jsonb), public.open_crate(text, uuid) from public, anon;
grant execute on function public.sync_player(text, jsonb, jsonb), public.open_crate(text, uuid) to authenticated;

-- ------------------------------------------------------------ data
insert into public.game_settings (import_until) values ('2027-02-01');
insert into public.guns values
  ('sidekick'),
  ('hush'),
  ('hammer'),
  ('wasp'),
  ('kestrel'),
  ('raptor'),
  ('longbow'),
  ('hornet'),
  ('boar'),
  ('heron'),
  ('falcon'),
  ('rhino');
insert into public.finishes values
  ('jet_black', 'common'),
  ('tsunami_blue', 'common'),
  ('artist_craft', 'rare'),
  ('marine', 'rare'),
  ('devils_fang', 'epic'),
  ('neon_circuit', 'epic'),
  ('dragon_scale', 'epic'),
  ('magma_blast', 'legendary'),
  ('nightmare_tangle', 'legendary'),
  ('galaxy', 'legendary'),
  ('royal_tiger', 'legendary');
insert into public.crates values ('common', 400), ('rare', 900), ('epic', 1800), ('legendary', 3500);
insert into public.crate_odds values
  ('common', 'common', 100),
  ('rare', 'rare', 40), ('rare', 'common', 60),
  ('epic', 'epic', 25), ('epic', 'rare', 40), ('epic', 'common', 35),
  ('legendary', 'legendary', 20), ('legendary', 'epic', 30), ('legendary', 'rare', 30), ('legendary', 'common', 20);
commit;
