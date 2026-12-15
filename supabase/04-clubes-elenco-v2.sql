-- ============================================================
-- COPA PRÓ v2 — Clube, elenco inicial e escalação
-- Execute uma vez no SQL Editor do Supabase depois dos scripts 01–03.
-- Seguro para executar novamente: tabelas, funções e políticas são idempotentes.
-- ============================================================

create extension if not exists pgcrypto;

create table if not exists public.clubs (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null unique references public.profiles(id) on delete cascade,
  name text not null check (char_length(name) between 3 and 24),
  short_name text not null check (short_name ~ '^[A-Z0-9]{2,4}$'),
  primary_color text not null default '#f4c430' check (primary_color ~ '^#[0-9A-Fa-f]{6}$'),
  secondary_color text not null default '#1466a3' check (secondary_color ~ '^#[0-9A-Fa-f]{6}$'),
  level int not null default 1 check (level between 1 and 50),
  xp int not null default 0 check (xp >= 0),
  division text not null default 'Várzea',
  rating int not null default 1000 check (rating >= 0),
  season_games int not null default 0 check (season_games >= 0),
  season_wins int not null default 0 check (season_wins >= 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.owned_players (
  id uuid primary key default gen_random_uuid(),
  club_id uuid not null references public.clubs(id) on delete cascade,
  display_name text not null check (char_length(display_name) between 2 and 24),
  position text not null check (position in ('GOL','ZAG','LE','LD','VOL','MC','MEI','PE','PD','ATA')),
  rarity text not null default 'Comum' check (rarity in ('Comum','Promessa','Destaque','Craque','Lenda')),
  level int not null default 1 check (level >= 1),
  player_xp int not null default 0 check (player_xp >= 0),
  overall int not null check (overall between 40 and 99),
  pace int not null check (pace between 1 and 99),
  shot int not null check (shot between 1 and 99),
  pass int not null check (pass between 1 and 99),
  dribble int not null check (dribble between 1 and 99),
  defense int not null check (defense between 1 and 99),
  physical int not null check (physical between 1 and 99),
  energy int not null default 100 check (energy between 0 and 100),
  morale int not null default 100 check (morale between 0 and 100),
  is_starter boolean not null default false,
  is_locked boolean not null default false,
  created_at timestamptz not null default now()
);

create index if not exists owned_players_club_idx on public.owned_players(club_id);
create index if not exists clubs_rating_idx on public.clubs(rating desc);

alter table public.clubs enable row level security;
alter table public.owned_players enable row level security;

revoke all on public.clubs from anon, authenticated;
revoke all on public.owned_players from anon, authenticated;
grant select on public.clubs to authenticated;
grant select on public.owned_players to authenticated;

drop policy if exists "read clubs" on public.clubs;
create policy "read clubs" on public.clubs for select to authenticated using (true);

drop policy if exists "read own players" on public.owned_players;
create policy "read own players" on public.owned_players for select to authenticated
using (exists (select 1 from public.clubs c where c.id=club_id and c.owner_id=auth.uid()));

create or replace function public.create_club(
  p_name text,
  p_short text,
  p_primary text default '#f4c430',
  p_secondary text default '#1466a3'
)
returns public.clubs
language plpgsql
security definer
set search_path=public
as $$
declare
  me uuid := auth.uid();
  c public.clubs;
begin
  if me is null then raise exception 'not_authenticated'; end if;
  if exists(select 1 from public.clubs where owner_id=me) then raise exception 'club_exists'; end if;
  if char_length(trim(p_name)) not between 3 and 24 then raise exception 'invalid_club_name'; end if;
  p_short := upper(trim(p_short));
  if p_short !~ '^[A-Z0-9]{2,4}$' then raise exception 'invalid_short_name'; end if;
  if p_primary !~ '^#[0-9A-Fa-f]{6}$' or p_secondary !~ '^#[0-9A-Fa-f]{6}$' then raise exception 'invalid_color'; end if;

  insert into public.clubs(owner_id,name,short_name,primary_color,secondary_color)
  values(me,trim(p_name),p_short,p_primary,p_secondary)
  returning * into c;

  insert into public.owned_players
    (club_id,display_name,position,rarity,overall,pace,shot,pass,dribble,defense,physical,is_starter)
  values
    (c.id,'Caio Muralha','GOL','Comum',63,48,45,57,50,66,62,true),
    (c.id,'Davi Rocha','ZAG','Comum',62,59,43,56,52,66,65,true),
    (c.id,'Léo Vidal','ZAG','Comum',61,57,42,58,53,65,62,true),
    (c.id,'Ravi Veloz','LE','Comum',64,70,52,62,65,60,59,true),
    (c.id,'Noah Costa','LD','Comum',63,68,50,61,63,61,60,true),
    (c.id,'Breno Luz','VOL','Comum',62,59,54,64,60,65,64,true),
    (c.id,'Kauã Silva','MC','Promessa',67,68,65,71,70,57,62,true),
    (c.id,'Theo Reis','MC','Comum',64,64,62,68,66,55,60,true),
    (c.id,'Nico Santos','PE','Comum',66,73,67,64,70,41,57,true),
    (c.id,'Gui Falcão','PD','Comum',65,72,66,63,69,42,56,true),
    (c.id,'João Trovão','ATA','Promessa',68,69,73,60,65,38,70,true),
    (c.id,'Iago Lima','GOL','Comum',58,44,40,52,47,62,58,false),
    (c.id,'Enzo Melo','ZAG','Comum',59,55,40,53,50,63,62,false),
    (c.id,'Lucca Dias','ATA','Comum',60,62,65,55,61,35,62,false);

  update public.profiles
     set team=jsonb_build_object('name',c.name,'short',c.short_name,'primary',c.primary_color,'secondary',c.secondary_color)
   where id=me;
  return c;
end;
$$;

create or replace function public.set_lineup(p_player_ids uuid[])
returns void
language plpgsql
security definer
set search_path=public
as $$
declare
  me uuid := auth.uid();
  cid uuid;
  valid_count int;
  keeper_count int;
begin
  if me is null then raise exception 'not_authenticated'; end if;
  select id into cid from public.clubs where owner_id=me for update;
  if cid is null then raise exception 'club_missing'; end if;
  if coalesce(array_length(p_player_ids,1),0) <> 11 then raise exception 'lineup_needs_11'; end if;
  select count(*),count(*) filter(where position='GOL') into valid_count,keeper_count
    from public.owned_players where club_id=cid and id=any(p_player_ids);
  if valid_count <> 11 then raise exception 'invalid_players'; end if;
  if keeper_count < 1 then raise exception 'lineup_needs_keeper'; end if;
  update public.owned_players set is_starter=(id=any(p_player_ids)) where club_id=cid;
end;
$$;

grant execute on function public.create_club(text,text,text,text) to authenticated;
grant execute on function public.set_lineup(uuid[]) to authenticated;

-- Ranking público sem expor owner_id.
create or replace view public.club_ranking
with (security_invoker=true)
as
select c.id,c.name,c.short_name,c.primary_color,c.secondary_color,c.level,c.division,
       c.rating,c.season_games,c.season_wins,p.nick
  from public.clubs c join public.profiles p on p.id=c.owner_id;

grant select on public.club_ranking to authenticated;

-- pronto: novos usuários podem criar o clube e recebem 14 jogadores. ✅
