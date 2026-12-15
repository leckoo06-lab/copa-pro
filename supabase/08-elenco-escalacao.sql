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
