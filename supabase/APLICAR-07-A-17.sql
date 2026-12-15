-- COPA PRÓ — aplicar camadas 07 a 17
-- Gerado mecanicamente a partir dos arquivos numerados em supabase/.
-- O diagnóstico de 31/08/2026 encontrou o backend remoto aplicado até a camada 06.
-- Faça backup, cole este arquivo INTEIRO no SQL Editor do projeto correto e execute uma vez.
-- Não execute trechos isolados e não use este pacote se alguma camada 07+ já tiver sido aplicada sem revisar o histórico.

-- ============================================================================
-- 07 / 17 — 07-ranking-temporada.sql
-- ============================================================================

-- ============================================================
-- COPA PRÓ v2.3 — ranking sazonal, rating e histórico auditável
-- Execute depois de 06-campeonato-online.sql.
-- ============================================================

alter table public.season_entries
  add column if not exists rating int not null default 1000 check (rating >= 0),
  add column if not exists rating_delta int not null default 0,
  add column if not exists peak_rating int not null default 1000 check (peak_rating >= 0),
  add column if not exists rating_reached_at timestamptz not null default now(),
  add column if not exists last_match_at timestamptz;

update public.season_entries e
   set rating=greatest(0,coalesce(c.rating,1000)),
       peak_rating=greatest(e.peak_rating,coalesce(c.rating,1000))
  from public.clubs c
 where c.id=e.club_id
   and e.played=0;

create table if not exists public.rating_history (
  id bigint generated always as identity primary key,
  season_id uuid not null references public.seasons(id) on delete cascade,
  match_id uuid not null references public.season_matches(id) on delete cascade,
  club_id uuid not null references public.clubs(id) on delete cascade,
  opponent_club_id uuid not null references public.clubs(id) on delete cascade,
  before_rating int not null check (before_rating >= 0),
  delta int not null check (delta between -50 and 50),
  after_rating int not null check (after_rating >= 0),
  result char(1) not null check (result in ('W','D','L')),
  created_at timestamptz not null default now(),
  unique(match_id,club_id)
);

create index if not exists season_entries_rating_idx
  on public.season_entries(season_id,rating desc,wins desc);
create index if not exists rating_history_club_idx
  on public.rating_history(club_id,created_at desc);

alter table public.rating_history enable row level security;
revoke all on public.rating_history from anon,authenticated;
grant select on public.rating_history to authenticated;

drop policy if exists "read rating history" on public.rating_history;
create policy "read rating history" on public.rating_history
  for select to authenticated using (true);

create or replace function public.division_for_rating(p_rating int)
returns text
language sql
immutable
strict
set search_path=public
as $$
  select case
    when p_rating >= 1800 then 'Mundial'
    when p_rating >= 1600 then 'Continental'
    when p_rating >= 1400 then 'Nacional'
    when p_rating >= 1250 then 'Estadual'
    when p_rating >= 1100 then 'Municipal'
    else 'Várzea'
  end
$$;

-- Novas inscrições começam com o rating atual do clube.
create or replace function public.seed_season_entry_rating()
returns trigger
language plpgsql
security definer
set search_path=public
as $$
declare current_rating int;
begin
  select greatest(0,coalesce(rating,1000)) into current_rating
    from public.clubs where id=new.club_id;
  new.rating:=coalesce(current_rating,1000);
  new.peak_rating:=new.rating;
  new.rating_reached_at:=now();
  return new;
end;
$$;

drop trigger if exists before_season_entry_seed_rating on public.season_entries;
create trigger before_season_entry_seed_rating
before insert on public.season_entries
for each row execute function public.seed_season_entry_rating();

-- O rating é processado somente quando uma partida muda para completed.
-- A trava das duas inscrições segue a ordem do UUID para evitar deadlock.
create or replace function public.apply_completed_match_rating()
returns trigger
language plpgsql
security definer
set search_path=public
as $$
declare
  home_before int;
  away_before int;
  home_played int;
  away_played int;
  home_expected numeric;
  home_score numeric;
  k_factor int;
  margin_multiplier numeric;
  exchange int;
  home_result char(1);
  away_result char(1);
begin
  if new.status<>'completed' or old.status='completed' then return new; end if;
  if new.home_goals is null or new.away_goals is null then raise exception 'completed_match_without_score'; end if;
  if new.home_goals<0 or new.away_goals<0 or new.home_goals>30 or new.away_goals>30 then raise exception 'invalid_score'; end if;

  perform 1
    from public.season_entries
   where season_id=new.season_id and club_id in (new.home_club_id,new.away_club_id)
   order by club_id
   for update;

  if exists(select 1 from public.rating_history where match_id=new.id) then return new; end if;

  select rating,played into home_before,home_played
    from public.season_entries where season_id=new.season_id and club_id=new.home_club_id;
  select rating,played into away_before,away_played
    from public.season_entries where season_id=new.season_id and club_id=new.away_club_id;
  if home_before is null or away_before is null then raise exception 'season_entry_missing'; end if;

  home_expected:=1.0/(1.0+power(10.0,(away_before-home_before)/400.0));
  home_score:=case when new.home_goals>new.away_goals then 1.0 when new.home_goals=new.away_goals then 0.5 else 0.0 end;
  k_factor:=case when least(home_played,away_played)<3 then 40 when home_before>=1800 then 16 else 24 end;
  margin_multiplier:=1.0+least(0.5,greatest(0,abs(new.home_goals-new.away_goals)-1)*0.12);
  exchange:=greatest(-50,least(50,round(k_factor*margin_multiplier*(home_score-home_expected))::int));
  home_result:=case when new.home_goals>new.away_goals then 'W' when new.home_goals=new.away_goals then 'D' else 'L' end;
  away_result:=case when home_result='W' then 'L' when home_result='L' then 'W' else 'D' end;

  update public.season_entries
     set rating=greatest(0,home_before+exchange),
         rating_delta=exchange,
         peak_rating=greatest(peak_rating,home_before+exchange),
         rating_reached_at=now(),
         last_match_at=now()
   where season_id=new.season_id and club_id=new.home_club_id;
  update public.season_entries
     set rating=greatest(0,away_before-exchange),
         rating_delta=-exchange,
         peak_rating=greatest(peak_rating,away_before-exchange),
         rating_reached_at=now(),
         last_match_at=now()
   where season_id=new.season_id and club_id=new.away_club_id;

  insert into public.rating_history(season_id,match_id,club_id,opponent_club_id,before_rating,delta,after_rating,result)
  values
    (new.season_id,new.id,new.home_club_id,new.away_club_id,home_before,exchange,greatest(0,home_before+exchange),home_result),
    (new.season_id,new.id,new.away_club_id,new.home_club_id,away_before,-exchange,greatest(0,away_before-exchange),away_result)
  on conflict(match_id,club_id) do nothing;

  update public.clubs
     set rating=greatest(0,home_before+exchange),
         division=public.division_for_rating(greatest(0,home_before+exchange)),
         season_games=season_games+1,
         season_wins=season_wins+case when home_result='W' then 1 else 0 end
   where id=new.home_club_id;
  update public.clubs
     set rating=greatest(0,away_before-exchange),
         division=public.division_for_rating(greatest(0,away_before-exchange)),
         season_games=season_games+1,
         season_wins=season_wins+case when away_result='W' then 1 else 0 end
   where id=new.away_club_id;
  return new;
end;
$$;

drop trigger if exists on_season_match_completed_rating on public.season_matches;
create trigger on_season_match_completed_rating
after update of status on public.season_matches
for each row execute function public.apply_completed_match_rating();

create or replace view public.season_leaderboard
with (security_invoker=true)
as
with base as (
  select e.season_id,e.club_id,c.name as club_name,c.short_name,p.nick,
         c.primary_color,c.secondary_color,c.accent_color,c.crest_shape,c.crest_pattern,c.crest_emblem,
         e.played,e.wins,e.draws,e.losses,e.goals_for,e.goals_against,
         e.goals_for-e.goals_against as goal_difference,e.points,e.rating,e.rating_delta,e.peak_rating,
         public.division_for_rating(e.rating) as division,e.rating_reached_at,e.last_match_at,
         (e.played>=3) as eligible,greatest(0,3-e.played) as placement_remaining
    from public.season_entries e
    join public.clubs c on c.id=e.club_id
    join public.profiles p on p.id=c.owner_id
), ranked as (
  select base.*,
         row_number() over(partition by season_id order by eligible desc,rating desc,wins desc,goal_difference desc,rating_reached_at,club_id) as position,
         row_number() over(partition by season_id,division order by eligible desc,rating desc,wins desc,goal_difference desc,rating_reached_at,club_id) as division_position,
         count(*) filter(where eligible) over(partition by season_id,division) as eligible_in_division
    from base
)
select ranked.*,
       case
         when not eligible then 'placement'
         when division_position<=2 then 'promotion'
         when eligible_in_division>=5 and division_position>eligible_in_division-2 then 'relegation'
         else 'neutral'
       end as zone
  from ranked;

grant select on public.season_leaderboard to authenticated;

-- Consulta paginada: nunca baixa o ranking inteiro para o celular.
create or replace function public.get_season_leaderboard(
  p_season_id uuid default null,
  p_page int default 1,
  p_page_size int default 20,
  p_search text default null,
  p_division text default null
)
returns table(
  "position" bigint,club_id uuid,club_name text,short_name text,nick text,division text,
  played int,wins int,draws int,losses int,goal_difference int,points int,
  rating int,rating_delta int,eligible boolean,placement_remaining int,zone text,total_count bigint
)
language plpgsql
security definer
set search_path=public
as $$
declare
  sid uuid;
  safe_page int:=greatest(1,coalesce(p_page,1));
  safe_size int:=least(50,greatest(1,coalesce(p_page_size,20)));
  needle text:=nullif(trim(coalesce(p_search,'')),'');
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  sid:=p_season_id;
  if sid is null then select id into sid from public.seasons where status='active' order by created_at desc limit 1; end if;
  if sid is null then return; end if;

  return query
  select l.position,l.club_id,l.club_name,l.short_name,l.nick,l.division,
         l.played,l.wins,l.draws,l.losses,l.goal_difference,l.points,
         l.rating,l.rating_delta,l.eligible,l.placement_remaining,l.zone,count(*) over()
    from public.season_leaderboard l
   where l.season_id=sid
     and (p_division is null or p_division='' or p_division='Todas' or l.division=p_division)
     and (needle is null or l.club_name ilike '%'||needle||'%' or l.nick ilike '%'||needle||'%')
   order by l.position
   limit safe_size offset (safe_page-1)*safe_size;
end;
$$;

create or replace function public.get_my_season_ranking(p_season_id uuid default null)
returns setof public.season_leaderboard
language plpgsql
security definer
set search_path=public
as $$
declare sid uuid; cid uuid;
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  select id into cid from public.clubs where owner_id=auth.uid();
  if cid is null then raise exception 'club_missing'; end if;
  sid:=p_season_id;
  if sid is null then select id into sid from public.seasons where status='active' order by created_at desc limit 1; end if;
  return query select * from public.season_leaderboard where season_id=sid and club_id=cid;
end;
$$;

revoke execute on function public.division_for_rating(int) from public;
revoke execute on function public.seed_season_entry_rating() from public;
revoke execute on function public.apply_completed_match_rating() from public;
revoke execute on function public.get_season_leaderboard(uuid,int,int,text,text) from public;
revoke execute on function public.get_my_season_ranking(uuid) from public;
grant execute on function public.division_for_rating(int) to authenticated;
grant execute on function public.get_season_leaderboard(uuid,int,int,text,text) to authenticated;
grant execute on function public.get_my_season_ranking(uuid) to authenticated;

-- A publicação de season_entries já foi configurada na migração 06.
-- Mudanças de rating chegam pelo mesmo canal Realtime da classificação.

-- ============================================================================
-- 08 / 17 — 08-elenco-escalacao.sql
-- ============================================================================

-- ============================================================
-- COPA PRÓ v2.4 — formações, escalação completa e concorrência
-- Execute depois de 07-ranking-temporada.sql.
-- ============================================================

alter table public.owned_players
  add column if not exists alternative_positions text[] not null default '{}',
  add column if not exists contract_matches int not null default 10 check (contract_matches >= 0),
  add column if not exists leadership int not null default 50 check (leadership between 1 and 99),
  add column if not exists shared_matches int not null default 0 check (shared_matches >= 0),
  add column if not exists tactic_familiarity jsonb not null default '{}'::jsonb;

create table if not exists public.formations (
  id text primary key,
  unlock_level int not null check (unlock_level >= 1),
  slots jsonb not null check (jsonb_typeof(slots)='array' and jsonb_array_length(slots)=11),
  active boolean not null default true
);

create table if not exists public.tactics (
  id text primary key,
  unlock_level int not null check (unlock_level >= 1),
  condition_multiplier numeric(4,2) not null default 1 check (condition_multiplier between 0.5 and 2),
  active boolean not null default true
);

insert into public.formations(id,unlock_level,slots) values
('4-3-3',1,'[{"id":"gol","position":"GOL"},{"id":"le","position":"LE"},{"id":"zag1","position":"ZAG"},{"id":"zag2","position":"ZAG"},{"id":"ld","position":"LD"},{"id":"vol","position":"VOL"},{"id":"mc1","position":"MC"},{"id":"mc2","position":"MC"},{"id":"pe","position":"PE"},{"id":"ata","position":"ATA"},{"id":"pd","position":"PD"}]'),
('4-4-2',3,'[{"id":"gol","position":"GOL"},{"id":"le","position":"LE"},{"id":"zag1","position":"ZAG"},{"id":"zag2","position":"ZAG"},{"id":"ld","position":"LD"},{"id":"me","position":"MC"},{"id":"mc1","position":"MC"},{"id":"mc2","position":"MC"},{"id":"md","position":"MC"},{"id":"ata1","position":"ATA"},{"id":"ata2","position":"ATA"}]'),
('4-2-3-1',6,'[{"id":"gol","position":"GOL"},{"id":"le","position":"LE"},{"id":"zag1","position":"ZAG"},{"id":"zag2","position":"ZAG"},{"id":"ld","position":"LD"},{"id":"vol1","position":"VOL"},{"id":"vol2","position":"VOL"},{"id":"mei","position":"MEI"},{"id":"pe","position":"PE"},{"id":"pd","position":"PD"},{"id":"ata","position":"ATA"}]'),
('3-5-2',10,'[{"id":"gol","position":"GOL"},{"id":"zag1","position":"ZAG"},{"id":"zag2","position":"ZAG"},{"id":"zag3","position":"ZAG"},{"id":"alae","position":"LE"},{"id":"vol","position":"VOL"},{"id":"alad","position":"LD"},{"id":"mc","position":"MC"},{"id":"mei","position":"MEI"},{"id":"ata1","position":"ATA"},{"id":"ata2","position":"ATA"}]'),
('5-3-2',14,'[{"id":"gol","position":"GOL"},{"id":"le","position":"LE"},{"id":"zag1","position":"ZAG"},{"id":"zag2","position":"ZAG"},{"id":"zag3","position":"ZAG"},{"id":"ld","position":"LD"},{"id":"vol","position":"VOL"},{"id":"mc1","position":"MC"},{"id":"mc2","position":"MC"},{"id":"ata1","position":"ATA"},{"id":"ata2","position":"ATA"}]')
on conflict(id) do update set unlock_level=excluded.unlock_level,slots=excluded.slots,active=true;

insert into public.tactics(id,unlock_level,condition_multiplier) values
('Equilibrada',1,1.00),('Ofensiva',2,1.08),('Defensiva',2,0.95),('Contra-ataque',5,1.02),('Pressão',9,1.15)
on conflict(id) do update set unlock_level=excluded.unlock_level,condition_multiplier=excluded.condition_multiplier,active=true;

create table if not exists public.club_lineups (
  id uuid primary key default gen_random_uuid(),
  club_id uuid not null references public.clubs(id) on delete cascade,
  name text not null default 'Principal' check (char_length(name) between 2 and 24),
  formation_id text not null references public.formations(id),
  tactic_id text not null references public.tactics(id),
  captain_id uuid references public.owned_players(id),
  free_kick_id uuid references public.owned_players(id),
  penalty_id uuid references public.owned_players(id),
  revision int not null default 1 check (revision >= 1),
  last_request_id uuid,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create unique index if not exists one_active_lineup_per_club_idx
  on public.club_lineups(club_id) where is_active;

create table if not exists public.lineup_slots (
  lineup_id uuid not null references public.club_lineups(id) on delete cascade,
  slot_id text not null,
  player_id uuid not null references public.owned_players(id),
  primary key(lineup_id,slot_id),
  unique(lineup_id,player_id)
);

create index if not exists lineup_slots_player_idx on public.lineup_slots(player_id);

alter table public.formations enable row level security;
alter table public.tactics enable row level security;
alter table public.club_lineups enable row level security;
alter table public.lineup_slots enable row level security;

revoke all on public.formations,public.tactics,public.club_lineups,public.lineup_slots from anon,authenticated;
grant select on public.formations,public.tactics,public.club_lineups,public.lineup_slots to authenticated;

drop policy if exists "read formation catalog" on public.formations;
create policy "read formation catalog" on public.formations for select to authenticated using (active);
drop policy if exists "read tactic catalog" on public.tactics;
create policy "read tactic catalog" on public.tactics for select to authenticated using (active);
drop policy if exists "read own lineups" on public.club_lineups;
create policy "read own lineups" on public.club_lineups for select to authenticated
using (exists(select 1 from public.clubs c where c.id=club_id and c.owner_id=auth.uid()));
drop policy if exists "read own lineup slots" on public.lineup_slots;
create policy "read own lineup slots" on public.lineup_slots for select to authenticated
using (exists(
  select 1 from public.club_lineups l join public.clubs c on c.id=l.club_id
   where l.id=lineup_id and c.owner_id=auth.uid()
));

create or replace function public.save_lineup_v2(
  p_request_id uuid,
  p_formation_id text,
  p_tactic_id text,
  p_slots jsonb,
  p_captain_id uuid default null,
  p_free_kick_id uuid default null,
  p_penalty_id uuid default null,
  p_expected_revision int default null
)
returns public.club_lineups
language plpgsql
security definer
set search_path=public
as $$
declare
  cid uuid;
  club_level int;
  lineup public.club_lineups;
  formation_slots jsonb;
  required_level int;
  valid_count int;
  distinct_players int;
  distinct_slots int;
  keeper_count int;
  player_ids uuid[];
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  if p_request_id is null then raise exception 'request_id_required'; end if;
  if jsonb_typeof(p_slots)<>'array' or jsonb_array_length(p_slots)<>11 then raise exception 'lineup_needs_11'; end if;

  select id,level into cid,club_level from public.clubs where owner_id=auth.uid() for update;
  if cid is null then raise exception 'club_missing'; end if;
  select * into lineup from public.club_lineups where club_id=cid and is_active for update;
  if lineup.id is not null and lineup.last_request_id=p_request_id then return lineup; end if;
  if lineup.id is not null and p_expected_revision is not null and lineup.revision<>p_expected_revision then raise exception 'lineup_revision_conflict'; end if;

  select slots,unlock_level into formation_slots,required_level from public.formations where id=p_formation_id and active;
  if formation_slots is null then raise exception 'invalid_formation'; end if;
  if club_level<required_level then raise exception 'formation_locked'; end if;
  select unlock_level into required_level from public.tactics where id=p_tactic_id and active;
  if required_level is null then raise exception 'invalid_tactic'; end if;
  if club_level<required_level then raise exception 'tactic_locked'; end if;

  select count(*),count(distinct x.player_id),count(distinct x.slot_id),array_agg(x.player_id)
    into valid_count,distinct_players,distinct_slots,player_ids
    from jsonb_to_recordset(p_slots) as x(slot_id text,player_id uuid)
    join public.owned_players op on op.id=x.player_id and op.club_id=cid
   where op.contract_matches>0 and op.energy>0;
  if valid_count<>11 or distinct_players<>11 or distinct_slots<>11 then raise exception 'invalid_or_duplicate_players'; end if;

  if exists(
    select 1 from jsonb_to_recordset(p_slots) as x(slot_id text,player_id uuid)
    left join jsonb_array_elements(formation_slots) definition on definition->>'id'=x.slot_id
    where definition is null
  ) then raise exception 'invalid_formation_slot'; end if;

  select count(*) into keeper_count
    from jsonb_to_recordset(p_slots) as x(slot_id text,player_id uuid)
    join jsonb_array_elements(formation_slots) definition on definition->>'id'=x.slot_id
    join public.owned_players op on op.id=x.player_id and op.club_id=cid
   where definition->>'position'='GOL'
     and (op.position='GOL' or 'GOL'=any(op.alternative_positions));
  if keeper_count<>1 then raise exception 'lineup_needs_keeper'; end if;

  if p_captain_id is not null and not (p_captain_id=any(player_ids)) then raise exception 'invalid_captain'; end if;
  if p_free_kick_id is not null and not (p_free_kick_id=any(player_ids)) then raise exception 'invalid_free_kick_taker'; end if;
  if p_penalty_id is not null and not (p_penalty_id=any(player_ids)) then raise exception 'invalid_penalty_taker'; end if;

  if lineup.id is null then
    insert into public.club_lineups(club_id,formation_id,tactic_id,captain_id,free_kick_id,penalty_id,last_request_id)
    values(cid,p_formation_id,p_tactic_id,p_captain_id,p_free_kick_id,p_penalty_id,p_request_id)
    returning * into lineup;
  else
    update public.club_lineups
       set formation_id=p_formation_id,tactic_id=p_tactic_id,captain_id=p_captain_id,
           free_kick_id=p_free_kick_id,penalty_id=p_penalty_id,revision=revision+1,
           last_request_id=p_request_id,updated_at=now()
     where id=lineup.id returning * into lineup;
    delete from public.lineup_slots where lineup_id=lineup.id;
  end if;

  insert into public.lineup_slots(lineup_id,slot_id,player_id)
  select lineup.id,x.slot_id,x.player_id from jsonb_to_recordset(p_slots) as x(slot_id text,player_id uuid);
  update public.owned_players set is_starter=(id=any(player_ids)) where club_id=cid;
  return lineup;
end;
$$;

create or replace view public.my_active_lineup
with (security_invoker=true)
as
select l.id,l.club_id,l.name,l.formation_id,l.tactic_id,l.captain_id,l.free_kick_id,l.penalty_id,
       l.revision,l.updated_at,s.slot_id,s.player_id,p.display_name,p.position,p.overall,p.energy,p.morale,p.contract_matches
  from public.club_lineups l
  join public.lineup_slots s on s.lineup_id=l.id
  join public.owned_players p on p.id=s.player_id
 where l.is_active;

grant select on public.my_active_lineup to authenticated;
revoke execute on function public.save_lineup_v2(uuid,text,text,jsonb,uuid,uuid,uuid,int) from public;
grant execute on function public.save_lineup_v2(uuid,text,text,jsonb,uuid,uuid,uuid,int) to authenticated;

-- O cliente envia somente ids e escolhas. Força, entrosamento e bônus
-- continuam sendo recalculados pelo servidor ao criar uma partida.

-- ============================================================================
-- 09 / 17 — 09-motor-partida.sql
-- ============================================================================

-- ============================================================
-- COPA PRÓ v2.5 — partida determinística em duas fases
-- Execute depois de 08-elenco-escalacao.sql.
-- ============================================================

alter table public.season_matches drop constraint if exists season_matches_status_check;
alter table public.season_matches add constraint season_matches_status_check
  check (status in ('scheduled','waiting','halftime','completed'));
alter table public.season_matches drop constraint if exists season_matches_home_tactic_check;
alter table public.season_matches drop constraint if exists season_matches_away_tactic_check;
alter table public.season_matches add constraint season_matches_home_tactic_check
  check (home_tactic is null or home_tactic in ('Defensiva','Equilibrada','Ofensiva','Contra-ataque','Pressão'));
alter table public.season_matches add constraint season_matches_away_tactic_check
  check (away_tactic is null or away_tactic in ('Defensiva','Equilibrada','Ofensiva','Contra-ataque','Pressão'));
alter table public.season_match_preparations drop constraint if exists season_match_preparations_tactic_check;
alter table public.season_match_preparations add constraint season_match_preparations_tactic_check
  check (tactic in ('Defensiva','Equilibrada','Ofensiva','Contra-ataque','Pressão'));

create table if not exists public.match_simulations (
  match_id uuid primary key references public.season_matches(id) on delete cascade,
  rules_version text not null,
  seed uuid not null default gen_random_uuid(),
  phase int not null default 0 check (phase between 0 and 2),
  home_lineup_id uuid not null references public.club_lineups(id),
  away_lineup_id uuid not null references public.club_lineups(id),
  home_snapshot jsonb not null,
  away_snapshot jsonb not null,
  home_goals int not null default 0 check (home_goals between 0 and 30),
  away_goals int not null default 0 check (away_goals between 0 and 30),
  audit_hash text,
  started_at timestamptz not null default now(),
  completed_at timestamptz
);

create table if not exists public.match_events (
  match_id uuid not null references public.season_matches(id) on delete cascade,
  sequence int not null check (sequence > 0),
  minute int not null check (minute between 0 and 130),
  event_type text not null check (event_type in ('kickoff','shot','save','miss','goal','foul','halftime','decision','substitution','fulltime')),
  side text check (side in ('home','away')),
  player_id uuid references public.owned_players(id),
  payload jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  primary key(match_id,sequence)
);

create table if not exists public.match_halftime_decisions (
  match_id uuid not null references public.season_matches(id) on delete cascade,
  club_id uuid not null references public.clubs(id) on delete cascade,
  request_id uuid not null,
  mentality text not null check (mentality in ('attack','balance','defend')),
  tactic text not null references public.tactics(id),
  outgoing_player_id uuid references public.owned_players(id),
  incoming_player_id uuid references public.owned_players(id),
  submitted_at timestamptz not null default now(),
  primary key(match_id,club_id),
  unique(match_id,request_id),
  check ((outgoing_player_id is null)=(incoming_player_id is null))
);

create index if not exists match_events_match_minute_idx on public.match_events(match_id,minute,sequence);

alter table public.match_simulations enable row level security;
alter table public.match_events enable row level security;
alter table public.match_halftime_decisions enable row level security;
revoke all on public.match_simulations,public.match_events,public.match_halftime_decisions from anon,authenticated;
grant select on public.match_events,public.match_halftime_decisions to authenticated;

drop policy if exists "read match events" on public.match_events;
create policy "read match events" on public.match_events for select to authenticated using (true);
drop policy if exists "read own halftime decision" on public.match_halftime_decisions;
create policy "read own halftime decision" on public.match_halftime_decisions for select to authenticated
using (exists(select 1 from public.clubs c where c.id=club_id and c.owner_id=auth.uid()));

-- PRNG determinístico: mesma semente + passo = mesmo número.
create or replace function public.match_random(p_seed uuid,p_step int)
returns numeric
language sql
immutable
strict
set search_path=public
as $$
  select (('x'||substr(md5(p_seed::text||':'||p_step::text),1,8))::bit(32)::bigint)::numeric / 4294967295::numeric
$$;

create or replace function public.simulate_match_phase(p_match_id uuid,p_phase int)
returns public.season_matches
language plpgsql
security definer
set search_path=public
as $$
declare
  m public.season_matches;
  sim public.match_simulations;
  home_lineup uuid;
  away_lineup uuid;
  home_players jsonb;
  away_players jsonb;
  home_strength numeric;
  away_strength numeric;
  v_home_tactic text;
  v_away_tactic text;
  home_mentality text:='balance';
  away_mentality text:='balance';
  v_home_goals int;
  v_away_goals int;
  step int;
  event_minute int;
  r1 numeric;
  r2 numeric;
  r3 numeric;
  attack_side text;
  actor uuid;
  chance numeric;
  event_kind text;
  event_sequence int;
  rules text:='1.0.0';
  digest text;
begin
  if p_phase not in (1,2) then raise exception 'invalid_match_phase'; end if;
  select * into m from public.season_matches where id=p_match_id for update;
  if m.id is null then raise exception 'match_not_found'; end if;
  if m.status='completed' then return m; end if;

  select * into sim from public.match_simulations where match_id=m.id for update;
  if p_phase=1 then
    if m.status<>'waiting' or not (m.home_ready and m.away_ready) then raise exception 'match_not_ready'; end if;
    if sim.match_id is not null and sim.phase>=1 then return m; end if;
    select id into home_lineup from public.club_lineups where club_id=m.home_club_id and is_active for update;
    select id into away_lineup from public.club_lineups where club_id=m.away_club_id and is_active for update;
    if home_lineup is null or away_lineup is null then raise exception 'active_lineup_missing'; end if;
    if (select count(*) from public.lineup_slots where lineup_id=home_lineup)<>11 or (select count(*) from public.lineup_slots where lineup_id=away_lineup)<>11 then raise exception 'lineup_needs_11'; end if;

    select jsonb_agg(jsonb_build_object('id',p.id,'name',p.display_name,'position',p.position,'overall',p.overall,'pace',p.pace,'shot',p.shot,'pass',p.pass,'dribble',p.dribble,'defense',p.defense,'physical',p.physical,'energy',p.energy,'morale',p.morale) order by s.slot_id),
           avg(p.overall*(0.78+p.energy*0.0022)*(0.94+p.morale*0.0008))
      into home_players,home_strength from public.lineup_slots s join public.owned_players p on p.id=s.player_id where s.lineup_id=home_lineup;
    select jsonb_agg(jsonb_build_object('id',p.id,'name',p.display_name,'position',p.position,'overall',p.overall,'pace',p.pace,'shot',p.shot,'pass',p.pass,'dribble',p.dribble,'defense',p.defense,'physical',p.physical,'energy',p.energy,'morale',p.morale) order by s.slot_id),
           avg(p.overall*(0.78+p.energy*0.0022)*(0.94+p.morale*0.0008))
      into away_players,away_strength from public.lineup_slots s join public.owned_players p on p.id=s.player_id where s.lineup_id=away_lineup;
    select tactic into v_home_tactic from public.season_match_preparations where match_id=m.id and club_id=m.home_club_id;
    select tactic into v_away_tactic from public.season_match_preparations where match_id=m.id and club_id=m.away_club_id;
    insert into public.match_simulations(match_id,rules_version,home_lineup_id,away_lineup_id,home_snapshot,away_snapshot)
    values(m.id,rules,home_lineup,away_lineup,home_players,away_players) returning * into sim;
    insert into public.match_events(match_id,sequence,minute,event_type,payload) values(m.id,1,0,'kickoff',jsonb_build_object('rulesVersion',rules));
    v_home_goals:=0;v_away_goals:=0;
  else
    if m.status<>'halftime' or sim.match_id is null or sim.phase<>1 then raise exception 'match_not_at_halftime'; end if;
    if (select count(*) from public.match_halftime_decisions where match_id=m.id)<>2 then raise exception 'halftime_decisions_missing'; end if;
    home_lineup:=sim.home_lineup_id;away_lineup:=sim.away_lineup_id;home_players:=sim.home_snapshot;away_players:=sim.away_snapshot;
    v_home_goals:=sim.home_goals;v_away_goals:=sim.away_goals;
    select tactic,mentality into v_home_tactic,home_mentality from public.match_halftime_decisions where match_id=m.id and club_id=m.home_club_id;
    select tactic,mentality into v_away_tactic,away_mentality from public.match_halftime_decisions where match_id=m.id and club_id=m.away_club_id;
    select avg((player->>'overall')::numeric*(0.78+(player->>'energy')::numeric*0.0022)*(0.94+(player->>'morale')::numeric*0.0008)) into home_strength from jsonb_array_elements(home_players) player;
    select avg((player->>'overall')::numeric*(0.78+(player->>'energy')::numeric*0.0022)*(0.94+(player->>'morale')::numeric*0.0008)) into away_strength from jsonb_array_elements(away_players) player;
    home_strength:=home_strength+case home_mentality when 'attack' then 2 when 'defend' then -1 else 0 end;
    away_strength:=away_strength+case away_mentality when 'attack' then 2 when 'defend' then -1 else 0 end;
  end if;

  home_strength:=home_strength+case when (v_home_tactic='Defensiva' and v_away_tactic='Ofensiva') or (v_home_tactic='Ofensiva' and v_away_tactic='Equilibrada') or (v_home_tactic='Equilibrada' and v_away_tactic='Defensiva') then 2.5 else 0 end;
  away_strength:=away_strength+case when (v_away_tactic='Defensiva' and v_home_tactic='Ofensiva') or (v_away_tactic='Ofensiva' and v_home_tactic='Equilibrada') or (v_away_tactic='Equilibrada' and v_home_tactic='Defensiva') then 2.5 else 0 end;

  for step in 1..15 loop
    event_minute:=case when p_phase=1 then step*3 else 45+step*3 end;
    event_sequence:=(p_phase-1)*20+step+1;
    r1:=public.match_random(sim.seed,(p_phase-1)*100+step*4);
    r2:=public.match_random(sim.seed,(p_phase-1)*100+step*4+1);
    r3:=public.match_random(sim.seed,(p_phase-1)*100+step*4+2);
    if r1<0.58 then
      attack_side:=case when r2<greatest(0.28,least(0.72,0.5+(home_strength-away_strength)/180.0)) then 'home' else 'away' end;
      chance:=case when attack_side='home' then greatest(0.04,least(0.30,0.10+(home_strength-away_strength)/380.0)) else greatest(0.04,least(0.30,0.10+(away_strength-home_strength)/380.0)) end;
      if attack_side='home' then
        select s.player_id into actor from public.lineup_slots s join public.owned_players p on p.id=s.player_id where s.lineup_id=home_lineup and p.position<>'GOL' order by md5(sim.seed::text||':'||step::text||':'||p.id::text) limit 1;
      else
        select s.player_id into actor from public.lineup_slots s join public.owned_players p on p.id=s.player_id where s.lineup_id=away_lineup and p.position<>'GOL' order by md5(sim.seed::text||':'||step::text||':'||p.id::text) limit 1;
      end if;
      if r3<chance then event_kind:='goal';if attack_side='home' then v_home_goals:=v_home_goals+1;else v_away_goals:=v_away_goals+1;end if;
      elsif r3<chance+0.32 then event_kind:='save';else event_kind:='miss';end if;
      insert into public.match_events(match_id,sequence,minute,event_type,side,player_id,payload)
      values(m.id,event_sequence,event_minute,event_kind,attack_side,actor,jsonb_build_object('xg',round(chance,2))) on conflict do nothing;
    end if;
  end loop;

  if p_phase=1 then
    insert into public.match_events(match_id,sequence,minute,event_type,payload) values(m.id,19,45,'halftime',jsonb_build_object('homeGoals',v_home_goals,'awayGoals',v_away_goals)) on conflict do nothing;
    update public.match_simulations set phase=1,home_goals=v_home_goals,away_goals=v_away_goals where match_id=m.id returning * into sim;
    update public.season_matches set status='halftime',home_tactic=v_home_tactic,away_tactic=v_away_tactic,home_goals=v_home_goals,away_goals=v_away_goals where id=m.id returning * into m;
    return m;
  end if;

  insert into public.match_events(match_id,sequence,minute,event_type,payload) values(m.id,39,90,'fulltime',jsonb_build_object('homeGoals',v_home_goals,'awayGoals',v_away_goals)) on conflict do nothing;
  select md5(sim.seed::text||rules||v_home_goals::text||':'||v_away_goals::text||coalesce(string_agg(event_type||':'||minute::text||':'||coalesce(side,''),',' order by sequence),''))
    into digest from public.match_events where match_id=m.id;
  update public.match_simulations set phase=2,home_goals=v_home_goals,away_goals=v_away_goals,audit_hash=digest,completed_at=now() where match_id=m.id;
  update public.season_matches set status='completed',home_tactic=v_home_tactic,away_tactic=v_away_tactic,home_goals=v_home_goals,away_goals=v_away_goals,resolved_at=now() where id=m.id returning * into m;

  update public.season_entries set played=played+1,wins=wins+case when v_home_goals>v_away_goals then 1 else 0 end,draws=draws+case when v_home_goals=v_away_goals then 1 else 0 end,
    losses=losses+case when v_home_goals<v_away_goals then 1 else 0 end,goals_for=goals_for+v_home_goals,goals_against=goals_against+v_away_goals,points=points+case when v_home_goals>v_away_goals then 3 when v_home_goals=v_away_goals then 1 else 0 end
    where season_id=m.season_id and club_id=m.home_club_id;
  update public.season_entries set played=played+1,wins=wins+case when v_away_goals>v_home_goals then 1 else 0 end,draws=draws+case when v_away_goals=v_home_goals then 1 else 0 end,
    losses=losses+case when v_away_goals<v_home_goals then 1 else 0 end,goals_for=goals_for+v_away_goals,goals_against=goals_against+v_home_goals,points=points+case when v_away_goals>v_home_goals then 3 when v_away_goals=v_home_goals then 1 else 0 end
    where season_id=m.season_id and club_id=m.away_club_id;
  update public.owned_players set energy=greatest(0,energy-9),contract_matches=greatest(0,contract_matches-1) where id in (select player_id from public.lineup_slots where lineup_id in (home_lineup,away_lineup));
  return m;
end;
$$;

-- Substitui a resolução antiga por primeiro tempo + intervalo.
create or replace function public.ready_for_season_match(p_match_id uuid,p_tactic text,p_message text default 'good_luck')
returns public.season_matches
language plpgsql
security definer
set search_path=public
as $$
declare cid uuid;club_level int;m public.season_matches;required_level int;
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  if p_message not in ('good_luck','lets_play','great_match','well_played') then raise exception 'invalid_message'; end if;
  select id,level into cid,club_level from public.clubs where owner_id=auth.uid();
  select t.unlock_level into required_level from public.tactics t where t.id=p_tactic and t.active;
  if required_level is null then raise exception 'invalid_tactic'; end if;if club_level<required_level then raise exception 'tactic_locked'; end if;
  select * into m from public.season_matches where id=p_match_id for update;
  if m.id is null or cid not in (m.home_club_id,m.away_club_id) then raise exception 'match_not_found'; end if;
  if m.status in ('halftime','completed') then return m; end if;
  insert into public.season_match_preparations(match_id,club_id,tactic,message) values(m.id,cid,p_tactic,p_message)
  on conflict(match_id,club_id) do update set tactic=excluded.tactic,message=excluded.message,prepared_at=now();
  if cid=m.home_club_id then update public.season_matches set home_ready=true,home_message=p_message,status='waiting' where id=m.id;
  else update public.season_matches set away_ready=true,away_message=p_message,status='waiting' where id=m.id;end if;
  select * into m from public.season_matches where id=m.id for update;
  if m.home_ready and m.away_ready then m:=public.simulate_match_phase(m.id,1);end if;
  return m;
end;
$$;

create or replace function public.submit_halftime_decision(
  p_match_id uuid,p_request_id uuid,p_mentality text,p_tactic text,
  p_outgoing_player_id uuid default null,p_incoming_player_id uuid default null
)
returns public.season_matches
language plpgsql
security definer
set search_path=public
as $$
declare cid uuid;club_level int;m public.season_matches;sim public.match_simulations;required_level int;own_lineup uuid;
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;if p_request_id is null then raise exception 'request_id_required'; end if;
  if p_mentality not in ('attack','balance','defend') then raise exception 'invalid_mentality'; end if;
  if (p_outgoing_player_id is null)<>(p_incoming_player_id is null) then raise exception 'incomplete_substitution'; end if;
  select id,level into cid,club_level from public.clubs where owner_id=auth.uid();
  select t.unlock_level into required_level from public.tactics t where t.id=p_tactic and t.active;if required_level is null then raise exception 'invalid_tactic'; end if;if club_level<required_level then raise exception 'tactic_locked'; end if;
  select * into m from public.season_matches where id=p_match_id for update;
  if m.id is null or cid not in (m.home_club_id,m.away_club_id) then raise exception 'match_not_found'; end if;if m.status='completed' then return m; end if;if m.status<>'halftime' then raise exception 'match_not_at_halftime'; end if;
  select * into sim from public.match_simulations where match_id=m.id for update;own_lineup:=case when cid=m.home_club_id then sim.home_lineup_id else sim.away_lineup_id end;
  if p_outgoing_player_id is not null then
    if not exists(select 1 from public.lineup_slots where lineup_id=own_lineup and player_id=p_outgoing_player_id) then raise exception 'outgoing_not_starter'; end if;
    if not exists(select 1 from public.owned_players where id=p_incoming_player_id and club_id=cid and energy>0 and contract_matches>0) then raise exception 'incoming_unavailable'; end if;
    if exists(select 1 from public.lineup_slots where lineup_id=own_lineup and player_id=p_incoming_player_id) then raise exception 'incoming_already_starter'; end if;
  end if;
  insert into public.match_halftime_decisions(match_id,club_id,request_id,mentality,tactic,outgoing_player_id,incoming_player_id)
  values(m.id,cid,p_request_id,p_mentality,p_tactic,p_outgoing_player_id,p_incoming_player_id)
  on conflict(match_id,club_id) do update set request_id=excluded.request_id,mentality=excluded.mentality,tactic=excluded.tactic,outgoing_player_id=excluded.outgoing_player_id,incoming_player_id=excluded.incoming_player_id,submitted_at=now();
  insert into public.match_events(match_id,sequence,minute,event_type,side,payload)
  values(m.id,case when cid=m.home_club_id then 20 else 21 end,46,'decision',case when cid=m.home_club_id then 'home' else 'away' end,jsonb_build_object('mentality',p_mentality,'tactic',p_tactic)) on conflict do nothing;
  if (select count(*) from public.match_halftime_decisions where match_id=m.id)=2 then m:=public.simulate_match_phase(m.id,2);end if;
  return m;
end;
$$;

create or replace view public.match_replays
as
select m.id as match_id,m.season_id,m.home_club_id,m.away_club_id,m.home_goals,m.away_goals,m.status,m.resolved_at,
       s.rules_version,s.audit_hash,e.sequence,e.minute,e.event_type,e.side,e.player_id,e.payload
  from public.season_matches m left join public.match_simulations s on s.match_id=m.id left join public.match_events e on e.match_id=m.id;

grant select on public.match_replays to authenticated;
revoke execute on function public.match_random(uuid,int) from public;
revoke execute on function public.simulate_match_phase(uuid,int) from public;
revoke execute on function public.submit_halftime_decision(uuid,uuid,text,text,uuid,uuid) from public;
grant execute on function public.ready_for_season_match(uuid,text,text) to authenticated;
grant execute on function public.submit_halftime_decision(uuid,uuid,text,text,uuid,uuid) to authenticated;

do $$ begin
  alter publication supabase_realtime add table public.match_events;
exception when duplicate_object then null;
end $$;

-- A semente permanece privada em match_simulations. O cliente recebe eventos
-- e audit_hash, mas nunca controla placar, força, condição ou recompensas.

-- ============================================================================
-- 10 / 17 — 10-planos-taticos.sql
-- ============================================================================

-- ============================================================
-- COPA PRÓ v2.6 — planos táticos por setor
-- Execute depois de 09-motor-partida.sql.
-- ============================================================

alter table public.club_lineups
  add column if not exists tactical_style text not null default 'balanced'
    check (tactical_style in ('defensive','balanced','offensive')),
  add column if not exists tactical_instructions jsonb not null default '{"defense":"hold_shape","midfield":"support","attack":"mixed"}'::jsonb,
  add column if not exists last_tactical_request_id uuid,
  add column if not exists tactical_updated_at timestamptz not null default now();

alter table public.match_simulations
  add column if not exists home_tactical_plan jsonb,
  add column if not exists away_tactical_plan jsonb;

create or replace function public.valid_tactical_instructions(p_instructions jsonb)
returns boolean
language sql
immutable
strict
set search_path=public
as $$
  select jsonb_typeof(p_instructions)='object'
     and p_instructions ?& array['defense','midfield','attack']
     and not exists(select 1 from jsonb_object_keys(p_instructions) key where key not in ('defense','midfield','attack'))
     and p_instructions->>'defense' in ('protect_box','hold_shape','high_line')
     and p_instructions->>'midfield' in ('keep_ball','support','fast_pass')
     and p_instructions->>'attack' in ('counter','wings','mixed','central')
$$;

alter table public.club_lineups drop constraint if exists club_lineups_tactical_instructions_check;
alter table public.club_lineups add constraint club_lineups_tactical_instructions_check
  check (public.valid_tactical_instructions(tactical_instructions));

-- Modificadores usados pelo servidor para recalcular a partida.
create or replace function public.tactical_plan_modifiers(p_instructions jsonb,p_style text)
returns jsonb
language plpgsql
immutable
strict
set search_path=public
as $$
declare attack int:=0;midfield int:=0;defense int:=0;fatigue int:=10;risk int:=20;
begin
  if not public.valid_tactical_instructions(p_instructions) then raise exception 'invalid_tactical_instructions'; end if;
  case p_instructions->>'defense'
    when 'protect_box' then defense:=defense+8;attack:=attack-2;midfield:=midfield-2;fatigue:=fatigue-3;risk:=risk-6;
    when 'hold_shape' then defense:=defense+3;midfield:=midfield+1;
    when 'high_line' then defense:=defense+1;attack:=attack+3;midfield:=midfield+4;fatigue:=fatigue+7;risk:=risk+9;
  end case;
  case p_instructions->>'midfield'
    when 'keep_ball' then attack:=attack-1;midfield:=midfield+7;defense:=defense+2;fatigue:=fatigue+1;risk:=risk-3;
    when 'support' then attack:=attack+2;midfield:=midfield+4;defense:=defense+2;fatigue:=fatigue+2;
    when 'fast_pass' then attack:=attack+6;midfield:=midfield+2;defense:=defense-2;fatigue:=fatigue+5;risk:=risk+5;
  end case;
  case p_instructions->>'attack'
    when 'counter' then attack:=attack+4;midfield:=midfield-1;defense:=defense+2;fatigue:=fatigue+2;risk:=risk+2;
    when 'wings' then attack:=attack+6;midfield:=midfield+1;defense:=defense-1;fatigue:=fatigue+4;risk:=risk+2;
    when 'mixed' then attack:=attack+3;midfield:=midfield+2;fatigue:=fatigue+1;
    when 'central' then attack:=attack+7;midfield:=midfield+2;defense:=defense-2;fatigue:=fatigue+4;risk:=risk+4;
  end case;
  if p_style='defensive' then defense:=defense+6;attack:=attack-3;fatigue:=fatigue-2;risk:=risk-4;
  elsif p_style='offensive' then attack:=attack+6;midfield:=midfield+2;defense:=defense-3;fatigue:=fatigue+5;risk:=risk+6;
  elsif p_style<>'balanced' then raise exception 'invalid_tactical_style';end if;
  return jsonb_build_object('attack',attack,'midfield',midfield,'defense',defense,'fatigue',greatest(4,least(35,fatigue)),'risk',greatest(0,least(100,risk)));
end;
$$;

create or replace function public.save_tactical_plan(
  p_request_id uuid,
  p_lineup_id uuid,
  p_expected_revision int,
  p_style text,
  p_instructions jsonb
)
returns public.club_lineups
language plpgsql
security definer
set search_path=public
as $$
declare lineup public.club_lineups;cid uuid;club_level int;new_tactic text;required_level int;
begin
  if auth.uid() is null then raise exception 'not_authenticated';end if;
  if p_request_id is null then raise exception 'request_id_required';end if;
  if p_style not in ('defensive','balanced','offensive') then raise exception 'invalid_tactical_style';end if;
  if not public.valid_tactical_instructions(p_instructions) then raise exception 'invalid_tactical_instructions';end if;
  select c.id,c.level into cid,club_level from public.clubs c where c.owner_id=auth.uid() for update;
  if cid is null then raise exception 'club_missing';end if;
  select * into lineup from public.club_lineups where id=p_lineup_id and club_id=cid and is_active for update;
  if lineup.id is null then raise exception 'lineup_not_found';end if;
  if lineup.last_tactical_request_id=p_request_id then return lineup;end if;
  if p_expected_revision is null or lineup.revision<>p_expected_revision then raise exception 'lineup_revision_conflict';end if;
  new_tactic:=case p_style when 'defensive' then 'Defensiva' when 'offensive' then 'Ofensiva' else 'Equilibrada' end;
  select unlock_level into required_level from public.tactics where id=new_tactic and active;
  if required_level is null or club_level<required_level then raise exception 'tactic_locked';end if;
  perform public.tactical_plan_modifiers(p_instructions,p_style);
  update public.club_lineups
     set tactic_id=new_tactic,tactical_style=p_style,tactical_instructions=p_instructions,
         revision=revision+1,last_tactical_request_id=p_request_id,tactical_updated_at=now(),updated_at=now()
   where id=lineup.id returning * into lineup;
  return lineup;
end;
$$;

-- Congela o plano junto da escalação quando a simulação nasce.
create or replace function public.snapshot_match_tactical_plans()
returns trigger
language plpgsql
security definer
set search_path=public
as $$
begin
  select jsonb_build_object('style',tactical_style,'instructions',tactical_instructions,'modifiers',public.tactical_plan_modifiers(tactical_instructions,tactical_style))
    into new.home_tactical_plan from public.club_lineups where id=new.home_lineup_id;
  select jsonb_build_object('style',tactical_style,'instructions',tactical_instructions,'modifiers',public.tactical_plan_modifiers(tactical_instructions,tactical_style))
    into new.away_tactical_plan from public.club_lineups where id=new.away_lineup_id;
  return new;
end;
$$;

drop trigger if exists before_match_simulation_snapshot_tactics on public.match_simulations;
create trigger before_match_simulation_snapshot_tactics
before insert on public.match_simulations
for each row execute function public.snapshot_match_tactical_plans();

revoke execute on function public.valid_tactical_instructions(jsonb) from public;
revoke execute on function public.tactical_plan_modifiers(jsonb,text) from public;
revoke execute on function public.snapshot_match_tactical_plans() from public;
revoke execute on function public.save_tactical_plan(uuid,uuid,int,text,jsonb) from public;
grant execute on function public.save_tactical_plan(uuid,uuid,int,text,jsonb) to authenticated;

-- O cliente envia escolhas, nunca os modificadores calculados.

-- ============================================================================
-- 11 / 17 — 11-evolucao-colecao.sql
-- ============================================================================

-- Copa Pro - Bloco 10: evolucao, colecao e economia justa
-- Execute depois de 10-planos-taticos.sql.
-- O cliente nunca escreve saldo, premio, preco, XP ou conclusao diretamente.

create extension if not exists pgcrypto with schema extensions;

-- Catalogo global. IDs sao referencias de conteudo; cada clube recebe sua propria copia em owned_players.
create table if not exists public.players (
  id uuid primary key default gen_random_uuid(),
  code text not null unique check(code ~ '^[a-z0-9_]{3,40}$'),
  display_name text not null check(char_length(display_name) between 2 and 24),
  position text not null check(position in ('GOL','ZAG','LE','LD','VOL','MC','MEI','PE','PD','ATA')),
  rarity text not null check(rarity in ('Comum','Promessa','Destaque','Craque','Lenda')),
  overall smallint not null check(overall between 40 and 99),
  potential smallint not null check(potential between overall and 99),
  pace smallint not null check(pace between 1 and 99),
  shot smallint not null check(shot between 1 and 99),
  pass smallint not null check(pass between 1 and 99),
  dribble smallint not null check(dribble between 1 and 99),
  defense smallint not null check(defense between 1 and 99),
  physical smallint not null check(physical between 1 and 99),
  active boolean not null default true,
  created_at timestamptz not null default now()
);

insert into public.players(code,display_name,position,rarity,overall,potential,pace,shot,pass,dribble,defense,physical) values
('caio_muralha','Caio Muralha','GOL','Comum',63,76,48,45,57,50,66,62),
('davi_rocha','Davi Rocha','ZAG','Comum',62,75,59,43,56,52,66,65),
('leo_vidal','Léo Vidal','ZAG','Comum',61,74,57,42,58,53,65,62),
('ravi_veloz','Ravi Veloz','LE','Comum',64,79,70,52,62,65,60,59),
('noah_costa','Noah Costa','LD','Comum',63,77,68,50,61,63,61,60),
('breno_luz','Breno Luz','VOL','Comum',62,78,59,54,64,60,65,64),
('kyan_silva','Kauã Silva','MC','Promessa',67,91,68,65,71,70,57,62),
('theo_reis','Theo Reis','MC','Comum',64,80,64,62,68,66,55,60),
('nico_santos','Nico Santos','PE','Comum',66,82,73,67,64,70,41,57),
('gui_falcao','Gui Falcão','PD','Comum',65,81,72,66,63,69,42,56),
('joao_trovao','João Trovão','ATA','Promessa',68,92,69,73,60,65,38,70),
('iago_lima','Iago Lima','GOL','Comum',58,72,44,40,52,47,62,58),
('enzo_melo','Enzo Melo','ZAG','Comum',59,73,55,40,53,50,63,62),
('lucca_dias','Lucca Dias','ATA','Comum',60,76,62,65,55,61,35,62),
('maya_freire','Maya Freire','MEI','Destaque',70,90,75,72,80,79,48,59),
('samuel_pires','Samuel Pires','VOL','Comum',63,75,64,54,67,60,68,66),
('bia_horizonte','Bia Horizonte','PE','Promessa',69,93,79,68,67,77,42,59),
('lucas_guardiao','Lucas Guardião','GOL','Destaque',72,88,55,44,66,52,78,74),
('yasmin_canhao','Yasmin Canhão','ATA','Craque',76,95,78,84,70,79,42,77),
('pedro_maestro','Pedro Maestro','MC','Destaque',73,91,71,69,84,80,59,68),
('ana_muralha','Ana Muralha','ZAG','Craque',77,94,73,49,72,65,86,83),
('dudu_foguete','Dudu Foguete','PD','Destaque',72,89,86,73,69,83,43,61),
('luna_estrela','Luna Estrela','MEI','Lenda',82,98,84,82,90,91,55,72),
('rafa_tanque','Rafa Tanque','ATA','Destaque',74,90,72,83,66,70,48,86)
on conflict(code) do update set display_name=excluded.display_name,position=excluded.position,rarity=excluded.rarity,overall=excluded.overall,potential=excluded.potential,pace=excluded.pace,shot=excluded.shot,pass=excluded.pass,dribble=excluded.dribble,defense=excluded.defense,physical=excluded.physical,active=true;

alter table public.owned_players add column if not exists template_id uuid references public.players(id);
create unique index if not exists owned_players_club_template_unique on public.owned_players(club_id,template_id) where template_id is not null;
update public.owned_players op set template_id=p.id from public.players p where op.template_id is null and lower(op.display_name)=lower(p.display_name);

create table if not exists public.club_progress (
  club_id uuid primary key references public.clubs(id) on delete cascade,
  level smallint not null default 1 check (level between 1 and 50),
  level_xp integer not null default 0 check (level_xp >= 0),
  total_xp bigint not null default 0 check (total_xp >= 0),
  updated_at timestamptz not null default now()
);

create table if not exists public.club_wallets (
  club_id uuid primary key references public.clubs(id) on delete cascade,
  coins integer not null default 500 check (coins >= 0),
  season_tokens integer not null default 0 check (season_tokens >= 0),
  promotion_materials integer not null default 0 check (promotion_materials >= 0),
  updated_at timestamptz not null default now()
);

create table if not exists public.wallet_ledger (
  id uuid primary key default gen_random_uuid(),
  club_id uuid not null references public.clubs(id) on delete cascade,
  request_id text not null,
  entry_type text not null check (entry_type in ('credit','debit')),
  reason text not null,
  coins_delta integer not null default 0,
  season_tokens_delta integer not null default 0,
  promotion_materials_delta integer not null default 0,
  balance_coins integer not null check (balance_coins >= 0),
  balance_season_tokens integer not null check (balance_season_tokens >= 0),
  balance_promotion_materials integer not null check (balance_promotion_materials >= 0),
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  unique (club_id, request_id, reason)
);

create table if not exists public.progression_requests (
  club_id uuid not null references public.clubs(id) on delete cascade,
  request_id text not null,
  action text not null,
  result jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  primary key (club_id, request_id)
);

create table if not exists public.player_progress (
  club_id uuid not null references public.clubs(id) on delete cascade,
  player_id uuid not null references public.players(id) on delete cascade,
  owned boolean not null default false,
  found_at timestamptz,
  level smallint not null default 1 check (level between 1 and 50),
  level_xp integer not null default 0 check (level_xp >= 0),
  promotion smallint not null default 0 check (promotion between 0 and 5),
  condition smallint not null default 100 check (condition between 0 and 100),
  updated_at timestamptz not null default now(),
  primary key (club_id, player_id)
);

create table if not exists public.training_jobs (
  id uuid primary key default gen_random_uuid(),
  club_id uuid not null references public.clubs(id) on delete cascade,
  player_id uuid not null references public.players(id) on delete cascade,
  focus text not null check (focus in ('finishing','passing','marking','speed','physical','goalkeeper')),
  xp_reward integer not null check (xp_reward between 1 and 500),
  attribute_gain smallint not null default 1 check (attribute_gain between 0 and 3),
  coin_cost integer not null check (coin_cost >= 0),
  condition_cost smallint not null check (condition_cost between 0 and 30),
  started_at timestamptz not null default now(),
  completes_at timestamptz not null,
  collected_at timestamptz,
  start_request_id text not null,
  collect_request_id text,
  check (completes_at > started_at),
  unique (club_id, start_request_id),
  unique (club_id, collect_request_id)
);

create unique index if not exists one_active_training_per_player
  on public.training_jobs (club_id, player_id) where collected_at is null;

create table if not exists public.collection_milestone_claims (
  club_id uuid not null references public.clubs(id) on delete cascade,
  milestone_count integer not null check (milestone_count in (5,10,20,40)),
  request_id text not null,
  claimed_at timestamptz not null default now(),
  primary key (club_id, milestone_count),
  unique (club_id, request_id)
);

create table if not exists public.club_achievements (
  club_id uuid not null references public.clubs(id) on delete cascade,
  achievement_id text not null,
  progress integer not null default 0 check (progress >= 0),
  target integer not null check (target > 0),
  unlocked_at timestamptz,
  claimed_at timestamptz,
  claim_request_id text,
  primary key (club_id, achievement_id),
  unique (club_id, claim_request_id)
);

create table if not exists public.club_trophies (
  club_id uuid not null references public.clubs(id) on delete cascade,
  trophy_id text not null,
  source text not null,
  earned_at timestamptz not null default now(),
  primary key (club_id, trophy_id)
);

create table if not exists public.daily_missions (
  club_id uuid not null references public.clubs(id) on delete cascade,
  mission_date date not null,
  slot smallint not null check (slot between 1 and 3),
  mission_type text not null,
  target integer not null check (target > 0),
  progress integer not null default 0 check (progress >= 0),
  reward_coins integer not null check (reward_coins between 0 and 500),
  claimed_at timestamptz,
  claim_request_id text,
  primary key (club_id, mission_date, slot),
  unique (club_id, mission_date, mission_type),
  unique (club_id, claim_request_id)
);

create table if not exists public.market_rotations (
  id uuid primary key default gen_random_uuid(),
  club_id uuid not null references public.clubs(id) on delete cascade,
  rotation_key text not null,
  opens_at timestamptz not null default now(),
  expires_at timestamptz not null,
  unique (club_id, rotation_key),
  check (expires_at > opens_at)
);

create table if not exists public.market_offers (
  id uuid primary key default gen_random_uuid(),
  rotation_id uuid not null references public.market_rotations(id) on delete cascade,
  club_id uuid not null references public.clubs(id) on delete cascade,
  player_id uuid not null references public.players(id) on delete cascade,
  server_price integer not null check (server_price > 0),
  purchased_at timestamptz,
  purchase_request_id text,
  unique (rotation_id, player_id),
  unique (club_id, purchase_request_id)
);

create table if not exists public.scouting_state (
  club_id uuid primary key references public.clubs(id) on delete cascade,
  bad_luck_cycles smallint not null default 0 check (bad_luck_cycles between 0 and 2),
  updated_at timestamptz not null default now()
);

create table if not exists public.scouting_sessions (
  id uuid primary key default gen_random_uuid(),
  club_id uuid not null references public.clubs(id) on delete cascade,
  rotation_key text not null,
  guaranteed_promise boolean not null default false,
  chosen_player_id uuid references public.players(id),
  choice_request_id text,
  opened_at timestamptz not null default now(),
  expires_at timestamptz not null,
  unique (club_id, rotation_key),
  unique (club_id, choice_request_id),
  check (expires_at > opened_at)
);

create table if not exists public.scouting_candidates (
  session_id uuid not null references public.scouting_sessions(id) on delete cascade,
  slot smallint not null check (slot between 1 and 3),
  player_id uuid not null references public.players(id) on delete cascade,
  visible_rarity text not null,
  visible_overall smallint not null check (visible_overall between 1 and 99),
  visible_potential smallint not null check (visible_potential between 1 and 99),
  server_fee integer not null check (server_fee > 0),
  primary key (session_id, slot),
  unique (session_id, player_id)
);

create or replace function public.club_xp_required(p_level integer)
returns integer language sql immutable as $$
  select case when greatest(1,p_level) <= 5
    then 80 + (greatest(1,p_level)-1)*40
    else 240 + (greatest(1,p_level)-5)*75 + power(greatest(1,p_level)-5,2)::integer*15 end
$$;

create or replace function public.owns_progression_club(p_club_id uuid)
returns boolean language sql stable security definer set search_path=public as $$
  select exists(select 1 from public.clubs c where c.id=p_club_id and c.owner_id=auth.uid())
$$;

revoke all on function public.owns_progression_club(uuid) from public;
grant execute on function public.owns_progression_club(uuid) to authenticated;

create or replace function public.apply_wallet_entry(
  p_club_id uuid, p_request_id text, p_reason text,
  p_coins integer default 0, p_tokens integer default 0, p_materials integer default 0,
  p_metadata jsonb default '{}'::jsonb
) returns public.wallet_ledger
language plpgsql security definer set search_path=public as $$
declare v_wallet public.club_wallets; v_entry public.wallet_ledger;
begin
  if not public.owns_progression_club(p_club_id) then raise exception 'not_allowed'; end if;
  insert into public.club_wallets(club_id) values(p_club_id) on conflict do nothing;
  select * into v_wallet from public.club_wallets where club_id=p_club_id for update;
  if v_wallet.coins+p_coins < 0 or v_wallet.season_tokens+p_tokens < 0 or v_wallet.promotion_materials+p_materials < 0 then
    raise exception 'insufficient_balance';
  end if;
  update public.club_wallets set coins=coins+p_coins, season_tokens=season_tokens+p_tokens,
    promotion_materials=promotion_materials+p_materials, updated_at=now() where club_id=p_club_id returning * into v_wallet;
  insert into public.wallet_ledger(club_id,request_id,entry_type,reason,coins_delta,season_tokens_delta,
    promotion_materials_delta,balance_coins,balance_season_tokens,balance_promotion_materials,metadata)
  values(p_club_id,p_request_id,case when p_coins<0 or p_tokens<0 or p_materials<0 then 'debit' else 'credit' end,
    p_reason,p_coins,p_tokens,p_materials,v_wallet.coins,v_wallet.season_tokens,v_wallet.promotion_materials,p_metadata)
  returning * into v_entry;
  return v_entry;
end $$;

revoke all on function public.apply_wallet_entry(uuid,text,text,integer,integer,integer,jsonb) from public, authenticated;

create or replace function public.buy_market_offer(p_club_id uuid,p_offer_id uuid,p_request_id text)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_offer public.market_offers; v_existing jsonb;
begin
  if not public.owns_progression_club(p_club_id) then raise exception 'not_allowed'; end if;
  select result into v_existing from public.progression_requests where club_id=p_club_id and request_id=p_request_id;
  if found then return v_existing; end if;
  select o.* into v_offer from public.market_offers o join public.market_rotations r on r.id=o.rotation_id
    where o.id=p_offer_id and o.club_id=p_club_id and o.purchased_at is null and r.expires_at>now() for update of o;
  if not found then raise exception 'offer_unavailable'; end if;
  perform public.apply_wallet_entry(p_club_id,p_request_id,'market_signing',-v_offer.server_price,0,0,jsonb_build_object('offer_id',p_offer_id));
  insert into public.player_progress(club_id,player_id,owned,found_at) values(p_club_id,v_offer.player_id,true,now())
    on conflict(club_id,player_id) do update set owned=true,found_at=coalesce(player_progress.found_at,now()),updated_at=now();  insert into public.owned_players(club_id,template_id,display_name,position,rarity,overall,pace,shot,pass,dribble,defense,physical,is_starter)
    select p_club_id,p.id,p.display_name,p.position,p.rarity,p.overall,p.pace,p.shot,p.pass,p.dribble,p.defense,p.physical,false
      from public.players p where p.id=v_offer.player_id
    on conflict(club_id,template_id) do nothing;
  update public.market_offers set purchased_at=now(),purchase_request_id=p_request_id where id=p_offer_id;
  v_existing=jsonb_build_object('ok',true,'player_id',v_offer.player_id,'price',v_offer.server_price);
  insert into public.progression_requests values(p_club_id,p_request_id,'buy_market_offer',v_existing,now());
  return v_existing;
end $$;

create or replace function public.choose_scout_candidate(p_club_id uuid,p_session_id uuid,p_player_id uuid,p_request_id text)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_candidate public.scouting_candidates; v_session public.scouting_sessions; v_existing jsonb;
begin
  if not public.owns_progression_club(p_club_id) then raise exception 'not_allowed'; end if;
  select result into v_existing from public.progression_requests where club_id=p_club_id and request_id=p_request_id;
  if found then return v_existing; end if;
  select * into v_session from public.scouting_sessions where id=p_session_id and club_id=p_club_id
    and chosen_player_id is null and expires_at>now() for update;
  if not found then raise exception 'scouting_unavailable'; end if;
  select * into v_candidate from public.scouting_candidates where session_id=p_session_id and player_id=p_player_id;
  if not found then raise exception 'candidate_not_offered'; end if;
  perform public.apply_wallet_entry(p_club_id,p_request_id,'scouting_choice',-v_candidate.server_fee,0,0,jsonb_build_object('session_id',p_session_id));
  insert into public.player_progress(club_id,player_id,owned,found_at) values(p_club_id,p_player_id,true,now())
    on conflict(club_id,player_id) do update set owned=true,found_at=coalesce(player_progress.found_at,now()),updated_at=now();  insert into public.owned_players(club_id,template_id,display_name,position,rarity,overall,pace,shot,pass,dribble,defense,physical,is_starter)
    select p_club_id,p.id,p.display_name,p.position,p.rarity,p.overall,p.pace,p.shot,p.pass,p.dribble,p.defense,p.physical,false
      from public.players p where p.id=p_player_id
    on conflict(club_id,template_id) do nothing;
  update public.scouting_sessions set chosen_player_id=p_player_id,choice_request_id=p_request_id where id=p_session_id;
  insert into public.scouting_state(club_id,bad_luck_cycles) values(p_club_id,case when v_candidate.visible_rarity in ('Promessa','Destaque','Craque') then 0 else 1 end)
    on conflict(club_id) do update set bad_luck_cycles=case when v_candidate.visible_rarity in ('Promessa','Destaque','Craque') then 0 else least(2,scouting_state.bad_luck_cycles+1) end,updated_at=now();
  v_existing=jsonb_build_object('ok',true,'player_id',p_player_id,'fee',v_candidate.server_fee);
  insert into public.progression_requests values(p_club_id,p_request_id,'choose_scout_candidate',v_existing,now());
  return v_existing;
end $$;

create or replace function public.collect_training(p_club_id uuid,p_job_id uuid,p_request_id text)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_job public.training_jobs; v_existing jsonb;
begin
  if not public.owns_progression_club(p_club_id) then raise exception 'not_allowed'; end if;
  select result into v_existing from public.progression_requests where club_id=p_club_id and request_id=p_request_id;
  if found then return v_existing; end if;
  select * into v_job from public.training_jobs where id=p_job_id and club_id=p_club_id and collected_at is null for update;
  if not found then raise exception 'training_unavailable'; end if;
  if now()<v_job.completes_at then raise exception 'training_not_ready'; end if;
  update public.training_jobs set collected_at=now(),collect_request_id=p_request_id where id=p_job_id and collected_at is null;
  update public.player_progress set level_xp=level_xp+v_job.xp_reward,updated_at=now()
    where club_id=p_club_id and player_id=v_job.player_id and owned=true;
  v_existing=jsonb_build_object('ok',true,'player_id',v_job.player_id,'xp',v_job.xp_reward,'focus',v_job.focus);
  insert into public.progression_requests values(p_club_id,p_request_id,'collect_training',v_existing,now());
  return v_existing;
end $$;

create or replace function public.claim_daily_mission(p_club_id uuid,p_mission_date date,p_slot smallint,p_request_id text)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_mission public.daily_missions; v_existing jsonb;
begin
  if not public.owns_progression_club(p_club_id) then raise exception 'not_allowed'; end if;
  select result into v_existing from public.progression_requests where club_id=p_club_id and request_id=p_request_id;
  if found then return v_existing; end if;
  select * into v_mission from public.daily_missions where club_id=p_club_id and mission_date=p_mission_date and slot=p_slot
    and claimed_at is null for update;
  if not found or v_mission.progress<v_mission.target then raise exception 'mission_not_complete'; end if;
  update public.daily_missions set claimed_at=now(),claim_request_id=p_request_id
    where club_id=p_club_id and mission_date=p_mission_date and slot=p_slot and claimed_at is null;
  perform public.apply_wallet_entry(p_club_id,p_request_id,'daily_mission',v_mission.reward_coins,0,0,jsonb_build_object('date',p_mission_date,'slot',p_slot));
  v_existing=jsonb_build_object('ok',true,'coins',v_mission.reward_coins);
  insert into public.progression_requests values(p_club_id,p_request_id,'claim_daily_mission',v_existing,now());
  return v_existing;
end $$;

revoke all on function public.buy_market_offer(uuid,uuid,text) from public;
revoke all on function public.choose_scout_candidate(uuid,uuid,uuid,text) from public;
revoke all on function public.collect_training(uuid,uuid,text) from public;
revoke all on function public.claim_daily_mission(uuid,date,smallint,text) from public;
grant execute on function public.buy_market_offer(uuid,uuid,text) to authenticated;
grant execute on function public.choose_scout_candidate(uuid,uuid,uuid,text) to authenticated;
grant execute on function public.collect_training(uuid,uuid,text) to authenticated;
grant execute on function public.claim_daily_mission(uuid,date,smallint,text) to authenticated;

alter table public.club_progress enable row level security;
alter table public.club_wallets enable row level security;
alter table public.wallet_ledger enable row level security;
alter table public.progression_requests enable row level security;
alter table public.player_progress enable row level security;
alter table public.training_jobs enable row level security;
alter table public.collection_milestone_claims enable row level security;
alter table public.club_achievements enable row level security;
alter table public.club_trophies enable row level security;
alter table public.daily_missions enable row level security;
alter table public.market_rotations enable row level security;
alter table public.market_offers enable row level security;
alter table public.scouting_state enable row level security;
alter table public.scouting_sessions enable row level security;
alter table public.scouting_candidates enable row level security;

do $$ declare t text; begin
  foreach t in array array['club_progress','club_wallets','wallet_ledger','progression_requests','player_progress','training_jobs','collection_milestone_claims','club_achievements','club_trophies','daily_missions','market_rotations','market_offers','scouting_state','scouting_sessions'] loop
    execute format('drop policy if exists read_own_%1$s on public.%1$I',t);
    execute format('create policy read_own_%1$s on public.%1$I for select to authenticated using (public.owns_progression_club(club_id))',t);
  end loop;
end $$;

drop policy if exists read_own_scouting_candidates on public.scouting_candidates;
create policy read_own_scouting_candidates on public.scouting_candidates for select to authenticated using (
  exists(select 1 from public.scouting_sessions s where s.id=session_id and public.owns_progression_club(s.club_id))
);

revoke insert,update,delete on public.club_progress,public.club_wallets,public.wallet_ledger,public.progression_requests,
  public.player_progress,public.training_jobs,public.collection_milestone_claims,public.club_achievements,
  public.club_trophies,public.daily_missions,public.market_rotations,public.market_offers,public.scouting_state,
  public.scouting_sessions,public.scouting_candidates from authenticated;
grant select on public.club_progress,public.club_wallets,public.wallet_ledger,public.player_progress,public.training_jobs,
  public.collection_milestone_claims,public.club_achievements,public.club_trophies,public.daily_missions,
  public.market_rotations,public.market_offers,public.scouting_state,public.scouting_sessions,public.scouting_candidates to authenticated;

comment on table public.wallet_ledger is 'Livro-caixa append-only. Cada mudanca guarda saldo final para auditoria.';
comment on column public.market_offers.server_price is 'Preco calculado no servidor e exibido antes da compra.';
comment on column public.scouting_sessions.guaranteed_promise is 'Verdadeiro quando a protecao apos dois ciclos fracos foi acionada.';

alter table public.players enable row level security;
drop policy if exists read_player_catalog on public.players;
create policy read_player_catalog on public.players for select to authenticated using(active=true);
revoke insert,update,delete on public.players from authenticated;
grant select on public.players to authenticated;
grant select(template_id) on public.owned_players to authenticated;

-- ============================================================================
-- 12 / 17 — 12-estadio-instalacoes.sql
-- ============================================================================

-- Copa Pro - Bloco 11: estadio e instalacoes
-- Execute depois de 11-evolucao-colecao.sql.
-- Sem aceleracao paga, manutencao punitiva ou bonus competitivo oculto.

create extension if not exists pgcrypto;

create table if not exists public.facility_definitions (
  facility_key text not null,
  level smallint not null check (level between 1 and 5),
  unlock_club_level smallint not null default 6 check (unlock_club_level between 1 and 50),
  coin_cost integer not null check (coin_cost > 0),
  build_seconds integer not null check (build_seconds > 0),
  benefit jsonb not null,
  primary key (facility_key,level),
  check (facility_key in ('training_center','scouting_office','medical_department','stadium'))
);

insert into public.facility_definitions(facility_key,level,unlock_club_level,coin_cost,build_seconds,benefit) values
('training_center',1,6,400,1800,'{"training_xp_bonus":8,"label":"Treinos dao +8% XP"}'),
('training_center',2,6,750,5400,'{"training_xp_bonus":16,"duration_discount":5,"label":"+16% XP e 5% menos tempo"}'),
('training_center',3,6,1250,10800,'{"training_xp_bonus":24,"duration_discount":10,"label":"+24% XP e 10% menos tempo"}'),
('training_center',4,6,1900,21600,'{"training_slots":2,"label":"Segunda vaga de treino"}'),
('training_center',5,6,2800,43200,'{"training_xp_bonus":40,"duration_discount":20,"label":"+40% XP e 20% menos tempo"}'),
('scouting_office',1,6,450,2700,'{"potential_precision":"better","label":"Potencial mais preciso"}'),
('scouting_office',2,6,800,7200,'{"free_refreshes":1,"label":"Uma troca gratis por rotacao"}'),
('scouting_office',3,6,1350,14400,'{"pity_cycles":1,"label":"Protecao contra azar antecipada"}'),
('scouting_office',4,6,2050,28800,'{"extra_market_offers":2,"label":"Duas ofertas extras"}'),
('scouting_office',5,6,3000,54000,'{"promise_every_cycles":3,"label":"Promessa a cada terceira peneira"}'),
('medical_department',1,6,350,1800,'{"recovery_bonus":10,"label":"Recuperacao +10%"}'),
('medical_department',2,6,700,5400,'{"recovery_bonus":20,"fatigue_warning":true,"label":"Recuperacao +20% e alerta"}'),
('medical_department',3,6,1150,10800,'{"fast_recovery_daily":1,"label":"Uma recuperacao rapida por dia"}'),
('medical_department',4,6,1750,21600,'{"recovery_bonus":35,"label":"Recuperacao +35%"}'),
('medical_department',5,6,2550,43200,'{"recovery_bonus":50,"competitive_bonus":0,"label":"Recuperacao +50% sem bonus de forca"}'),
('stadium',1,6,600,3600,'{"capacity":1500,"competitive_bonus":0,"cosmetic_tier":1,"label":"1.500 lugares"}'),
('stadium',2,6,1000,10800,'{"capacity":3000,"competitive_bonus":0,"cosmetic_tier":2,"label":"3.000 lugares e bandeiras"}'),
('stadium',3,6,1650,21600,'{"capacity":6000,"competitive_bonus":0,"cosmetic_tier":3,"label":"6.000 lugares e mosaicos"}'),
('stadium',4,6,2450,43200,'{"capacity":10000,"competitive_bonus":0,"cosmetic_tier":4,"label":"10.000 lugares e tunel"}'),
('stadium',5,6,3600,86400,'{"capacity":18000,"competitive_bonus":0,"cosmetic_tier":5,"label":"18.000 lugares e fachada"}')
on conflict(facility_key,level) do update set unlock_club_level=excluded.unlock_club_level,coin_cost=excluded.coin_cost,build_seconds=excluded.build_seconds,benefit=excluded.benefit;

create table if not exists public.club_facilities (
  club_id uuid not null references public.clubs(id) on delete cascade,
  facility_key text not null check (facility_key in ('training_center','scouting_office','medical_department','stadium')),
  level smallint not null default 0 check (level between 0 and 5),
  completed_at timestamptz,
  updated_at timestamptz not null default now(),
  primary key (club_id,facility_key)
);

create table if not exists public.facility_upgrade_jobs (
  id uuid primary key default gen_random_uuid(),
  club_id uuid not null references public.clubs(id) on delete cascade,
  facility_key text not null,
  from_level smallint not null,
  to_level smallint not null,
  coin_cost integer not null check (coin_cost > 0),
  benefit_snapshot jsonb not null,
  started_at timestamptz not null default now(),
  completes_at timestamptz not null,
  cancel_until timestamptz not null,
  collected_at timestamptz,
  canceled_at timestamptz,
  start_request_id text not null,
  finish_request_id text,
  check (to_level=from_level+1),
  check (completes_at>started_at),
  unique (club_id,start_request_id),
  unique (club_id,finish_request_id)
);

create unique index if not exists one_active_facility_upgrade_per_club
on public.facility_upgrade_jobs(club_id) where collected_at is null and canceled_at is null;

create table if not exists public.stadium_supporter_state (
  club_id uuid primary key references public.clubs(id) on delete cascade,
  supporters integer not null default 350 check (supporters >= 0),
  reputation integer not null default 0 check (reputation >= 0),
  last_attendance integer not null default 0 check (last_attendance >= 0),
  total_home_income integer not null default 0 check (total_home_income >= 0),
  updated_at timestamptz not null default now()
);

create table if not exists public.facility_requests (
  club_id uuid not null references public.clubs(id) on delete cascade,
  request_id text not null,
  action text not null,
  result jsonb not null,
  created_at timestamptz not null default now(),
  primary key(club_id,request_id)
);

create or replace function public.start_facility_upgrade(p_club_id uuid,p_facility_key text,p_request_id text)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_existing jsonb;v_current smallint;v_level smallint;v_def public.facility_definitions;v_job public.facility_upgrade_jobs;
begin
  if not public.owns_progression_club(p_club_id) then raise exception 'not_allowed';end if;
  select result into v_existing from public.facility_requests where club_id=p_club_id and request_id=p_request_id;if found then return v_existing;end if;
  if exists(select 1 from public.facility_upgrade_jobs where club_id=p_club_id and collected_at is null and canceled_at is null) then raise exception 'construction_slots_full';end if;
  insert into public.club_facilities(club_id,facility_key) values(p_club_id,p_facility_key) on conflict do nothing;
  select level into v_current from public.club_facilities where club_id=p_club_id and facility_key=p_facility_key for update;
  select coalesce(cp.level,c.level) into v_level from public.clubs c left join public.club_progress cp on cp.club_id=c.id where c.id=p_club_id;
  select * into v_def from public.facility_definitions where facility_key=p_facility_key and level=v_current+1;
  if not found then raise exception 'facility_maxed_or_invalid';end if;if v_level<v_def.unlock_club_level then raise exception 'facility_locked';end if;
  perform public.apply_wallet_entry(p_club_id,p_request_id,'facility_upgrade',-v_def.coin_cost,0,0,jsonb_build_object('facility',p_facility_key,'level',v_current+1));
  insert into public.facility_upgrade_jobs(club_id,facility_key,from_level,to_level,coin_cost,benefit_snapshot,completes_at,cancel_until,start_request_id)
  values(p_club_id,p_facility_key,v_current,v_current+1,v_def.coin_cost,v_def.benefit,now()+make_interval(secs=>v_def.build_seconds),now()+interval '5 minutes',p_request_id) returning * into v_job;
  v_existing=jsonb_build_object('ok',true,'job_id',v_job.id,'facility',p_facility_key,'to_level',v_job.to_level,'cost',v_job.coin_cost,'completes_at',v_job.completes_at,'benefit',v_job.benefit_snapshot);
  insert into public.facility_requests values(p_club_id,p_request_id,'start_upgrade',v_existing,now());return v_existing;
end $$;

create or replace function public.cancel_facility_upgrade(p_club_id uuid,p_job_id uuid,p_request_id text)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_existing jsonb;v_job public.facility_upgrade_jobs;
begin
  if not public.owns_progression_club(p_club_id) then raise exception 'not_allowed';end if;
  select result into v_existing from public.facility_requests where club_id=p_club_id and request_id=p_request_id;if found then return v_existing;end if;
  select * into v_job from public.facility_upgrade_jobs where id=p_job_id and club_id=p_club_id and collected_at is null and canceled_at is null for update;
  if not found then raise exception 'upgrade_job_not_found';end if;if now()>v_job.cancel_until then raise exception 'cancel_window_closed';end if;
  update public.facility_upgrade_jobs set canceled_at=now(),finish_request_id=p_request_id where id=p_job_id;
  perform public.apply_wallet_entry(p_club_id,p_request_id,'facility_cancel_refund',v_job.coin_cost,0,0,jsonb_build_object('job_id',p_job_id));
  v_existing=jsonb_build_object('ok',true,'refund',v_job.coin_cost);insert into public.facility_requests values(p_club_id,p_request_id,'cancel_upgrade',v_existing,now());return v_existing;
end $$;

create or replace function public.collect_facility_upgrade(p_club_id uuid,p_job_id uuid,p_request_id text)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_existing jsonb;v_job public.facility_upgrade_jobs;
begin
  if not public.owns_progression_club(p_club_id) then raise exception 'not_allowed';end if;
  select result into v_existing from public.facility_requests where club_id=p_club_id and request_id=p_request_id;if found then return v_existing;end if;
  select * into v_job from public.facility_upgrade_jobs where id=p_job_id and club_id=p_club_id and collected_at is null and canceled_at is null for update;
  if not found then raise exception 'upgrade_job_not_found';end if;if now()<v_job.completes_at then raise exception 'upgrade_not_ready';end if;
  update public.club_facilities set level=v_job.to_level,completed_at=now(),updated_at=now() where club_id=p_club_id and facility_key=v_job.facility_key and level=v_job.from_level;
  if not found then raise exception 'facility_level_conflict';end if;
  update public.facility_upgrade_jobs set collected_at=now(),finish_request_id=p_request_id where id=p_job_id;
  v_existing=jsonb_build_object('ok',true,'facility',v_job.facility_key,'level',v_job.to_level,'benefit',v_job.benefit_snapshot);insert into public.facility_requests values(p_club_id,p_request_id,'collect_upgrade',v_existing,now());return v_existing;
end $$;

create or replace function public.record_stadium_match(p_club_id uuid,p_match_id uuid,p_result text,p_is_home boolean,p_request_id text)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_existing jsonb;v_support public.stadium_supporter_state;v_level smallint;v_capacity integer;v_gain integer;v_attendance integer;v_income integer;
begin
  if not public.owns_progression_club(p_club_id) then raise exception 'not_allowed';end if;if p_result not in('win','draw','loss') then raise exception 'invalid_result';end if;
  select result into v_existing from public.facility_requests where club_id=p_club_id and request_id=p_request_id;if found then return v_existing;end if;
  if not exists(select 1 from public.season_matches where id=p_match_id and (home_club_id=p_club_id or away_club_id=p_club_id) and status='completed') then raise exception 'match_not_finished';end if;
  insert into public.stadium_supporter_state(club_id) values(p_club_id) on conflict do nothing;select * into v_support from public.stadium_supporter_state where club_id=p_club_id for update;
  select coalesce(level,0) into v_level from public.club_facilities where club_id=p_club_id and facility_key='stadium';v_level=coalesce(v_level,0);v_capacity=(array[500,1500,3000,6000,10000,18000])[v_level+1];v_gain=case p_result when 'win' then 35 when 'draw' then 18 else 8 end;
  v_attendance=case when p_is_home then least(v_capacity,round(280+(v_support.supporters+v_gain)*.82)::integer) else 0 end;v_income=case when p_is_home then greatest(15,round(v_attendance*(.025+v_level*.002))::integer) else 0 end;
  update public.stadium_supporter_state set supporters=supporters+v_gain,reputation=reputation+case p_result when 'win' then 3 when 'draw' then 1 else 0 end,last_attendance=v_attendance,total_home_income=total_home_income+v_income,updated_at=now() where club_id=p_club_id;
  if v_income>0 then perform public.apply_wallet_entry(p_club_id,p_request_id,'home_match_income',v_income,0,0,jsonb_build_object('match_id',p_match_id,'attendance',v_attendance));end if;
  v_existing=jsonb_build_object('ok',true,'supporters_gained',v_gain,'attendance',v_attendance,'income',v_income,'competitive_bonus',0);insert into public.facility_requests values(p_club_id,p_request_id,'stadium_match',v_existing,now());return v_existing;
end $$;

revoke all on function public.start_facility_upgrade(uuid,text,text),public.cancel_facility_upgrade(uuid,uuid,text),public.collect_facility_upgrade(uuid,uuid,text),public.record_stadium_match(uuid,uuid,text,boolean,text) from public;
grant execute on function public.start_facility_upgrade(uuid,text,text),public.cancel_facility_upgrade(uuid,uuid,text),public.collect_facility_upgrade(uuid,uuid,text),public.record_stadium_match(uuid,uuid,text,boolean,text) to authenticated;
alter table public.facility_definitions enable row level security;alter table public.club_facilities enable row level security;alter table public.facility_upgrade_jobs enable row level security;alter table public.stadium_supporter_state enable row level security;alter table public.facility_requests enable row level security;
drop policy if exists read_facility_defs on public.facility_definitions;create policy read_facility_defs on public.facility_definitions for select to authenticated using(true);
drop policy if exists read_own_club_facilities on public.club_facilities;create policy read_own_club_facilities on public.club_facilities for select to authenticated using(public.owns_progression_club(club_id));
drop policy if exists read_own_facility_jobs on public.facility_upgrade_jobs;create policy read_own_facility_jobs on public.facility_upgrade_jobs for select to authenticated using(public.owns_progression_club(club_id));
drop policy if exists read_own_stadium_supporters on public.stadium_supporter_state;create policy read_own_stadium_supporters on public.stadium_supporter_state for select to authenticated using(public.owns_progression_club(club_id));
revoke insert,update,delete on public.facility_definitions,public.club_facilities,public.facility_upgrade_jobs,public.stadium_supporter_state,public.facility_requests from authenticated;
grant select on public.facility_definitions,public.club_facilities,public.facility_upgrade_jobs,public.stadium_supporter_state to authenticated;

-- ============================================================================
-- 13 / 17 — 13-social-seguro.sql
-- ============================================================================

-- Copa Pro - Bloco 12: social seguro e desafios assincronos
-- Execute depois de 12-estadio-instalacoes.sql.
-- Sem chat livre. Presenca aproximada. Amistosos nao alteram rating nem pagam moedas.

create extension if not exists pgcrypto;

create table if not exists public.social_profiles (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  friend_code text not null unique check(friend_code~'^[A-Z0-9]{3}-[A-Z0-9]{3}$'),
  allow_friend_requests boolean not null default true,
  allow_challenges boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.player_presence (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  is_online boolean not null default false,
  last_seen_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.friendships (
  id uuid primary key default gen_random_uuid(),
  user_low uuid not null references public.profiles(id) on delete cascade,
  user_high uuid not null references public.profiles(id) on delete cascade,
  requester_id uuid not null references public.profiles(id) on delete cascade,
  status text not null default 'pending' check(status in('pending','accepted','declined')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check(user_low<>user_high),
  check(requester_id in(user_low,user_high)),
  unique(user_low,user_high)
);

create table if not exists public.player_blocks (
  blocker_id uuid not null references public.profiles(id) on delete cascade,
  blocked_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key(blocker_id,blocked_id),
  check(blocker_id<>blocked_id)
);

create table if not exists public.name_reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.profiles(id) on delete cascade,
  reported_id uuid not null references public.profiles(id) on delete cascade,
  nick_snapshot text not null,
  reason text not null check(reason in('inappropriate_name','impersonation','bullying','spam')),
  status text not null default 'queued' check(status in('queued','reviewing','actioned','dismissed')),
  created_at timestamptz not null default now(),
  check(reporter_id<>reported_id)
);
create index if not exists name_reports_recent_lookup on public.name_reports(reporter_id,reported_id,created_at desc);

create table if not exists public.social_rate_events (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  action text not null check(action in('friend_request','challenge','report')),
  created_at timestamptz not null default now()
);

create table if not exists public.friend_challenges (
  id uuid primary key default gen_random_uuid(),
  request_id text not null,
  home_user_id uuid not null references public.profiles(id) on delete cascade,
  away_user_id uuid not null references public.profiles(id) on delete cascade,
  home_club_id uuid not null references public.clubs(id),
  away_club_id uuid not null references public.clubs(id),
  home_rating_snapshot integer not null,
  away_rating_snapshot integer not null,
  status text not null default 'invited' check(status in('invited','accepted','declined','resolved','canceled','expired')),
  rules_version text not null default 'friend-v1',
  home_ready boolean not null default false,
  away_ready boolean not null default false,
  home_tactic text,
  away_tactic text,
  home_message text,
  away_message text,
  home_goals smallint,
  away_goals smallint,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default(now()+interval '48 hours'),
  resolved_at timestamptz,
  updated_at timestamptz not null default now(),
  check(home_user_id<>away_user_id),
  check(home_club_id<>away_club_id),
  check(home_tactic is null or home_tactic in('Defensiva','Equilibrada','Ofensiva','Contra-ataque','Pressao')),
  check(away_tactic is null or away_tactic in('Defensiva','Equilibrada','Ofensiva','Contra-ataque','Pressao')),
  check(home_message is null or home_message in('good_luck','lets_play','great_match','well_played','nice_team','see_you_next')),
  check(away_message is null or away_message in('good_luck','lets_play','great_match','well_played','nice_team','see_you_next')),
  unique(home_user_id,request_id)
);
create unique index if not exists one_active_friend_challenge_per_pair on public.friend_challenges(least(home_user_id::text,away_user_id::text),greatest(home_user_id::text,away_user_id::text)) where status in('invited','accepted');

create or replace function public.ensure_social_profile()
returns text language plpgsql security definer set search_path=public as $$
declare v_code text;begin
  select friend_code into v_code from public.social_profiles where user_id=auth.uid();if found then return v_code;end if;
  loop v_code=upper(substr(encode(extensions.gen_random_bytes(3),'hex'),1,3)||'-'||substr(encode(extensions.gen_random_bytes(3),'hex'),1,3));begin insert into public.social_profiles(user_id,friend_code) values(auth.uid(),v_code);return v_code;exception when unique_violation then end;end loop;
end $$;

create or replace function public.touch_social_presence(p_online boolean default true)
returns void language plpgsql security definer set search_path=public as $$
begin insert into public.player_presence(user_id,is_online,last_seen_at,updated_at) values(auth.uid(),p_online,now(),now()) on conflict(user_id) do update set is_online=excluded.is_online,last_seen_at=now(),updated_at=now();end $$;

create or replace function public.lookup_player_by_friend_code(p_code text)
returns table(user_id uuid,nick text,club_name text,division text,rating integer,trophies bigint,presence_bucket text)
language sql security definer stable set search_path=public as $$
  select p.id,p.nick::text,c.name,c.division,c.rating,(select count(*) from public.club_trophies t where t.club_id=c.id),
    case when pr.is_online then 'online' when now()-pr.last_seen_at<interval '2 hours' then 'recent' when now()-pr.last_seen_at<interval '1 day' then 'today' when now()-pr.last_seen_at<interval '7 days' then 'week' else 'away' end
  from public.social_profiles sp join public.profiles p on p.id=sp.user_id join public.clubs c on c.owner_id=p.id left join public.player_presence pr on pr.user_id=p.id
  where sp.friend_code=upper(trim(p_code)) and p.id<>auth.uid() and not exists(select 1 from public.player_blocks b where (b.blocker_id=auth.uid() and b.blocked_id=p.id) or (b.blocker_id=p.id and b.blocked_id=auth.uid()))
$$;

create or replace function public.check_social_rate(p_action text,p_limit integer,p_window interval)
returns void language plpgsql security definer set search_path=public as $$
begin if (select count(*) from public.social_rate_events where user_id=auth.uid() and action=p_action and created_at>now()-p_window)>=p_limit then raise exception 'rate_limited';end if;insert into public.social_rate_events(user_id,action) values(auth.uid(),p_action);end $$;
revoke all on function public.check_social_rate(text,integer,interval) from public,authenticated;

create or replace function public.send_friend_request(p_friend_code text)
returns public.friendships language plpgsql security definer set search_path=public as $$
declare v_target uuid;v_low uuid;v_high uuid;v_friend public.friendships;begin
  perform public.ensure_social_profile();perform public.check_social_rate('friend_request',10,interval '1 day');select user_id into v_target from public.social_profiles where friend_code=upper(trim(p_friend_code)) and allow_friend_requests;
  if v_target is null or v_target=auth.uid() then raise exception 'player_not_found';end if;if exists(select 1 from public.player_blocks where (blocker_id=auth.uid() and blocked_id=v_target) or(blocker_id=v_target and blocked_id=auth.uid())) then raise exception 'player_blocked';end if;
  v_low=case when auth.uid()::text<v_target::text then auth.uid() else v_target end;v_high=case when auth.uid()::text<v_target::text then v_target else auth.uid() end;
  insert into public.friendships(user_low,user_high,requester_id,status) values(v_low,v_high,auth.uid(),'pending') on conflict(user_low,user_high) do update set requester_id=auth.uid(),status=case when friendships.status='accepted' then 'accepted' else 'pending' end,updated_at=now() returning * into v_friend;return v_friend;
end $$;

create or replace function public.respond_friend_request(p_friendship_id uuid,p_accept boolean)
returns public.friendships language plpgsql security definer set search_path=public as $$
declare v_friend public.friendships;begin select * into v_friend from public.friendships where id=p_friendship_id and auth.uid() in(user_low,user_high) and requester_id<>auth.uid() and status='pending' for update;if not found then raise exception 'request_not_found';end if;update public.friendships set status=case when p_accept then 'accepted' else 'declined' end,updated_at=now() where id=p_friendship_id returning * into v_friend;return v_friend;end $$;

create or replace function public.block_player(p_user_id uuid)
returns void language plpgsql security definer set search_path=public as $$
begin if p_user_id=auth.uid() then raise exception 'invalid_target';end if;insert into public.player_blocks(blocker_id,blocked_id) values(auth.uid(),p_user_id) on conflict do nothing;delete from public.friendships where auth.uid() in(user_low,user_high) and p_user_id in(user_low,user_high);update public.friend_challenges set status='canceled',updated_at=now() where auth.uid() in(home_user_id,away_user_id) and p_user_id in(home_user_id,away_user_id) and status in('invited','accepted');end $$;

create or replace function public.report_player_name(p_user_id uuid,p_reason text)
returns uuid language plpgsql security definer set search_path=public as $$
declare v_id uuid;v_nick text;begin if exists(select 1 from public.name_reports where reporter_id=auth.uid() and reported_id=p_user_id and created_at>now()-interval '1 day') then raise exception 'report_already_sent';end if;if p_reason not in('inappropriate_name','impersonation','bullying','spam') then raise exception 'invalid_reason';end if;perform public.check_social_rate('report',5,interval '1 day');select nick::text into v_nick from public.profiles where id=p_user_id;if v_nick is null or p_user_id=auth.uid() then raise exception 'invalid_target';end if;insert into public.name_reports(reporter_id,reported_id,nick_snapshot,reason) values(auth.uid(),p_user_id,v_nick,p_reason) returning id into v_id;return v_id;end $$;

create or replace function public.create_friend_challenge(p_friend_user_id uuid,p_tactic text,p_message text,p_request_id text)
returns uuid language plpgsql security definer set search_path=public as $$
declare v_home public.clubs;v_away public.clubs;v_id uuid;v_low uuid;v_high uuid;begin
  select id into v_id from public.friend_challenges where home_user_id=auth.uid() and request_id=p_request_id;if found then return v_id;end if;
  if p_tactic not in('Defensiva','Equilibrada','Ofensiva','Contra-ataque','Pressao') then raise exception 'invalid_tactic';end if;if p_message not in('good_luck','lets_play','great_match','well_played','nice_team','see_you_next') then raise exception 'unsafe_message';end if;perform public.check_social_rate('challenge',6,interval '1 hour');
  v_low=case when auth.uid()::text<p_friend_user_id::text then auth.uid() else p_friend_user_id end;v_high=case when auth.uid()::text<p_friend_user_id::text then p_friend_user_id else auth.uid() end;if not exists(select 1 from public.friendships where user_low=v_low and user_high=v_high and status='accepted') then raise exception 'friend_required';end if;if exists(select 1 from public.player_blocks where (blocker_id=auth.uid() and blocked_id=p_friend_user_id) or(blocker_id=p_friend_user_id and blocked_id=auth.uid())) then raise exception 'player_blocked';end if;
  select * into v_home from public.clubs where owner_id=auth.uid();select * into v_away from public.clubs where owner_id=p_friend_user_id;if v_home.id is null or v_away.id is null then raise exception 'club_not_found';end if;
  insert into public.friend_challenges(request_id,home_user_id,away_user_id,home_club_id,away_club_id,home_rating_snapshot,away_rating_snapshot,home_ready,home_tactic,home_message)
  values(p_request_id,auth.uid(),p_friend_user_id,v_home.id,v_away.id,v_home.rating,v_away.rating,true,p_tactic,p_message) returning id into v_id;return v_id;
end $$;

create or replace function public.prepare_friend_challenge(p_challenge_id uuid,p_accept boolean,p_tactic text,p_message text)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v public.friend_challenges;v_roll integer;v_chance integer;v_hg integer;v_ag integer;begin
  if p_accept and p_tactic not in('Defensiva','Equilibrada','Ofensiva','Contra-ataque','Pressao') then raise exception 'invalid_tactic';end if;if p_accept and p_message not in('good_luck','lets_play','great_match','well_played','nice_team','see_you_next') then raise exception 'unsafe_message';end if;
  select * into v from public.friend_challenges where id=p_challenge_id and auth.uid()=away_user_id and status='invited' and expires_at>now() for update;if not found then raise exception 'challenge_not_available';end if;if not p_accept then update public.friend_challenges set status='declined',updated_at=now() where id=v.id;return jsonb_build_object('status','declined');end if;
  update public.friend_challenges set status='accepted',away_ready=true,away_tactic=p_tactic,away_message=p_message,updated_at=now() where id=v.id returning * into v;
  if v.home_ready and v.away_ready then v_chance=greatest(220,least(780,500+round((v.home_rating_snapshot-v.away_rating_snapshot)*1.3)::integer));v_roll=abs(hashtextextended(v.id::text||v.rules_version,0)%1000);if abs(v_roll-v_chance)<100 then v_hg=1;v_ag=1;elsif v_roll<v_chance then v_hg=2+abs(hashtextextended(v.id::text,1)%2);v_ag=abs(hashtextextended(v.id::text,2)%2);else v_hg=abs(hashtextextended(v.id::text,1)%2);v_ag=2+abs(hashtextextended(v.id::text,2)%2);end if;update public.friend_challenges set status='resolved',home_goals=v_hg,away_goals=v_ag,resolved_at=now(),updated_at=now() where id=v.id;return jsonb_build_object('status','resolved','home_goals',v_hg,'away_goals',v_ag,'rating_change',0,'coin_reward',0);end if;return jsonb_build_object('status','accepted');
end $$;

create or replace function public.get_my_friend_challenges()
returns table(id uuid,friend_user_id uuid,status text,my_tactic text,opponent_tactic text,my_message text,opponent_message text,home_goals smallint,away_goals smallint,created_at timestamptz,expires_at timestamptz)
language sql security definer stable set search_path=public as $$
  select c.id,case when c.home_user_id=auth.uid() then c.away_user_id else c.home_user_id end,c.status,case when c.home_user_id=auth.uid() then c.home_tactic else c.away_tactic end,
  case when c.status='resolved' then case when c.home_user_id=auth.uid() then c.away_tactic else c.home_tactic end else 'hidden' end,
  case when c.home_user_id=auth.uid() then c.home_message else c.away_message end,case when c.status='resolved' then case when c.home_user_id=auth.uid() then c.away_message else c.home_message end else null end,c.home_goals,c.away_goals,c.created_at,c.expires_at
  from public.friend_challenges c where auth.uid() in(c.home_user_id,c.away_user_id) order by c.created_at desc limit 30
$$;

revoke all on function public.ensure_social_profile(),public.touch_social_presence(boolean),public.lookup_player_by_friend_code(text),public.send_friend_request(text),public.respond_friend_request(uuid,boolean),public.block_player(uuid),public.report_player_name(uuid,text),public.create_friend_challenge(uuid,text,text,text),public.prepare_friend_challenge(uuid,boolean,text,text),public.get_my_friend_challenges() from public;
grant execute on function public.ensure_social_profile(),public.touch_social_presence(boolean),public.lookup_player_by_friend_code(text),public.send_friend_request(text),public.respond_friend_request(uuid,boolean),public.block_player(uuid),public.report_player_name(uuid,text),public.create_friend_challenge(uuid,text,text,text),public.prepare_friend_challenge(uuid,boolean,text,text),public.get_my_friend_challenges() to authenticated;

alter table public.social_profiles enable row level security;alter table public.player_presence enable row level security;alter table public.friendships enable row level security;alter table public.player_blocks enable row level security;alter table public.name_reports enable row level security;alter table public.social_rate_events enable row level security;alter table public.friend_challenges enable row level security;
drop policy if exists read_own_social_profile on public.social_profiles;create policy read_own_social_profile on public.social_profiles for select to authenticated using(user_id=auth.uid());
drop policy if exists read_own_friendships on public.friendships;create policy read_own_friendships on public.friendships for select to authenticated using(auth.uid() in(user_low,user_high));
drop policy if exists read_own_blocks on public.player_blocks;create policy read_own_blocks on public.player_blocks for select to authenticated using(blocker_id=auth.uid());
drop policy if exists read_own_reports on public.name_reports;create policy read_own_reports on public.name_reports for select to authenticated using(reporter_id=auth.uid());
revoke all on public.player_presence,public.social_rate_events,public.friend_challenges from authenticated;
revoke insert,update,delete on public.social_profiles,public.friendships,public.player_blocks,public.name_reports from authenticated;
grant select on public.social_profiles,public.friendships,public.player_blocks,public.name_reports to authenticated;

comment on table public.player_presence is 'Horario exato privado; cliente recebe apenas faixa aproximada pelas RPCs.';
comment on table public.friend_challenges is 'Amistoso assincrono sem rating, moedas ou chat livre; tatica rival fica oculta ate resolver.';

-- ============================================================================
-- 14 / 17 — 14-fechamento-seguranca.sql
-- ============================================================================

-- Copa Pro - fechamento tecnico
-- Execute depois de 13-social-seguro.sql.
-- Remove a assinatura antiga que aceitava resultado do cliente e fecha pagamento duplicado por partida.

create table if not exists public.stadium_match_claims (
  club_id uuid not null references public.clubs(id) on delete cascade,
  match_id uuid not null references public.season_matches(id) on delete cascade,
  request_id text not null,
  result_snapshot text not null check(result_snapshot in('win','draw','loss')),
  income integer not null check(income>=0),
  attendance integer not null check(attendance>=0),
  created_at timestamptz not null default now(),
  primary key(club_id,match_id),
  unique(club_id,request_id)
);

revoke all on function public.record_stadium_match(uuid,uuid,text,boolean,text) from public,authenticated;
drop function if exists public.record_stadium_match(uuid,uuid,text,boolean,text);

create or replace function public.record_stadium_match(p_club_id uuid,p_match_id uuid,p_request_id text)
returns jsonb language plpgsql security definer set search_path=public as $$
declare
  v_existing jsonb;v_support public.stadium_supporter_state;v_match public.season_matches;
  v_result text;v_is_home boolean;v_level smallint;v_capacity integer;v_gain integer;
  v_attendance integer;v_income integer;
begin
  if not public.owns_progression_club(p_club_id) then raise exception 'not_allowed';end if;
  select result into v_existing from public.facility_requests where club_id=p_club_id and request_id=p_request_id;
  if found then return v_existing;end if;
  select * into v_match from public.season_matches
    where id=p_match_id and (home_club_id=p_club_id or away_club_id=p_club_id) and status='completed' for update;
  if not found then raise exception 'match_not_finished';end if;
  if exists(select 1 from public.stadium_match_claims where club_id=p_club_id and match_id=p_match_id) then raise exception 'stadium_match_already_recorded';end if;
  v_is_home=v_match.home_club_id=p_club_id;
  v_result=case when v_match.home_goals=v_match.away_goals then 'draw'
    when (v_is_home and v_match.home_goals>v_match.away_goals) or (not v_is_home and v_match.away_goals>v_match.home_goals) then 'win' else 'loss' end;
  insert into public.stadium_supporter_state(club_id) values(p_club_id) on conflict do nothing;
  select * into v_support from public.stadium_supporter_state where club_id=p_club_id for update;
  select coalesce(level,0) into v_level from public.club_facilities where club_id=p_club_id and facility_key='stadium';
  v_level=coalesce(v_level,0);v_capacity=(array[500,1500,3000,6000,10000,18000])[v_level+1];
  v_gain=case v_result when 'win' then 35 when 'draw' then 18 else 8 end;
  v_attendance=case when v_is_home then least(v_capacity,round(280+(v_support.supporters+v_gain)*.82)::integer) else 0 end;
  v_income=case when v_is_home then greatest(15,round(v_attendance*(.025+v_level*.002))::integer) else 0 end;
  insert into public.stadium_match_claims(club_id,match_id,request_id,result_snapshot,income,attendance)
    values(p_club_id,p_match_id,p_request_id,v_result,v_income,v_attendance);
  update public.stadium_supporter_state set supporters=supporters+v_gain,
    reputation=reputation+case v_result when 'win' then 3 when 'draw' then 1 else 0 end,
    last_attendance=v_attendance,total_home_income=total_home_income+v_income,updated_at=now() where club_id=p_club_id;
  if v_income>0 then perform public.apply_wallet_entry(p_club_id,p_request_id,'home_match_income',v_income,0,0,jsonb_build_object('match_id',p_match_id,'attendance',v_attendance));end if;
  v_existing=jsonb_build_object('ok',true,'result',v_result,'supporters_gained',v_gain,'attendance',v_attendance,'income',v_income,'competitive_bonus',0);
  insert into public.facility_requests values(p_club_id,p_request_id,'stadium_match',v_existing,now());return v_existing;
end $$;

revoke all on function public.record_stadium_match(uuid,uuid,text) from public;
grant execute on function public.record_stadium_match(uuid,uuid,text) to authenticated;
alter table public.stadium_match_claims enable row level security;
drop policy if exists read_own_stadium_match_claims on public.stadium_match_claims;
create policy read_own_stadium_match_claims on public.stadium_match_claims for select to authenticated using(public.owns_progression_club(club_id));
revoke insert,update,delete on public.stadium_match_claims from authenticated;
grant select on public.stadium_match_claims to authenticated;

-- ============================================================================
-- 15 / 17 — 15-integracao-produto.sql
-- ============================================================================

-- Copa Pro - integracao final dos sistemas de jogo
-- Execute depois de 14-fechamento-seguranca.sql.
-- Fecha catalogo, inicializacao, treino, mercado, peneira e recompensas de partida.

create extension if not exists pgcrypto;

create or replace function public.grant_club_xp_internal(p_club_id uuid,p_xp integer)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v public.club_progress;v_level smallint;v_xp integer;v_total bigint;v_need integer;
begin
  if p_xp<0 then raise exception 'invalid_xp';end if;
  insert into public.club_progress(club_id) values(p_club_id) on conflict do nothing;
  select * into v from public.club_progress where club_id=p_club_id for update;
  v_level=v.level;v_xp=v.level_xp+p_xp;v_total=v.total_xp+p_xp;
  while v_level<50 loop
    v_need=public.club_xp_required(v_level);exit when v_xp<v_need;
    v_xp=v_xp-v_need;v_level=v_level+1;
  end loop;
  update public.club_progress set level=v_level,level_xp=v_xp,total_xp=v_total,updated_at=now() where club_id=p_club_id;
  update public.clubs set level=v_level,xp=v_xp,updated_at=now() where id=p_club_id;
  return jsonb_build_object('level',v_level,'level_xp',v_xp,'total_xp',v_total);
end $$;
revoke all on function public.grant_club_xp_internal(uuid,integer) from public,anon,authenticated;

create or replace function public.apply_server_wallet_entry(
  p_club_id uuid,p_request_id text,p_reason text,p_coins integer default 0,p_tokens integer default 0,p_materials integer default 0,p_metadata jsonb default '{}'::jsonb
) returns public.wallet_ledger language plpgsql security definer set search_path=public as $$
declare v_wallet public.club_wallets;v_entry public.wallet_ledger;
begin
  select * into v_entry from public.wallet_ledger where club_id=p_club_id and request_id=p_request_id and reason=p_reason;
  if found then return v_entry;end if;
  insert into public.club_wallets(club_id) values(p_club_id) on conflict do nothing;
  select * into v_wallet from public.club_wallets where club_id=p_club_id for update;
  if v_wallet.coins+p_coins<0 or v_wallet.season_tokens+p_tokens<0 or v_wallet.promotion_materials+p_materials<0 then raise exception 'insufficient_balance';end if;
  update public.club_wallets set coins=coins+p_coins,season_tokens=season_tokens+p_tokens,promotion_materials=promotion_materials+p_materials,updated_at=now()
    where club_id=p_club_id returning * into v_wallet;
  insert into public.wallet_ledger(club_id,request_id,entry_type,reason,coins_delta,season_tokens_delta,promotion_materials_delta,balance_coins,balance_season_tokens,balance_promotion_materials,metadata)
    values(p_club_id,p_request_id,case when p_coins<0 or p_tokens<0 or p_materials<0 then 'debit' else 'credit' end,p_reason,p_coins,p_tokens,p_materials,v_wallet.coins,v_wallet.season_tokens,v_wallet.promotion_materials,p_metadata)
    returning * into v_entry;
  return v_entry;
end $$;
revoke all on function public.apply_server_wallet_entry(uuid,text,text,integer,integer,integer,jsonb) from public,anon,authenticated;

create or replace function public.ensure_club_runtime(p_club_id uuid)
returns void language plpgsql security definer set search_path=public as $$
declare v_owner uuid;v_code text;
begin
  select owner_id into v_owner from public.clubs where id=p_club_id;if v_owner is null then raise exception 'club_missing';end if;
  insert into public.club_progress(club_id,level,level_xp,total_xp) select id,level,xp,xp from public.clubs where id=p_club_id on conflict do nothing;
  insert into public.club_wallets(club_id) values(p_club_id) on conflict do nothing;
  insert into public.club_facilities(club_id,facility_key) values(p_club_id,'training_center'),(p_club_id,'scouting_office'),(p_club_id,'medical_department'),(p_club_id,'stadium') on conflict do nothing;
  insert into public.stadium_supporter_state(club_id) values(p_club_id) on conflict do nothing;
  update public.owned_players op set template_id=p.id from public.players p where op.club_id=p_club_id and op.template_id is null and lower(op.display_name)=lower(p.display_name);
  insert into public.player_progress(club_id,player_id,owned,found_at,level,level_xp,condition)
    select p_club_id,op.template_id,true,op.created_at,op.level,op.player_xp,op.energy from public.owned_players op where op.club_id=p_club_id and op.template_id is not null
    on conflict(club_id,player_id) do update set owned=true,found_at=coalesce(player_progress.found_at,excluded.found_at),level=greatest(player_progress.level,excluded.level),updated_at=now();
  insert into public.daily_missions(club_id,mission_date,slot,mission_type,target,reward_coins) values
    (p_club_id,current_date,1,'play_match',1,60),(p_club_id,current_date,2,'train_player',1,45),(p_club_id,current_date,3,'win_match',1,90)
    on conflict(club_id,mission_date,slot) do nothing;
  if not exists(select 1 from public.social_profiles where user_id=v_owner) then
    loop
      v_code=upper(substr(encode(extensions.gen_random_bytes(3),'hex'),1,3)||'-'||substr(encode(extensions.gen_random_bytes(3),'hex'),1,3));
      begin insert into public.social_profiles(user_id,friend_code) values(v_owner,v_code);exit;exception when unique_violation then end;
    end loop;
  end if;
end $$;
revoke all on function public.ensure_club_runtime(uuid) from public,anon,authenticated;

create or replace function public.initialize_club_runtime_trigger()
returns trigger language plpgsql security definer set search_path=public as $$
begin perform public.ensure_club_runtime(new.id);return new;end $$;
drop trigger if exists initialize_club_runtime_after_insert on public.clubs;
create trigger initialize_club_runtime_after_insert after insert on public.clubs for each row execute function public.initialize_club_runtime_trigger();

create or replace function public.link_owned_player_template()
returns trigger language plpgsql security definer set search_path=public as $$
begin
  if new.template_id is null then select id into new.template_id from public.players where lower(display_name)=lower(new.display_name) limit 1;end if;
  return new;
end $$;
drop trigger if exists link_owned_player_template_before_write on public.owned_players;
create trigger link_owned_player_template_before_write before insert or update of display_name,template_id on public.owned_players for each row execute function public.link_owned_player_template();

create or replace function public.initialize_owned_player_progress()
returns trigger language plpgsql security definer set search_path=public as $$
begin
  if new.template_id is not null then
    insert into public.player_progress(club_id,player_id,owned,found_at,level,level_xp,condition)
      values(new.club_id,new.template_id,true,new.created_at,new.level,new.player_xp,new.energy)
      on conflict(club_id,player_id) do update set owned=true,found_at=coalesce(player_progress.found_at,excluded.found_at),updated_at=now();
  end if;return new;
end $$;
drop trigger if exists initialize_owned_player_progress_after_insert on public.owned_players;
create trigger initialize_owned_player_progress_after_insert after insert on public.owned_players for each row execute function public.initialize_owned_player_progress();

do $$ declare c record;begin for c in select id from public.clubs loop perform public.ensure_club_runtime(c.id);end loop;end $$;

create or replace function public.start_training(p_club_id uuid,p_owned_player_id uuid,p_focus text,p_request_id text)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_existing jsonb;v_player public.owned_players;v_facility smallint;v_slots integer;v_active integer;v_cost integer;v_seconds integer;v_xp integer;v_condition integer;v_job public.training_jobs;
begin
  if not public.owns_progression_club(p_club_id) then raise exception 'not_allowed';end if;
  if p_focus not in('finishing','passing','marking','speed','physical','goalkeeper') then raise exception 'invalid_focus';end if;
  select result into v_existing from public.progression_requests where club_id=p_club_id and request_id=p_request_id;if found then return v_existing;end if;
  perform public.ensure_club_runtime(p_club_id);
  select * into v_player from public.owned_players where id=p_owned_player_id and club_id=p_club_id and template_id is not null for update;
  if not found then raise exception 'player_not_owned';end if;if v_player.energy<8 then raise exception 'player_tired';end if;
  select coalesce(level,0) into v_facility from public.club_facilities where club_id=p_club_id and facility_key='training_center';v_facility=coalesce(v_facility,0);
  v_slots=case when v_facility>=4 then 2 else 1 end;select count(*) into v_active from public.training_jobs where club_id=p_club_id and collected_at is null;
  if v_active>=v_slots then raise exception 'training_slots_full';end if;
  v_cost=case when not exists(select 1 from public.training_jobs where club_id=p_club_id) then 0 else 35 end;
  v_seconds=greatest(300,1800-(v_facility*120));v_xp=50+(v_facility*5);v_condition=8;
  if v_cost>0 then perform public.apply_wallet_entry(p_club_id,p_request_id,'training_start',-v_cost,0,0,jsonb_build_object('player_id',p_owned_player_id,'focus',p_focus));end if;
  update public.owned_players set energy=energy-v_condition where id=p_owned_player_id;
  update public.player_progress set condition=greatest(0,condition-v_condition),updated_at=now() where club_id=p_club_id and player_id=v_player.template_id;
  insert into public.training_jobs(club_id,player_id,focus,xp_reward,attribute_gain,coin_cost,condition_cost,completes_at,start_request_id)
    values(p_club_id,v_player.template_id,p_focus,v_xp,1,v_cost,v_condition,now()+make_interval(secs=>v_seconds),p_request_id) returning * into v_job;
  v_existing=jsonb_build_object('ok',true,'job_id',v_job.id,'owned_player_id',p_owned_player_id,'focus',p_focus,'xp',v_xp,'cost',v_cost,'condition_cost',v_condition,'completes_at',v_job.completes_at);
  insert into public.progression_requests values(p_club_id,p_request_id,'start_training',v_existing,now());return v_existing;
end $$;

create or replace function public.collect_training(p_club_id uuid,p_job_id uuid,p_request_id text)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_job public.training_jobs;v_existing jsonb;v_player public.owned_players;v_need integer;v_leveled boolean=false;
begin
  if not public.owns_progression_club(p_club_id) then raise exception 'not_allowed';end if;
  select result into v_existing from public.progression_requests where club_id=p_club_id and request_id=p_request_id;if found then return v_existing;end if;
  select * into v_job from public.training_jobs where id=p_job_id and club_id=p_club_id and collected_at is null for update;
  if not found then raise exception 'training_unavailable';end if;if now()<v_job.completes_at then raise exception 'training_not_ready';end if;
  select * into v_player from public.owned_players where club_id=p_club_id and template_id=v_job.player_id for update;if not found then raise exception 'owned_player_missing';end if;
  v_need=100*v_player.level;v_player.player_xp=v_player.player_xp+v_job.xp_reward;
  if v_player.player_xp>=v_need then v_player.player_xp=v_player.player_xp-v_need;v_player.level=least(50,v_player.level+1);v_player.overall=least(99,v_player.overall+1);v_leveled=true;end if;
  update public.owned_players set player_xp=v_player.player_xp,level=v_player.level,overall=v_player.overall,
    shot=least(99,shot+case when v_job.focus='finishing' then v_job.attribute_gain else 0 end),pass=least(99,pass+case when v_job.focus='passing' then v_job.attribute_gain else 0 end),
    defense=least(99,defense+case when v_job.focus in('marking','goalkeeper') then v_job.attribute_gain else 0 end),pace=least(99,pace+case when v_job.focus='speed' then v_job.attribute_gain else 0 end),
    physical=least(99,physical+case when v_job.focus='physical' then v_job.attribute_gain else 0 end) where id=v_player.id;
  update public.player_progress set level=v_player.level,level_xp=v_player.player_xp,updated_at=now() where club_id=p_club_id and player_id=v_job.player_id;
  update public.training_jobs set collected_at=now(),collect_request_id=p_request_id where id=p_job_id;
  update public.daily_missions set progress=least(target,progress+1) where club_id=p_club_id and mission_date=current_date and mission_type='train_player' and claimed_at is null;
  perform public.grant_club_xp_internal(p_club_id,20);
  v_existing=jsonb_build_object('ok',true,'owned_player_id',v_player.id,'player_id',v_job.player_id,'xp',v_job.xp_reward,'level',v_player.level,'level_xp',v_player.player_xp,'leveled',v_leveled,'focus',v_job.focus);
  insert into public.progression_requests values(p_club_id,p_request_id,'collect_training',v_existing,now());return v_existing;
end $$;

create or replace function public.refresh_market(p_club_id uuid)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_key text;v_start timestamptz;v_rotation public.market_rotations;v_result jsonb;
begin
  if not public.owns_progression_club(p_club_id) then raise exception 'not_allowed';end if;perform public.ensure_club_runtime(p_club_id);
  v_start=date_trunc('hour',now())-(extract(hour from now())::integer%6)*interval '1 hour';v_key=to_char(v_start,'YYYYMMDDHH24');
  insert into public.market_rotations(club_id,rotation_key,opens_at,expires_at) values(p_club_id,v_key,v_start,v_start+interval '6 hours') on conflict(club_id,rotation_key) do nothing;
  select * into v_rotation from public.market_rotations where club_id=p_club_id and rotation_key=v_key;
  if not exists(select 1 from public.market_offers where rotation_id=v_rotation.id) then
    insert into public.market_offers(rotation_id,club_id,player_id,server_price)
      select v_rotation.id,p_club_id,p.id,round(80+p.overall*4+case p.rarity when 'Lenda' then 900 when 'Craque' then 500 when 'Destaque' then 260 when 'Promessa' then 120 else 0 end)::integer
      from public.players p where p.active and not exists(select 1 from public.owned_players op where op.club_id=p_club_id and op.template_id=p.id)
      order by md5(p.id::text||p_club_id::text||v_key) limit 3;
  end if;
  select jsonb_build_object('rotation_id',v_rotation.id,'expires_at',v_rotation.expires_at,'offers',coalesce(jsonb_agg(jsonb_build_object('offer_id',o.id,'player_id',p.id,'name',p.display_name,'position',p.position,'rarity',p.rarity,'overall',p.overall,'potential',p.potential,'price',o.server_price,'purchased',o.purchased_at is not null) order by p.overall desc),'[]'::jsonb)) into v_result
    from public.market_offers o join public.players p on p.id=o.player_id where o.rotation_id=v_rotation.id;
  return v_result;
end $$;

create or replace function public.open_scouting_session(p_club_id uuid)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_key text;v_session public.scouting_sessions;v_bad smallint;v_result jsonb;
begin
  if not public.owns_progression_club(p_club_id) then raise exception 'not_allowed';end if;perform public.ensure_club_runtime(p_club_id);
  v_key=to_char(current_date,'YYYYMMDD');insert into public.scouting_state(club_id) values(p_club_id) on conflict do nothing;select bad_luck_cycles into v_bad from public.scouting_state where club_id=p_club_id;
  insert into public.scouting_sessions(club_id,rotation_key,guaranteed_promise,expires_at) values(p_club_id,v_key,v_bad>=2,date_trunc('day',now())+interval '1 day') on conflict(club_id,rotation_key) do nothing;
  select * into v_session from public.scouting_sessions where club_id=p_club_id and rotation_key=v_key;
  if not exists(select 1 from public.scouting_candidates where session_id=v_session.id) then
    insert into public.scouting_candidates(session_id,slot,player_id,visible_rarity,visible_overall,visible_potential,server_fee)
      select v_session.id,row_number() over()::smallint,p.id,p.rarity,p.overall,p.potential,round(55+p.overall*3+case p.rarity when 'Lenda' then 700 when 'Craque' then 400 when 'Destaque' then 210 when 'Promessa' then 90 else 0 end)::integer
      from public.players p where p.active and not exists(select 1 from public.owned_players op where op.club_id=p_club_id and op.template_id=p.id)
      order by case when v_session.guaranteed_promise and p.rarity in('Promessa','Destaque','Craque','Lenda') then 0 else 1 end,md5(p.id::text||p_club_id::text||v_key) limit 3;
  end if;
  select jsonb_build_object('session_id',v_session.id,'expires_at',v_session.expires_at,'guaranteed_promise',v_session.guaranteed_promise,'chosen_player_id',v_session.chosen_player_id,'candidates',coalesce(jsonb_agg(jsonb_build_object('player_id',p.id,'name',p.display_name,'position',p.position,'rarity',c.visible_rarity,'overall',c.visible_overall,'potential',c.visible_potential,'fee',c.server_fee) order by c.slot),'[]'::jsonb)) into v_result
    from public.scouting_candidates c join public.players p on p.id=c.player_id where c.session_id=v_session.id;
  return v_result;
end $$;

create or replace function public.claim_collection_milestone(p_club_id uuid,p_count integer,p_request_id text)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_found integer;v_coins integer;v_tokens integer;v_existing jsonb;
begin
  if not public.owns_progression_club(p_club_id) then raise exception 'not_allowed';end if;if p_count not in(5,10,20,40) then raise exception 'invalid_milestone';end if;
  select result into v_existing from public.progression_requests where club_id=p_club_id and request_id=p_request_id;if found then return v_existing;end if;
  select count(*) into v_found from public.player_progress where club_id=p_club_id and found_at is not null;if v_found<p_count then raise exception 'milestone_locked';end if;
  insert into public.collection_milestone_claims(club_id,milestone_count,request_id) values(p_club_id,p_count,p_request_id) on conflict(club_id,milestone_count) do nothing;if not found then raise exception 'milestone_claimed';end if;
  v_coins=case p_count when 5 then 80 when 10 then 160 when 20 then 320 else 700 end;v_tokens=case when p_count>=20 then 1 else 0 end;
  perform public.apply_wallet_entry(p_club_id,p_request_id,'collection_milestone',v_coins,v_tokens,0,jsonb_build_object('count',p_count));
  v_existing=jsonb_build_object('ok',true,'count',p_count,'coins',v_coins,'season_tokens',v_tokens);insert into public.progression_requests values(p_club_id,p_request_id,'claim_collection_milestone',v_existing,now());return v_existing;
end $$;

create or replace function public.reward_completed_match_club(p_match_id uuid,p_club_id uuid,p_result text,p_is_home boolean)
returns void language plpgsql security definer set search_path=public as $$
declare v_request text;v_coins integer;v_xp integer;v_support public.stadium_supporter_state;v_level smallint;v_capacity integer;v_gain integer;v_attendance integer;v_income integer;
begin
  v_request='match:'||p_match_id::text||':'||p_club_id::text;if exists(select 1 from public.progression_requests where club_id=p_club_id and request_id=v_request) then return;end if;
  v_coins=case p_result when 'win' then 70 when 'draw' then 50 else 35 end;v_xp=case p_result when 'win' then 60 when 'draw' then 45 else 35 end;
  perform public.apply_server_wallet_entry(p_club_id,v_request,'match_reward',v_coins,0,0,jsonb_build_object('match_id',p_match_id,'result',p_result));perform public.grant_club_xp_internal(p_club_id,v_xp);
  update public.daily_missions set progress=least(target,progress+1) where club_id=p_club_id and mission_date=current_date and mission_type='play_match' and claimed_at is null;
  if p_result='win' then update public.daily_missions set progress=least(target,progress+1) where club_id=p_club_id and mission_date=current_date and mission_type='win_match' and claimed_at is null;end if;
  update public.owned_players set shared_matches=shared_matches+1 where club_id=p_club_id and is_starter; -- energia e contrato ja sao debitados uma vez pelo motor da partida
  insert into public.stadium_supporter_state(club_id) values(p_club_id) on conflict do nothing;select * into v_support from public.stadium_supporter_state where club_id=p_club_id for update;
  select coalesce(level,0) into v_level from public.club_facilities where club_id=p_club_id and facility_key='stadium';v_level=coalesce(v_level,0);v_capacity=(array[500,1500,3000,6000,10000,18000])[v_level+1];v_gain=case p_result when 'win' then 35 when 'draw' then 18 else 8 end;
  v_attendance=case when p_is_home then least(v_capacity,round(280+(v_support.supporters+v_gain)*.82)::integer) else 0 end;v_income=case when p_is_home then greatest(15,round(v_attendance*(.025+v_level*.002))::integer) else 0 end;
  insert into public.stadium_match_claims(club_id,match_id,request_id,result_snapshot,income,attendance) values(p_club_id,p_match_id,v_request,p_result,v_income,v_attendance) on conflict(club_id,match_id) do nothing;
  update public.stadium_supporter_state set supporters=supporters+v_gain,reputation=reputation+case p_result when 'win' then 3 when 'draw' then 1 else 0 end,last_attendance=v_attendance,total_home_income=total_home_income+v_income,updated_at=now() where club_id=p_club_id;
  if v_income>0 then perform public.apply_server_wallet_entry(p_club_id,v_request,'home_match_income',v_income,0,0,jsonb_build_object('match_id',p_match_id,'attendance',v_attendance));end if;
  insert into public.progression_requests values(p_club_id,v_request,'match_reward',jsonb_build_object('ok',true,'coins',v_coins+v_income,'xp',v_xp,'result',p_result,'attendance',v_attendance),now());
end $$;
revoke all on function public.reward_completed_match_club(uuid,uuid,text,boolean) from public,anon,authenticated;

create or replace function public.reward_completed_season_match()
returns trigger language plpgsql security definer set search_path=public as $$
declare v_home text;v_away text;
begin
  if new.status<>'completed' or old.status='completed' then return new;end if;
  v_home=case when new.home_goals=new.away_goals then 'draw' when new.home_goals>new.away_goals then 'win' else 'loss' end;v_away=case v_home when 'draw' then 'draw' when 'win' then 'loss' else 'win' end;
  perform public.reward_completed_match_club(new.id,new.home_club_id,v_home,true);perform public.reward_completed_match_club(new.id,new.away_club_id,v_away,false);return new;
end $$;
drop trigger if exists reward_completed_season_match_after_update on public.season_matches;
create trigger reward_completed_season_match_after_update after update of status on public.season_matches for each row execute function public.reward_completed_season_match();

create or replace function public.get_my_game_snapshot()
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_club public.clubs;v_result jsonb;
begin
  select * into v_club from public.clubs where owner_id=auth.uid();if not found then return jsonb_build_object('club',null);end if;perform public.ensure_club_runtime(v_club.id);
  select jsonb_build_object(
    'server_time',now(),'club',to_jsonb(v_club),'progress',(select to_jsonb(x) from public.club_progress x where x.club_id=v_club.id),
    'wallet',(select to_jsonb(x) from public.club_wallets x where x.club_id=v_club.id),
    'players',(select coalesce(jsonb_agg(to_jsonb(op)||jsonb_build_object('template',to_jsonb(p)) order by op.is_starter desc,op.overall desc),'[]'::jsonb) from public.owned_players op left join public.players p on p.id=op.template_id where op.club_id=v_club.id),
    'training_jobs',(select coalesce(jsonb_agg(to_jsonb(j) order by j.started_at desc),'[]'::jsonb) from public.training_jobs j where j.club_id=v_club.id and j.collected_at is null),
    'daily_missions',(select coalesce(jsonb_agg(to_jsonb(m) order by m.slot),'[]'::jsonb) from public.daily_missions m where m.club_id=v_club.id and m.mission_date=current_date),
    'facilities',(select coalesce(jsonb_agg(to_jsonb(f) order by f.facility_key),'[]'::jsonb) from public.club_facilities f where f.club_id=v_club.id),
    'facility_definitions',(select coalesce(jsonb_agg(to_jsonb(d) order by d.facility_key,d.level),'[]'::jsonb) from public.facility_definitions d),
    'construction',(select to_jsonb(j) from public.facility_upgrade_jobs j where j.club_id=v_club.id and j.collected_at is null and j.canceled_at is null limit 1),
    'supporters',(select to_jsonb(s) from public.stadium_supporter_state s where s.club_id=v_club.id),
    'friend_code',(select friend_code from public.social_profiles where user_id=auth.uid())
  ) into v_result;return v_result;
end $$;

create or replace function public.get_my_social_hub()
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_code text;v_result jsonb;
begin
  v_code=public.ensure_social_profile();
  perform public.touch_social_presence(true);
  select jsonb_build_object(
    'friend_code',v_code,
    'settings',(select jsonb_build_object('allow_friend_requests',allow_friend_requests,'allow_challenges',allow_challenges) from public.social_profiles where user_id=auth.uid()),
    'friends',(select coalesce(jsonb_agg(jsonb_build_object(
      'friendship_id',f.id,'user_id',p.id,'nick',p.nick,'club_name',c.name,'division',c.division,'rating',c.rating,
      'status',f.status,'incoming',f.requester_id<>auth.uid(),'presence',case when pr.is_online then 'online' when now()-pr.last_seen_at<interval '2 hours' then 'recent' when now()-pr.last_seen_at<interval '1 day' then 'today' else 'away' end
    ) order by case f.status when 'pending' then 0 when 'accepted' then 1 else 2 end,f.updated_at desc),'[]'::jsonb)
      from public.friendships f join public.profiles p on p.id=case when f.user_low=auth.uid() then f.user_high else f.user_low end
      left join public.clubs c on c.owner_id=p.id left join public.player_presence pr on pr.user_id=p.id where auth.uid() in(f.user_low,f.user_high)),
    'challenges',(select coalesce(jsonb_agg(jsonb_build_object(
      'id',ch.id,'friend_user_id',p.id,'nick',p.nick,'club_name',c.name,'status',ch.status,'incoming',ch.away_user_id=auth.uid(),
      'my_tactic',case when ch.home_user_id=auth.uid() then ch.home_tactic else ch.away_tactic end,
      'opponent_tactic',case when ch.status='resolved' then case when ch.home_user_id=auth.uid() then ch.away_tactic else ch.home_tactic end else null end,
      'my_message',case when ch.home_user_id=auth.uid() then ch.home_message else ch.away_message end,
      'home_goals',ch.home_goals,'away_goals',ch.away_goals,'am_home',ch.home_user_id=auth.uid(),'created_at',ch.created_at,'expires_at',ch.expires_at
    ) order by ch.created_at desc),'[]'::jsonb)
      from public.friend_challenges ch join public.profiles p on p.id=case when ch.home_user_id=auth.uid() then ch.away_user_id else ch.home_user_id end
      left join public.clubs c on c.owner_id=p.id where auth.uid() in(ch.home_user_id,ch.away_user_id)),
    'blocked_count',(select count(*) from public.player_blocks where blocker_id=auth.uid()),
    'pending_reports',(select count(*) from public.name_reports where reporter_id=auth.uid() and status in('queued','reviewing'))
  ) into v_result;
  return v_result;
end $$;

revoke all on function public.get_my_social_hub() from public,anon;
grant execute on function public.get_my_social_hub() to authenticated;
comment on function public.get_my_social_hub() is 'Central social privada do usuario; nao expoe chat livre nem presenca exata.';
revoke all on function public.start_training(uuid,uuid,text,text),public.refresh_market(uuid),public.open_scouting_session(uuid),public.claim_collection_milestone(uuid,integer,text),public.get_my_game_snapshot() from public,anon;
grant execute on function public.start_training(uuid,uuid,text,text),public.refresh_market(uuid),public.open_scouting_session(uuid),public.claim_collection_milestone(uuid,integer,text),public.get_my_game_snapshot() to authenticated;

comment on function public.get_my_game_snapshot() is 'Snapshot unico do proprio clube para hidratar os modulos sem confiar em valores do cliente.';
comment on function public.reward_completed_match_club(uuid,uuid,text,boolean) is 'Premio atomico e idempotente executado somente pelo gatilho de partida concluida.';

-- ============================================================================
-- 16 / 17 — 16-campeonato-fechamento.sql
-- ============================================================================

-- Copa Pro - fechamento do campeonato online e intervalo assíncrono
-- Execute depois de 15-integracao-produto.sql.
-- Garante escalação oficial, evita partidas travadas e mantém decisões no servidor.

create extension if not exists pgcrypto;

alter table public.season_matches add column if not exists halftime_at timestamptz;
alter table public.season_matches add column if not exists halftime_auto_resolved boolean not null default false;

create or replace function public.ensure_match_lineup(p_club_id uuid)
returns uuid language plpgsql security definer set search_path=public as $$
declare
  v_lineup public.club_lineups;
  v_slots jsonb;
  v_slot jsonb;
  v_required text;
  v_player uuid;
  v_used uuid[]:='{}'::uuid[];
  v_count integer;
begin
  if not exists(select 1 from public.clubs where id=p_club_id) then raise exception 'club_missing';end if;
  select * into v_lineup from public.club_lineups where club_id=p_club_id and is_active for update;
  if found then
    select count(*) into v_count from public.lineup_slots s join public.owned_players p on p.id=s.player_id
      where s.lineup_id=v_lineup.id and p.club_id=p_club_id and p.energy>0 and p.contract_matches>0;
    if v_count=11 then return v_lineup.id;end if;
  else
    insert into public.club_lineups(club_id,formation_id,tactic_id) values(p_club_id,'4-3-3','Equilibrada') returning * into v_lineup;
  end if;

  select slots into v_slots from public.formations where id='4-3-3' and active;
  if v_slots is null then raise exception 'default_formation_missing';end if;
  delete from public.lineup_slots where lineup_id=v_lineup.id;

  for v_slot in select value from jsonb_array_elements(v_slots) loop
    v_required=v_slot->>'position';
    select p.id into v_player from public.owned_players p
      where p.club_id=p_club_id and p.energy>0 and p.contract_matches>0
        and not(p.id=any(v_used))
        and (v_required<>'GOL' or p.position='GOL' or v_required=any(p.alternative_positions))
      order by
        case when p.position=v_required then 0 when v_required=any(p.alternative_positions) then 1 when p.position='GOL' then 4 else 2 end,
        p.overall desc,p.energy desc,p.id
      limit 1;
    if v_player is null then raise exception 'lineup_needs_available_roster';end if;
    insert into public.lineup_slots(lineup_id,slot_id,player_id) values(v_lineup.id,v_slot->>'id',v_player);
    v_used=array_append(v_used,v_player);
  end loop;

  update public.club_lineups set formation_id='4-3-3',tactic_id=case when exists(select 1 from public.tactics where id=v_lineup.tactic_id and active) then v_lineup.tactic_id else 'Equilibrada' end,
    captain_id=(select p.id from public.owned_players p where p.id=any(v_used) order by p.leadership desc,p.overall desc limit 1),
    free_kick_id=(select p.id from public.owned_players p where p.id=any(v_used) order by p.pass+p.shot desc,p.overall desc limit 1),
    penalty_id=(select p.id from public.owned_players p where p.id=any(v_used) order by p.shot desc,p.overall desc limit 1),
    revision=revision+1,updated_at=now() where id=v_lineup.id returning * into v_lineup;
  update public.owned_players set is_starter=(id=any(v_used)) where club_id=p_club_id;
  return v_lineup.id;
end $$;
revoke all on function public.ensure_match_lineup(uuid) from public,anon,authenticated;

create or replace function public.ensure_prepared_club_lineup()
returns trigger language plpgsql security definer set search_path=public as $$
begin perform public.ensure_match_lineup(new.club_id);return new;end $$;
drop trigger if exists ensure_lineup_before_match_preparation on public.season_match_preparations;
create trigger ensure_lineup_before_match_preparation before insert or update on public.season_match_preparations
for each row execute function public.ensure_prepared_club_lineup();

create or replace function public.stamp_match_halftime()
returns trigger language plpgsql security definer set search_path=public as $$
begin
  if new.status='halftime' and old.status is distinct from 'halftime' then new.halftime_at=now();end if;
  return new;
end $$;
drop trigger if exists stamp_match_halftime_before_update on public.season_matches;
create trigger stamp_match_halftime_before_update before update of status on public.season_matches
for each row execute function public.stamp_match_halftime();

update public.season_matches set halftime_at=coalesce(halftime_at,resolved_at,scheduled_at,created_at)
where status='halftime' and halftime_at is null;

create or replace function public.resolve_expired_halftime(p_match_id uuid)
returns public.season_matches language plpgsql security definer set search_path=public as $$
declare v_match public.season_matches;v_club uuid;
begin
  if auth.uid() is null then raise exception 'not_authenticated';end if;
  select id into v_club from public.clubs where owner_id=auth.uid();
  select * into v_match from public.season_matches where id=p_match_id for update;
  if v_match.id is null or v_club not in(v_match.home_club_id,v_match.away_club_id) then raise exception 'match_not_found';end if;
  if v_match.status<>'halftime' then return v_match;end if;
  if now()<coalesce(v_match.halftime_at,now())+interval '24 hours' then return v_match;end if;

  insert into public.match_halftime_decisions(match_id,club_id,request_id,mentality,tactic)
  values(v_match.id,v_match.home_club_id,gen_random_uuid(),'balance',coalesce(v_match.home_tactic,'Equilibrada')) on conflict(match_id,club_id) do nothing;
  insert into public.match_halftime_decisions(match_id,club_id,request_id,mentality,tactic)
  values(v_match.id,v_match.away_club_id,gen_random_uuid(),'balance',coalesce(v_match.away_tactic,'Equilibrada')) on conflict(match_id,club_id) do nothing;
  update public.season_matches set halftime_auto_resolved=true where id=v_match.id;
  return public.simulate_match_phase(v_match.id,2);
end $$;
revoke all on function public.resolve_expired_halftime(uuid) from public,anon;
grant execute on function public.resolve_expired_halftime(uuid) to authenticated;

do $$ declare c record;begin
  for c in select club.id from public.clubs club where (select count(*) from public.owned_players p where p.club_id=club.id and p.energy>0 and p.contract_matches>0)>=11 loop
    perform public.ensure_match_lineup(c.id);
  end loop;
end $$;

comment on function public.resolve_expired_halftime(uuid) is 'Evita partida travada: depois de 24h o treinador automatico escolhe equilibrio apenas para decisoes ausentes.';

-- ============================================================================
-- 17 / 17 — 17-recuperacao-conta.sql
-- ============================================================================

-- Copa Pro - recuperação de conta por código de uso único
-- Execute depois de 16-campeonato-fechamento.sql.
-- Não usa e-mail real e nunca devolve senhas ou hashes ao cliente.

create extension if not exists pgcrypto with schema extensions;

create table if not exists public.account_recovery_codes(
  user_id uuid primary key references auth.users(id) on delete cascade,
  code_hash text not null,
  created_at timestamptz not null default now(),
  used_at timestamptz
);

create table if not exists public.account_recovery_attempts(
  id bigint generated always as identity primary key,
  nick_hash text not null,
  attempted_at timestamptz not null default now()
);
create index if not exists account_recovery_attempts_recent on public.account_recovery_attempts(nick_hash,attempted_at desc);

create or replace function public.new_recovery_code()
returns text language sql volatile set search_path=public as $$
  select upper(substr(v,1,4)||'-'||substr(v,5,4)||'-'||substr(v,9,4)||'-'||substr(v,13,4))
  from (select encode(extensions.gen_random_bytes(8),'hex') v) x
$$;
revoke all on function public.new_recovery_code() from public,anon,authenticated;

create or replace function public.register_with_recovery(p_nick text,p_pass text)
returns text language plpgsql security definer set search_path=public,auth,extensions as $$
declare v_clean text:=regexp_replace(lower(p_nick),'[^a-z0-9_]','','g');v_user uuid;v_code text;
begin
  if length(v_clean)<3 or length(v_clean)>16 then raise exception 'nick_invalido';end if;
  if v_clean ~ '(^|_)(admin|moderador|moderacao|suporte|oficial|copapro|copa_pro)($|_)' then raise exception 'nick_bloqueado';end if;
  if length(coalesce(p_pass,''))<8 then raise exception 'senha_curta';end if;
  perform public.register(p_nick,p_pass);
  select id into v_user from auth.users where email=v_clean||'@copakyan.app';
  if v_user is null then raise exception 'registration_failed';end if;
  v_code=public.new_recovery_code();
  insert into public.account_recovery_codes(user_id,code_hash) values(v_user,encode(extensions.digest(v_code,'sha256'),'hex'))
  on conflict(user_id) do update set code_hash=excluded.code_hash,created_at=now(),used_at=null;
  return v_code;
end $$;

create or replace function public.reset_password_with_recovery(p_nick text,p_code text,p_new_pass text)
returns text language plpgsql security definer set search_path=public,auth,extensions as $$
declare v_clean text:=regexp_replace(lower(p_nick),'[^a-z0-9_]','','g');v_normalized text:=upper(trim(p_code));v_nick_hash text;v_user uuid;v_new_code text;
begin
  if length(coalesce(p_new_pass,''))<8 then raise exception 'senha_curta';end if;
  v_nick_hash=encode(extensions.digest(v_clean,'sha256'),'hex');
  delete from public.account_recovery_attempts where attempted_at<now()-interval '1 day';
  if (select count(*) from public.account_recovery_attempts where nick_hash=v_nick_hash and attempted_at>now()-interval '15 minutes')>=30 then raise exception 'recovery_rate_limited';end if;
  insert into public.account_recovery_attempts(nick_hash) values(v_nick_hash);
  select r.user_id into v_user from public.account_recovery_codes r join auth.users u on u.id=r.user_id
    where u.email=v_clean||'@copakyan.app' and r.used_at is null and r.code_hash=encode(extensions.digest(v_normalized,'sha256'),'hex') for update of r;
  if v_user is null then raise exception 'recovery_invalid';end if;
  update auth.users set encrypted_password=extensions.crypt(p_new_pass,extensions.gen_salt('bf')),updated_at=now(),recovery_token='' where id=v_user;
  update public.account_recovery_codes set used_at=now() where user_id=v_user;
  v_new_code=public.new_recovery_code();
  update public.account_recovery_codes set code_hash=encode(extensions.digest(v_new_code,'sha256'),'hex'),created_at=now(),used_at=null where user_id=v_user;
  return v_new_code;
end $$;

create or replace function public.rotate_my_recovery_code()
returns text language plpgsql security definer set search_path=public,auth,extensions as $$
declare v_code text;
begin
  if auth.uid() is null then raise exception 'not_authenticated';end if;
  v_code=public.new_recovery_code();
  insert into public.account_recovery_codes(user_id,code_hash) values(auth.uid(),encode(extensions.digest(v_code,'sha256'),'hex'))
  on conflict(user_id) do update set code_hash=excluded.code_hash,created_at=now(),used_at=null;
  return v_code;
end $$;

alter table public.account_recovery_codes enable row level security;
alter table public.account_recovery_attempts enable row level security;
revoke all on public.account_recovery_codes,public.account_recovery_attempts from public,anon,authenticated;
revoke all on function public.register_with_recovery(text,text),public.reset_password_with_recovery(text,text,text),public.rotate_my_recovery_code() from public;
-- O cadastro público sempre passa pelo fluxo seguro, que entrega o código de recuperação.
revoke execute on function public.register(text,text) from anon,authenticated;
grant execute on function public.register_with_recovery(text,text),public.reset_password_with_recovery(text,text,text) to anon,authenticated;
grant execute on function public.rotate_my_recovery_code() to authenticated;

comment on function public.reset_password_with_recovery(text,text,text) is 'Troca a senha com código secreto de uso único e devolve um novo código; erro não revela se o nick existe.';

-- ============================================================================
-- FIM DO PACOTE
-- ============================================================================
select 'COPA_PRO_CAMADAS_07_A_17_APLICADAS' as status;
