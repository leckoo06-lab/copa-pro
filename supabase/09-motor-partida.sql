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

