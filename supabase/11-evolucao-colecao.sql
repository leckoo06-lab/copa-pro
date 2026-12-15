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