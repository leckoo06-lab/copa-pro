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
  select l.position::bigint,l.club_id::uuid,l.club_name::text,l.short_name::text,l.nick::text,l.division::text,
         l.played::int,l.wins::int,l.draws::int,l.losses::int,l.goal_difference::int,l.points::int,
         l.rating::int,l.rating_delta::int,l.eligible::boolean,l.placement_remaining::int,l.zone::text,(count(*) over())::bigint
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

