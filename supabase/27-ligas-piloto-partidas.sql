-- Depois da camada 26. Piloto opt-in, sem recompensas e sem alterar o legado.
begin;
create table if not exists league_v2.pilot_clubs(club_id uuid primary key references public.clubs(id),enabled boolean not null default true);
create table if not exists league_v2.decisions(
  match_id uuid not null references league_v2.matches(id),slot smallint not null,phase smallint not null check(phase in(1,2)),
  tactic text not null check(tactic in('attack','balance','defend')),primary key(match_id,slot,phase)
);
create table if not exists league_v2.phases(
  match_id uuid not null references league_v2.matches(id),phase smallint not null check(phase in(1,2)),
  home_goals smallint not null,away_goals smallint not null,events jsonb not null,created_at timestamptz not null default now(),primary key(match_id,phase)
);
alter table league_v2.matches add column if not exists home_strength numeric;
alter table league_v2.matches add column if not exists away_strength numeric;
alter table league_v2.matches add column if not exists halftime_at timestamptz;
alter table league_v2.pilot_clubs enable row level security;
alter table league_v2.decisions enable row level security;
alter table league_v2.phases enable row level security;
revoke all on league_v2.pilot_clubs,league_v2.decisions,league_v2.phases from public,anon,authenticated,service_role;

create or replace function league_v2.my_club() returns uuid language plpgsql stable security definer set search_path=pg_catalog,public,league_v2 as $$
declare cid uuid;
begin
  if auth.uid() is null then raise exception 'not_authenticated';end if;
  select id into cid from public.clubs where owner_id=auth.uid();
  if cid is null then raise exception 'club_missing';end if;
  if not exists(select 1 from league_v2.pilot_clubs where club_id=cid and enabled) then raise exception 'pilot_disabled';end if;
  return cid;
end $$;

create or replace function league_v2.advance_match(p_id uuid) returns void language plpgsql security definer set search_path=pg_catalog,public,league_v2 as $$
declare m league_v2.matches;gid uuid;h league_v2.seats;a league_v2.seats;p smallint;ht text;at text;hs numeric;ast numeric;hg integer:=0;ag integer:=0;i integer;ev jsonb:='[]';bonus numeric;cnt integer;
begin
  select group_id into gid from league_v2.matches where id=p_id;if gid is null then raise exception 'match_missing';end if;
  perform 1 from league_v2.groups where id=gid for update;
  select * into m from league_v2.matches where id=p_id for update;if m.status='completed' then return;end if;
  if m.scheduled_at>now() then return;end if;
  select * into h from league_v2.seats where group_id=gid and slot=m.home_slot;
  select * into a from league_v2.seats where group_id=gid and slot=m.away_slot;
  if m.status='scheduled' then
    if h.kind<>'npc' or a.kind<>'npc' then return;end if;
    m:=league_v2.prepare_match(m.id,h.revision,a.revision);
  end if;
  p:=case when m.status='halftime' then 2 else 1 end;
  insert into league_v2.decisions(match_id,slot,phase,tactic)
    select m.id,s.slot,p,(array['attack','balance','defend'])[1+(s.slot+p)%3]
    from league_v2.seats s where s.group_id=gid and s.slot in(m.home_slot,m.away_slot) and s.kind='npc'
    on conflict do nothing;
  if p=2 and m.halftime_at+interval '24 hours'<=now() then
    insert into league_v2.decisions(match_id,slot,phase,tactic) values(m.id,m.home_slot,2,'balance'),(m.id,m.away_slot,2,'balance') on conflict do nothing;
  end if;
  select tactic into ht from league_v2.decisions where match_id=m.id and slot=m.home_slot and phase=p;
  select tactic into at from league_v2.decisions where match_id=m.id and slot=m.away_slot and phase=p;
  if ht is null or at is null then return;end if;
  if exists(select 1 from league_v2.phases where match_id=m.id and phase=p) then return;end if;
  if p=1 then
    if h.kind='npc' then hs:=h.npc_strength;else
      select count(*),avg(overall) into cnt,hs from public.owned_players where club_id=h.club_id and is_starter;
      if cnt<>11 then raise exception 'lineup_needs_eleven';end if;
    end if;
    if a.kind='npc' then ast:=a.npc_strength;else
      select count(*),avg(overall) into cnt,ast from public.owned_players where club_id=a.club_id and is_starter;
      if cnt<>11 then raise exception 'lineup_needs_eleven';end if;
    end if;
    update league_v2.matches set home_strength=hs,away_strength=ast where id=m.id;
  else hs:=m.home_strength;ast:=m.away_strength;end if;
  -- Modelo piloto: forca e vantagem tatica alteram probabilidades, nunca garantem resultado.
  bonus:=case when (ht='attack' and at='balance') or (ht='balance' and at='defend') or (ht='defend' and at='attack') then .035
    when ht=at then 0 else -.035 end;
  for i in 1..8 loop
    if random()<greatest(.03,least(.35,.13+(hs-ast)/250+bonus)) then hg:=hg+1;ev:=ev||jsonb_build_array(jsonb_build_object('minute',(p-1)*45+i*5,'slot',m.home_slot,'kind','goal'));end if;
    if random()<greatest(.03,least(.35,.13+(ast-hs)/250-bonus)) then ag:=ag+1;ev:=ev||jsonb_build_array(jsonb_build_object('minute',(p-1)*45+i*5,'slot',m.away_slot,'kind','goal'));end if;
  end loop;
  insert into league_v2.phases(match_id,phase,home_goals,away_goals,events) values(m.id,p,hg,ag,ev);
  update league_v2.matches set home_goals=coalesce(home_goals,0)+hg,away_goals=coalesce(away_goals,0)+ag,
    status=case when p=1 then 'halftime' else 'completed' end,halftime_at=case when p=1 then now() else halftime_at end where id=m.id;
  if p=2 and not exists(select 1 from league_v2.matches where group_id=gid and status<>'completed') then update league_v2.groups set status='finished' where id=gid;end if;
end $$;

create or replace function public.join_my_npc_league() returns jsonb language plpgsql security definer set search_path=pg_catalog,public,league_v2 as $$
declare cid uuid;member league_v2.memberships;
begin cid:=league_v2.my_club();member:=league_v2.enroll_club(cid);return jsonb_build_object('group_id',member.group_id);end $$;

create or replace function public.submit_npc_league_decision(p_match_id uuid,p_phase smallint,p_tactic text) returns jsonb language plpgsql security definer set search_path=pg_catalog,public,league_v2 as $$
declare cid uuid;gid uuid;m league_v2.matches;sl smallint;hr integer;ar integer;old text;
begin
  cid:=league_v2.my_club();
  if p_phase is null or p_phase not in(1,2) or p_tactic is null or p_tactic not in('attack','balance','defend') then raise exception 'invalid_decision';end if;
  select group_id into gid from league_v2.matches where id=p_match_id;
  if gid is null then raise exception 'match_not_found';end if;
  perform 1 from league_v2.groups where id=gid for update;
  select * into m from league_v2.matches where id=p_match_id for update;
  select slot into sl from league_v2.seats where group_id=gid and club_id=cid and slot in(m.home_slot,m.away_slot);
  if sl is null then raise exception 'match_not_found';end if;
  if m.scheduled_at>now() then raise exception 'match_not_due';end if;
  select tactic into old from league_v2.decisions where match_id=m.id and slot=sl and phase=p_phase;
  if old is not null then
    if old<>p_tactic then raise exception 'decision_locked';end if;
    return jsonb_build_object('ok',true,'status',m.status);
  end if;
  if (p_phase=1 and m.status not in('scheduled','prepared')) or (p_phase=2 and m.status<>'halftime') then raise exception 'invalid_phase';end if;
  if m.status='scheduled' then
    select revision into hr from league_v2.seats where group_id=gid and slot=m.home_slot;
    select revision into ar from league_v2.seats where group_id=gid and slot=m.away_slot;
    perform league_v2.prepare_match(m.id,hr,ar);
  end if;
  insert into league_v2.decisions(match_id,slot,phase,tactic) values(m.id,sl,p_phase,p_tactic);
  perform league_v2.advance_match(m.id);
  return jsonb_build_object('ok',true);
end $$;

create or replace function public.refresh_my_npc_league() returns jsonb language plpgsql security definer set search_path=pg_catalog,public,league_v2 as $$
declare cid uuid;gid uuid;m record;
begin
  cid:=league_v2.my_club();select group_id into gid from league_v2.memberships where club_id=cid;
  if gid is null then raise exception 'league_missing';end if;
  perform 1 from league_v2.groups where id=gid for update;
  for m in select id from league_v2.matches where group_id=gid and scheduled_at<=now() and status<>'completed' order by round_no,id limit 45 loop
    perform league_v2.advance_match(m.id);
    -- NPC contra NPC encerra as duas fases; humanos param no intervalo aguardando decisao.
    perform league_v2.advance_match(m.id);
  end loop;
  return jsonb_build_object('ok',true);
end $$;

create or replace function public.get_my_npc_league() returns jsonb language plpgsql stable security definer set search_path=pg_catalog,public,league_v2 as $$
declare cid uuid;member league_v2.memberships;result jsonb;
begin
  if auth.uid() is null then raise exception 'not_authenticated';end if;
  select id into cid from public.clubs where owner_id=auth.uid();
  if cid is null or not exists(select 1 from league_v2.pilot_clubs where club_id=cid and enabled) then return jsonb_build_object('enabled',false);end if;
  select * into member from league_v2.memberships where club_id=cid;
  if not found then return jsonb_build_object('enabled',true,'joined',false);end if;
  select jsonb_build_object('enabled',true,'joined',true,'my_slot',member.slot,'server_time',now(),
    'group',(select to_jsonb(g) from league_v2.groups g where g.id=member.group_id),
    'table',(select jsonb_agg(to_jsonb(t) order by t.points desc,t.goal_difference desc,t.goals_for desc,t.slot) from (
      select s.slot,s.kind,s.display_name,
        count(m.id) filter(where m.status='completed') as played,
        coalesce(sum(case when m.status='completed' then case when (s.slot=m.home_slot and m.home_goals>m.away_goals) or (s.slot=m.away_slot and m.away_goals>m.home_goals) then 3 when m.home_goals=m.away_goals then 1 else 0 end else 0 end),0) as points,
        coalesce(sum(case when m.status='completed' then case when s.slot=m.home_slot then m.home_goals else m.away_goals end else 0 end),0) as goals_for,
        coalesce(sum(case when m.status='completed' then case when s.slot=m.home_slot then m.home_goals-m.away_goals else m.away_goals-m.home_goals end else 0 end),0) as goal_difference
      from league_v2.seats s left join league_v2.matches m on m.group_id=s.group_id and s.slot in(m.home_slot,m.away_slot)
      where s.group_id=member.group_id group by s.slot,s.kind,s.display_name) t),
    'matches',(select coalesce(jsonb_agg(jsonb_build_object('id',m.id,'round_no',m.round_no,'home_slot',m.home_slot,'away_slot',m.away_slot,'status',m.status,'scheduled_at',m.scheduled_at,'halftime_at',m.halftime_at,'home_goals',m.home_goals,'away_goals',m.away_goals,
      'my_first_sent',exists(select 1 from league_v2.decisions d where d.match_id=m.id and d.slot=member.slot and d.phase=1),
      'my_half_sent',exists(select 1 from league_v2.decisions d where d.match_id=m.id and d.slot=member.slot and d.phase=2),
      'events',(select coalesce(jsonb_agg(x.events order by x.phase),'[]') from league_v2.phases x where x.match_id=m.id)
    ) order by m.round_no),'[]') from league_v2.matches m where m.group_id=member.group_id and member.slot in(m.home_slot,m.away_slot))) into result;
  return result;
end $$;

revoke all on function league_v2.my_club(),league_v2.advance_match(uuid) from public,anon,authenticated,service_role;
revoke all on function public.join_my_npc_league(),public.submit_npc_league_decision(uuid,smallint,text),public.refresh_my_npc_league(),public.get_my_npc_league() from public,anon;
grant execute on function public.join_my_npc_league(),public.submit_npc_league_decision(uuid,smallint,text),public.refresh_my_npc_league(),public.get_my_npc_league() to authenticated;
-- A lista de pilotos inicia vazia. Nenhum clube e ativado por esta migracao.
commit;
