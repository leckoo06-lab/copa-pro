-- ============================================================
-- COPA PRÓ v2.2 — campeonato online compartilhado
-- Execute depois dos scripts 04 e 05.
-- Todos os clubes entram na mesma temporada e enfrentam cada adversário uma vez.
-- IMPORTANTE (Supabase SQL Editor): execute este arquivo inteiro.
-- Executar somente uma linha "create or replace function ..." causa o erro
-- 42P13 "no language specified", porque o restante do bloco fica de fora.
-- Cole todo o arquivo, use Ctrl+A e somente então clique em Run.
-- ============================================================

create table if not exists public.seasons (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  status text not null default 'active' check (status in ('active','finished')),
  starts_at timestamptz not null default now(),
  ends_at timestamptz not null default (now() + interval '28 days'),
  created_at timestamptz not null default now()
);

create unique index if not exists one_active_season_idx
  on public.seasons(status) where status='active';

create table if not exists public.season_entries (
  season_id uuid not null references public.seasons(id) on delete cascade,
  club_id uuid not null references public.clubs(id) on delete cascade,
  played int not null default 0 check (played >= 0),
  wins int not null default 0 check (wins >= 0),
  draws int not null default 0 check (draws >= 0),
  losses int not null default 0 check (losses >= 0),
  goals_for int not null default 0 check (goals_for >= 0),
  goals_against int not null default 0 check (goals_against >= 0),
  points int not null default 0 check (points >= 0),
  joined_at timestamptz not null default now(),
  primary key (season_id,club_id)
);

create table if not exists public.season_matches (
  id uuid primary key default gen_random_uuid(),
  season_id uuid not null references public.seasons(id) on delete cascade,
  round_no int not null default 1,
  home_club_id uuid not null references public.clubs(id) on delete cascade,
  away_club_id uuid not null references public.clubs(id) on delete cascade,
  scheduled_at timestamptz not null default now(),
  status text not null default 'scheduled' check (status in ('scheduled','waiting','completed')),
  home_ready boolean not null default false,
  away_ready boolean not null default false,
  home_tactic text,
  away_tactic text,
  home_message text,
  away_message text,
  home_goals int,
  away_goals int,
  resolved_at timestamptz,
  created_at timestamptz not null default now(),
  check (home_club_id <> away_club_id),
  check (home_tactic is null or home_tactic in ('Defensiva','Equilibrada','Ofensiva')),
  check (away_tactic is null or away_tactic in ('Defensiva','Equilibrada','Ofensiva')),
  check (home_message is null or home_message in ('good_luck','lets_play','great_match','well_played')),
  check (away_message is null or away_message in ('good_luck','lets_play','great_match','well_played'))
);

-- Preparação fica separada para o rival não descobrir a tática antes da resolução.
create table if not exists public.season_match_preparations (
  match_id uuid not null references public.season_matches(id) on delete cascade,
  club_id uuid not null references public.clubs(id) on delete cascade,
  tactic text not null check (tactic in ('Defensiva','Equilibrada','Ofensiva')),
  message text not null check (message in ('good_luck','lets_play','great_match','well_played')),
  prepared_at timestamptz not null default now(),
  primary key(match_id,club_id)
);

create unique index if not exists season_match_pair_idx on public.season_matches(
  season_id,
  least(home_club_id::text,away_club_id::text),
  greatest(home_club_id::text,away_club_id::text)
);
create index if not exists season_matches_schedule_idx on public.season_matches(season_id,status,scheduled_at);
create index if not exists season_entries_points_idx on public.season_entries(season_id,points desc);

alter table public.seasons enable row level security;
alter table public.season_entries enable row level security;
alter table public.season_matches enable row level security;
alter table public.season_match_preparations enable row level security;

revoke all on public.seasons,public.season_entries,public.season_matches,public.season_match_preparations from anon,authenticated;
grant select on public.seasons,public.season_entries,public.season_matches to authenticated;
grant select on public.season_match_preparations to authenticated;

drop policy if exists "read seasons" on public.seasons;
create policy "read seasons" on public.seasons for select to authenticated using (true);
drop policy if exists "read season entries" on public.season_entries;
create policy "read season entries" on public.season_entries for select to authenticated using (true);
drop policy if exists "read season matches" on public.season_matches;
create policy "read season matches" on public.season_matches for select to authenticated using (true);
drop policy if exists "read own match preparation" on public.season_match_preparations;
create policy "read own match preparation" on public.season_match_preparations for select to authenticated
using (exists(select 1 from public.clubs c where c.id=club_id and c.owner_id=auth.uid()));

-- Inscreve um clube e cria exatamente um confronto contra cada clube já inscrito.
create or replace function public.enroll_club_in_shared_season(p_club_id uuid)
returns uuid
language plpgsql
security definer
set search_path=public
as $$
declare
  sid uuid;
  base_round int;
begin
  if not exists(select 1 from public.clubs where id=p_club_id) then raise exception 'club_missing'; end if;
  update public.seasons set status='finished' where status='active' and ends_at<=now();
  select id into sid from public.seasons where status='active' and ends_at>now() order by created_at desc limit 1;
  if sid is null then
    begin
      insert into public.seasons(name,status,starts_at,ends_at)
      values('Temporada de Estreia','active',now(),now()+interval '28 days') returning id into sid;
    exception when unique_violation then
      select id into sid from public.seasons where status='active' order by created_at desc limit 1;
    end;
  end if;

  insert into public.season_entries(season_id,club_id) values(sid,p_club_id)
  on conflict(season_id,club_id) do nothing;

  select coalesce(max(round_no),0) into base_round from public.season_matches where season_id=sid;
  insert into public.season_matches(season_id,round_no,home_club_id,away_club_id,scheduled_at)
  select sid,
         base_round + row_number() over(order by e.joined_at,e.club_id),
         case when p_club_id::text < e.club_id::text then p_club_id else e.club_id end,
         case when p_club_id::text < e.club_id::text then e.club_id else p_club_id end,
         now() + (row_number() over(order by e.joined_at,e.club_id)-1) * interval '1 day'
    from public.season_entries e
   where e.season_id=sid and e.club_id<>p_club_id
     and not exists(
       select 1 from public.season_matches m
        where m.season_id=sid
          and least(m.home_club_id::text,m.away_club_id::text)=least(p_club_id::text,e.club_id::text)
          and greatest(m.home_club_id::text,m.away_club_id::text)=greatest(p_club_id::text,e.club_id::text)
     )
  on conflict do nothing;
  return sid;
end;
$$;

-- Todo clube novo entra automaticamente.
create or replace function public.auto_enroll_new_club()
returns trigger language plpgsql security definer set search_path=public as $$
begin
  perform public.enroll_club_in_shared_season(new.id);
  return new;
end;
$$;
drop trigger if exists on_club_created_join_season on public.clubs;
create trigger on_club_created_join_season after insert on public.clubs
for each row execute function public.auto_enroll_new_club();

-- Reforço chamado pelo app para clubes que já existiam antes desta migração.
create or replace function public.join_shared_championship()
returns uuid language plpgsql security definer set search_path=public as $$
declare cid uuid;
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  select id into cid from public.clubs where owner_id=auth.uid();
  if cid is null then raise exception 'club_missing'; end if;
  return public.enroll_club_in_shared_season(cid);
end;
$$;

-- Cada lado prepara sua tática em seu horário. Quando os dois ficam prontos,
-- o servidor resolve uma única vez e atualiza a classificação.
create or replace function public.ready_for_season_match(
  p_match_id uuid,
  p_tactic text,
  p_message text default 'good_luck'
)
returns public.season_matches
language plpgsql
security definer
set search_path=public
as $$
declare
  cid uuid;
  m public.season_matches;
  hs numeric;
  as_ numeric;
  hb int := 0;
  ab int := 0;
  ht text;
  at text;
  hg int;
  ag int;
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  if p_tactic not in ('Defensiva','Equilibrada','Ofensiva') then raise exception 'invalid_tactic'; end if;
  if p_message not in ('good_luck','lets_play','great_match','well_played') then raise exception 'invalid_message'; end if;
  select id into cid from public.clubs where owner_id=auth.uid();
  select * into m from public.season_matches where id=p_match_id for update;
  if m.id is null or cid not in (m.home_club_id,m.away_club_id) then raise exception 'match_not_found'; end if;
  if m.status='completed' then return m; end if;

  if cid=m.home_club_id then
    insert into public.season_match_preparations(match_id,club_id,tactic,message) values(m.id,cid,p_tactic,p_message)
    on conflict(match_id,club_id) do update set tactic=excluded.tactic,message=excluded.message,prepared_at=now();
    update public.season_matches set home_ready=true,home_message=p_message,status='waiting' where id=m.id;
  else
    insert into public.season_match_preparations(match_id,club_id,tactic,message) values(m.id,cid,p_tactic,p_message)
    on conflict(match_id,club_id) do update set tactic=excluded.tactic,message=excluded.message,prepared_at=now();
    update public.season_matches set away_ready=true,away_message=p_message,status='waiting' where id=m.id;
  end if;
  select * into m from public.season_matches where id=m.id for update;
  if not (m.home_ready and m.away_ready) then return m; end if;

  select coalesce(avg(overall),60) into hs from public.owned_players where club_id=m.home_club_id and is_starter;
  select coalesce(avg(overall),60) into as_ from public.owned_players where club_id=m.away_club_id and is_starter;
  select tactic into ht from public.season_match_preparations where match_id=m.id and club_id=m.home_club_id;
  select tactic into at from public.season_match_preparations where match_id=m.id and club_id=m.away_club_id;
  if (ht='Defensiva' and at='Ofensiva') or (ht='Ofensiva' and at='Equilibrada') or (ht='Equilibrada' and at='Defensiva') then hb:=1; end if;
  if (at='Defensiva' and ht='Ofensiva') or (at='Ofensiva' and ht='Equilibrada') or (at='Equilibrada' and ht='Defensiva') then ab:=1; end if;
  hg:=greatest(0,least(5,floor(random()*3 + (hs-as_)/12 + hb)::int));
  ag:=greatest(0,least(5,floor(random()*3 + (as_-hs)/12 + ab)::int));

  update public.season_matches set status='completed',home_tactic=ht,away_tactic=at,home_goals=hg,away_goals=ag,resolved_at=now() where id=m.id returning * into m;
  update public.season_entries set played=played+1,wins=wins+case when hg>ag then 1 else 0 end,draws=draws+case when hg=ag then 1 else 0 end,
    losses=losses+case when hg<ag then 1 else 0 end,goals_for=goals_for+hg,goals_against=goals_against+ag,
    points=points+case when hg>ag then 3 when hg=ag then 1 else 0 end
    where season_id=m.season_id and club_id=m.home_club_id;
  update public.season_entries set played=played+1,wins=wins+case when ag>hg then 1 else 0 end,draws=draws+case when ag=hg then 1 else 0 end,
    losses=losses+case when ag<hg then 1 else 0 end,goals_for=goals_for+ag,goals_against=goals_against+hg,
    points=points+case when ag>hg then 3 when ag=hg then 1 else 0 end
    where season_id=m.season_id and club_id=m.away_club_id;
  return m;
end;
$$;

create or replace view public.championship_table
with (security_invoker=true)
as
select e.season_id,e.club_id,c.name as club_name,c.short_name,c.primary_color,c.secondary_color,
       c.accent_color,c.crest_shape,c.crest_pattern,c.crest_emblem,p.nick,
       e.played,e.wins,e.draws,e.losses,e.goals_for,e.goals_against,
       e.goals_for-e.goals_against as goal_difference,e.points
  from public.season_entries e
  join public.clubs c on c.id=e.club_id
  join public.profiles p on p.id=c.owner_id;

grant select on public.championship_table to authenticated;
revoke execute on function public.enroll_club_in_shared_season(uuid) from public;
revoke execute on function public.auto_enroll_new_club() from public;
grant execute on function public.join_shared_championship() to authenticated;
grant execute on function public.ready_for_season_match(uuid,text,text) to authenticated;

create or replace function public.send_season_match_message(p_match_id uuid,p_message text)
returns public.season_matches
language plpgsql
security definer
set search_path=public
as $$
declare cid uuid; m public.season_matches;
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  if p_message not in ('good_luck','lets_play','great_match','well_played') then raise exception 'invalid_message'; end if;
  select id into cid from public.clubs where owner_id=auth.uid();
  select * into m from public.season_matches where id=p_match_id for update;
  if m.id is null or cid not in (m.home_club_id,m.away_club_id) then raise exception 'match_not_found'; end if;
  if cid=m.home_club_id then update public.season_matches set home_message=p_message where id=m.id returning * into m;
  else update public.season_matches set away_message=p_message where id=m.id returning * into m;
  end if;
  return m;
end;
$$;

grant execute on function public.send_season_match_message(uuid,text) to authenticated;

-- Inscreve e agenda confrontos de todos os clubes que já existem.
do $$ declare r record; begin
  for r in select id from public.clubs order by created_at loop
    perform public.enroll_club_in_shared_season(r.id);
  end loop;
end $$;

do $$ begin
  alter publication supabase_realtime add table public.season_entries;
exception when duplicate_object then null;
end $$;
do $$ begin
  alter publication supabase_realtime add table public.season_matches;
exception when duplicate_object then null;
end $$;

-- pronto: todos entram na mesma liga e cada par de clubes tem um jogo. ✅
