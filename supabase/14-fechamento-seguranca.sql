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

