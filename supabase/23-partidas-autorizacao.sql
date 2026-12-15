-- Copa Pro: camada 23, acesso a partidas (apos a camada 22).
-- Corrige somente quatro funcoes; nao altera contas, tabelas ou grants.
-- Base: definicoes exportadas do banco e revisadas em 03/09/2026.
-- Execute o arquivo inteiro. Se houver definition_changed, pare e envie o erro.
-- As permissoes/owners existentes sao preservados pelo CREATE OR REPLACE.
begin;
do $preflight$
declare v record; v_oid oid; v_hash text;
begin
  for v in select * from (values
    ('public.ready_for_season_match(uuid,text,text)', '09b05129d4ec2ec610cbad42763b28a4', 'ac4b47957ddc4e9c1a4c32d62ba8087a'),
    ('public.resolve_expired_halftime(uuid)', 'f3213f4a9dbf0cb7c99eca84b9e5deda', 'c1939044c94450e8f0ea7200fb0e6e97'),
    ('public.send_season_match_message(uuid,text)', '60885ccb778baf7246b465e7d4194c50', '256301123365336f10b2a2bc61ff19a6'),
    ('public.submit_halftime_decision(uuid,uuid,text,text,uuid,uuid)', 'd4b37be60c10cb3b4e2d40998d79bc5f', '690c8393c3cecebd4d9b92dbca11a6d8')
  ) as expected(signature, original_hash, corrected_hash) loop
    v_oid := to_regprocedure(v.signature);
    if v_oid is null then raise exception 'missing_function: %', v.signature; end if;
    select md5(replace(p.prosrc,chr(13),'')) into v_hash from pg_proc p where p.oid=v_oid;
    if v_hash not in(v.original_hash,v.corrected_hash) then
      raise exception 'definition_changed: %; exporte a definicao atual antes de continuar', v.signature;
    end if;
  end loop;
end $preflight$;

CREATE OR REPLACE FUNCTION public.ready_for_season_match(p_match_id uuid, p_tactic text, p_message text DEFAULT 'good_luck'::text)
 RETURNS public.season_matches
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare cid uuid;club_level int;m public.season_matches;required_level int;
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  if p_message not in ('good_luck','lets_play','great_match','well_played') then raise exception 'invalid_message'; end if;
  select id,level into cid,club_level from public.clubs where owner_id=auth.uid();
  if cid is null then raise exception 'club_missing'; end if;
  select t.unlock_level into required_level from public.tactics t where t.id=p_tactic and t.active;
  if required_level is null then raise exception 'invalid_tactic'; end if;if club_level<required_level then raise exception 'tactic_locked'; end if;
  select * into m from public.season_matches where id=p_match_id for update;
  if m.id is null or (cid=m.home_club_id or cid=m.away_club_id) is not true then raise exception 'match_not_found'; end if;
  if m.status in ('halftime','completed') then return m; end if;
  insert into public.season_match_preparations(match_id,club_id,tactic,message) values(m.id,cid,p_tactic,p_message)
  on conflict(match_id,club_id) do update set tactic=excluded.tactic,message=excluded.message,prepared_at=now();
  if cid=m.home_club_id then update public.season_matches set home_ready=true,home_message=p_message,status='waiting' where id=m.id;
  else update public.season_matches set away_ready=true,away_message=p_message,status='waiting' where id=m.id;end if;
  select * into m from public.season_matches where id=m.id for update;
  if m.home_ready and m.away_ready then m:=public.simulate_match_phase(m.id,1);end if;
  return m;
end;
$function$;

CREATE OR REPLACE FUNCTION public.resolve_expired_halftime(p_match_id uuid)
 RETURNS public.season_matches
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_match public.season_matches;v_club uuid;
begin
  if auth.uid() is null then raise exception 'not_authenticated';end if;
  select id into v_club from public.clubs where owner_id=auth.uid();
  if v_club is null then raise exception 'club_missing'; end if;
  select * into v_match from public.season_matches where id=p_match_id for update;
  if v_match.id is null or (v_club=v_match.home_club_id or v_club=v_match.away_club_id) is not true then raise exception 'match_not_found';end if;
  if v_match.status<>'halftime' then return v_match;end if;
  if now()<coalesce(v_match.halftime_at,now())+interval '24 hours' then return v_match;end if;

  insert into public.match_halftime_decisions(match_id,club_id,request_id,mentality,tactic)
  values(v_match.id,v_match.home_club_id,gen_random_uuid(),'balance',coalesce(v_match.home_tactic,'Equilibrada')) on conflict(match_id,club_id) do nothing;
  insert into public.match_halftime_decisions(match_id,club_id,request_id,mentality,tactic)
  values(v_match.id,v_match.away_club_id,gen_random_uuid(),'balance',coalesce(v_match.away_tactic,'Equilibrada')) on conflict(match_id,club_id) do nothing;
  update public.season_matches set halftime_auto_resolved=true where id=v_match.id;
  return public.simulate_match_phase(v_match.id,2);
end $function$;

CREATE OR REPLACE FUNCTION public.send_season_match_message(p_match_id uuid, p_message text)
 RETURNS public.season_matches
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare cid uuid; m public.season_matches;
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  if p_message not in ('good_luck','lets_play','great_match','well_played') then raise exception 'invalid_message'; end if;
  select id into cid from public.clubs where owner_id=auth.uid();
  if cid is null then raise exception 'club_missing'; end if;
  select * into m from public.season_matches where id=p_match_id for update;
  if m.id is null or (cid=m.home_club_id or cid=m.away_club_id) is not true then raise exception 'match_not_found'; end if;
  if cid=m.home_club_id then update public.season_matches set home_message=p_message where id=m.id returning * into m;
  else update public.season_matches set away_message=p_message where id=m.id returning * into m;
  end if;
  return m;
end;
$function$;

CREATE OR REPLACE FUNCTION public.submit_halftime_decision(p_match_id uuid, p_request_id uuid, p_mentality text, p_tactic text, p_outgoing_player_id uuid DEFAULT NULL::uuid, p_incoming_player_id uuid DEFAULT NULL::uuid)
 RETURNS public.season_matches
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare cid uuid;club_level int;m public.season_matches;sim public.match_simulations;required_level int;own_lineup uuid;
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;if p_request_id is null then raise exception 'request_id_required'; end if;
  if p_mentality not in ('attack','balance','defend') then raise exception 'invalid_mentality'; end if;
  if (p_outgoing_player_id is null)<>(p_incoming_player_id is null) then raise exception 'incomplete_substitution'; end if;
  select id,level into cid,club_level from public.clubs where owner_id=auth.uid();
  if cid is null then raise exception 'club_missing'; end if;
  select t.unlock_level into required_level from public.tactics t where t.id=p_tactic and t.active;if required_level is null then raise exception 'invalid_tactic'; end if;if club_level<required_level then raise exception 'tactic_locked'; end if;
  select * into m from public.season_matches where id=p_match_id for update;
  if m.id is null or (cid=m.home_club_id or cid=m.away_club_id) is not true then raise exception 'match_not_found'; end if;if m.status='completed' then return m; end if;if m.status<>'halftime' then raise exception 'match_not_at_halftime'; end if;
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
$function$;

commit;
select 'PARTIDAS_ACESSO_CORRIGIDO_OK' as status;
