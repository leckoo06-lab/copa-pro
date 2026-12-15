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
