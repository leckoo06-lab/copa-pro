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


