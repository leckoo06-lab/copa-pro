-- Copa Pro - integracao final dos sistemas de jogo
-- Execute depois de 14-fechamento-seguranca.sql.
-- Fecha catalogo, inicializacao, treino, mercado, peneira e recompensas de partida.

create extension if not exists pgcrypto;

create or replace function public.grant_club_xp_internal(p_club_id uuid,p_xp integer)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v public.club_progress;v_level smallint;v_xp integer;v_total bigint;v_need integer;
begin
  if p_xp<0 then raise exception 'invalid_xp';end if;
  insert into public.club_progress(club_id) values(p_club_id) on conflict do nothing;
  select * into v from public.club_progress where club_id=p_club_id for update;
  v_level=v.level;v_xp=v.level_xp+p_xp;v_total=v.total_xp+p_xp;
  while v_level<50 loop
    v_need=public.club_xp_required(v_level);exit when v_xp<v_need;
    v_xp=v_xp-v_need;v_level=v_level+1;
  end loop;
  update public.club_progress set level=v_level,level_xp=v_xp,total_xp=v_total,updated_at=now() where club_id=p_club_id;
  update public.clubs set level=v_level,xp=v_xp,updated_at=now() where id=p_club_id;
  return jsonb_build_object('level',v_level,'level_xp',v_xp,'total_xp',v_total);
end $$;
revoke all on function public.grant_club_xp_internal(uuid,integer) from public,anon,authenticated;

create or replace function public.apply_server_wallet_entry(
  p_club_id uuid,p_request_id text,p_reason text,p_coins integer default 0,p_tokens integer default 0,p_materials integer default 0,p_metadata jsonb default '{}'::jsonb
) returns public.wallet_ledger language plpgsql security definer set search_path=public as $$
declare v_wallet public.club_wallets;v_entry public.wallet_ledger;
begin
  select * into v_entry from public.wallet_ledger where club_id=p_club_id and request_id=p_request_id and reason=p_reason;
  if found then return v_entry;end if;
  insert into public.club_wallets(club_id) values(p_club_id) on conflict do nothing;
  select * into v_wallet from public.club_wallets where club_id=p_club_id for update;
  if v_wallet.coins+p_coins<0 or v_wallet.season_tokens+p_tokens<0 or v_wallet.promotion_materials+p_materials<0 then raise exception 'insufficient_balance';end if;
  update public.club_wallets set coins=coins+p_coins,season_tokens=season_tokens+p_tokens,promotion_materials=promotion_materials+p_materials,updated_at=now()
    where club_id=p_club_id returning * into v_wallet;
  insert into public.wallet_ledger(club_id,request_id,entry_type,reason,coins_delta,season_tokens_delta,promotion_materials_delta,balance_coins,balance_season_tokens,balance_promotion_materials,metadata)
    values(p_club_id,p_request_id,case when p_coins<0 or p_tokens<0 or p_materials<0 then 'debit' else 'credit' end,p_reason,p_coins,p_tokens,p_materials,v_wallet.coins,v_wallet.season_tokens,v_wallet.promotion_materials,p_metadata)
    returning * into v_entry;
  return v_entry;
end $$;
revoke all on function public.apply_server_wallet_entry(uuid,text,text,integer,integer,integer,jsonb) from public,anon,authenticated;

create or replace function public.ensure_club_runtime(p_club_id uuid)
returns void language plpgsql security definer set search_path=public as $$
declare v_owner uuid;v_code text;
begin
  select owner_id into v_owner from public.clubs where id=p_club_id;if v_owner is null then raise exception 'club_missing';end if;
  insert into public.club_progress(club_id,level,level_xp,total_xp) select id,level,xp,xp from public.clubs where id=p_club_id on conflict do nothing;
  insert into public.club_wallets(club_id) values(p_club_id) on conflict do nothing;
  insert into public.club_facilities(club_id,facility_key) values(p_club_id,'training_center'),(p_club_id,'scouting_office'),(p_club_id,'medical_department'),(p_club_id,'stadium') on conflict do nothing;
  insert into public.stadium_supporter_state(club_id) values(p_club_id) on conflict do nothing;
  update public.owned_players op set template_id=p.id from public.players p where op.club_id=p_club_id and op.template_id is null and lower(op.display_name)=lower(p.display_name);
  insert into public.player_progress(club_id,player_id,owned,found_at,level,level_xp,condition)
    select p_club_id,op.template_id,true,op.created_at,op.level,op.player_xp,op.energy from public.owned_players op where op.club_id=p_club_id and op.template_id is not null
    on conflict(club_id,player_id) do update set owned=true,found_at=coalesce(player_progress.found_at,excluded.found_at),level=greatest(player_progress.level,excluded.level),updated_at=now();
  insert into public.daily_missions(club_id,mission_date,slot,mission_type,target,reward_coins) values
    (p_club_id,current_date,1,'play_match',1,60),(p_club_id,current_date,2,'train_player',1,45),(p_club_id,current_date,3,'win_match',1,90)
    on conflict(club_id,mission_date,slot) do nothing;
  if not exists(select 1 from public.social_profiles where user_id=v_owner) then
    loop
      v_code=upper(substr(encode(extensions.gen_random_bytes(3),'hex'),1,3)||'-'||substr(encode(extensions.gen_random_bytes(3),'hex'),1,3));
      begin insert into public.social_profiles(user_id,friend_code) values(v_owner,v_code);exit;exception when unique_violation then end;
    end loop;
  end if;
end $$;
revoke all on function public.ensure_club_runtime(uuid) from public,anon,authenticated;

create or replace function public.initialize_club_runtime_trigger()
returns trigger language plpgsql security definer set search_path=public as $$
begin perform public.ensure_club_runtime(new.id);return new;end $$;
drop trigger if exists initialize_club_runtime_after_insert on public.clubs;
create trigger initialize_club_runtime_after_insert after insert on public.clubs for each row execute function public.initialize_club_runtime_trigger();

create or replace function public.link_owned_player_template()
returns trigger language plpgsql security definer set search_path=public as $$
begin
  if new.template_id is null then select id into new.template_id from public.players where lower(display_name)=lower(new.display_name) limit 1;end if;
  return new;
end $$;
drop trigger if exists link_owned_player_template_before_write on public.owned_players;
create trigger link_owned_player_template_before_write before insert or update of display_name,template_id on public.owned_players for each row execute function public.link_owned_player_template();

create or replace function public.initialize_owned_player_progress()
returns trigger language plpgsql security definer set search_path=public as $$
begin
  if new.template_id is not null then
    insert into public.player_progress(club_id,player_id,owned,found_at,level,level_xp,condition)
      values(new.club_id,new.template_id,true,new.created_at,new.level,new.player_xp,new.energy)
      on conflict(club_id,player_id) do update set owned=true,found_at=coalesce(player_progress.found_at,excluded.found_at),updated_at=now();
  end if;return new;
end $$;
drop trigger if exists initialize_owned_player_progress_after_insert on public.owned_players;
create trigger initialize_owned_player_progress_after_insert after insert on public.owned_players for each row execute function public.initialize_owned_player_progress();

do $$ declare c record;begin for c in select id from public.clubs loop perform public.ensure_club_runtime(c.id);end loop;end $$;

create or replace function public.start_training(p_club_id uuid,p_owned_player_id uuid,p_focus text,p_request_id text)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_existing jsonb;v_player public.owned_players;v_facility smallint;v_slots integer;v_active integer;v_cost integer;v_seconds integer;v_xp integer;v_condition integer;v_job public.training_jobs;
begin
  if not public.owns_progression_club(p_club_id) then raise exception 'not_allowed';end if;
  if p_focus not in('finishing','passing','marking','speed','physical','goalkeeper') then raise exception 'invalid_focus';end if;
  select result into v_existing from public.progression_requests where club_id=p_club_id and request_id=p_request_id;if found then return v_existing;end if;
  perform public.ensure_club_runtime(p_club_id);
  select * into v_player from public.owned_players where id=p_owned_player_id and club_id=p_club_id and template_id is not null for update;
  if not found then raise exception 'player_not_owned';end if;if v_player.energy<8 then raise exception 'player_tired';end if;
  select coalesce(level,0) into v_facility from public.club_facilities where club_id=p_club_id and facility_key='training_center';v_facility=coalesce(v_facility,0);
  v_slots=case when v_facility>=4 then 2 else 1 end;select count(*) into v_active from public.training_jobs where club_id=p_club_id and collected_at is null;
  if v_active>=v_slots then raise exception 'training_slots_full';end if;
  v_cost=case when not exists(select 1 from public.training_jobs where club_id=p_club_id) then 0 else 35 end;
  v_seconds=greatest(300,1800-(v_facility*120));v_xp=50+(v_facility*5);v_condition=8;
  if v_cost>0 then perform public.apply_wallet_entry(p_club_id,p_request_id,'training_start',-v_cost,0,0,jsonb_build_object('player_id',p_owned_player_id,'focus',p_focus));end if;
  update public.owned_players set energy=energy-v_condition where id=p_owned_player_id;
  update public.player_progress set condition=greatest(0,condition-v_condition),updated_at=now() where club_id=p_club_id and player_id=v_player.template_id;
  insert into public.training_jobs(club_id,player_id,focus,xp_reward,attribute_gain,coin_cost,condition_cost,completes_at,start_request_id)
    values(p_club_id,v_player.template_id,p_focus,v_xp,1,v_cost,v_condition,now()+make_interval(secs=>v_seconds),p_request_id) returning * into v_job;
  v_existing=jsonb_build_object('ok',true,'job_id',v_job.id,'owned_player_id',p_owned_player_id,'focus',p_focus,'xp',v_xp,'cost',v_cost,'condition_cost',v_condition,'completes_at',v_job.completes_at);
  insert into public.progression_requests values(p_club_id,p_request_id,'start_training',v_existing,now());return v_existing;
end $$;

create or replace function public.collect_training(p_club_id uuid,p_job_id uuid,p_request_id text)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_job public.training_jobs;v_existing jsonb;v_player public.owned_players;v_need integer;v_leveled boolean=false;
begin
  if not public.owns_progression_club(p_club_id) then raise exception 'not_allowed';end if;
  select result into v_existing from public.progression_requests where club_id=p_club_id and request_id=p_request_id;if found then return v_existing;end if;
  select * into v_job from public.training_jobs where id=p_job_id and club_id=p_club_id and collected_at is null for update;
  if not found then raise exception 'training_unavailable';end if;if now()<v_job.completes_at then raise exception 'training_not_ready';end if;
  select * into v_player from public.owned_players where club_id=p_club_id and template_id=v_job.player_id for update;if not found then raise exception 'owned_player_missing';end if;
  v_need=100*v_player.level;v_player.player_xp=v_player.player_xp+v_job.xp_reward;
  if v_player.player_xp>=v_need then v_player.player_xp=v_player.player_xp-v_need;v_player.level=least(50,v_player.level+1);v_player.overall=least(99,v_player.overall+1);v_leveled=true;end if;
  update public.owned_players set player_xp=v_player.player_xp,level=v_player.level,overall=v_player.overall,
    shot=least(99,shot+case when v_job.focus='finishing' then v_job.attribute_gain else 0 end),pass=least(99,pass+case when v_job.focus='passing' then v_job.attribute_gain else 0 end),
    defense=least(99,defense+case when v_job.focus in('marking','goalkeeper') then v_job.attribute_gain else 0 end),pace=least(99,pace+case when v_job.focus='speed' then v_job.attribute_gain else 0 end),
    physical=least(99,physical+case when v_job.focus='physical' then v_job.attribute_gain else 0 end) where id=v_player.id;
  update public.player_progress set level=v_player.level,level_xp=v_player.player_xp,updated_at=now() where club_id=p_club_id and player_id=v_job.player_id;
  update public.training_jobs set collected_at=now(),collect_request_id=p_request_id where id=p_job_id;
  update public.daily_missions set progress=least(target,progress+1) where club_id=p_club_id and mission_date=current_date and mission_type='train_player' and claimed_at is null;
  perform public.grant_club_xp_internal(p_club_id,20);
  v_existing=jsonb_build_object('ok',true,'owned_player_id',v_player.id,'player_id',v_job.player_id,'xp',v_job.xp_reward,'level',v_player.level,'level_xp',v_player.player_xp,'leveled',v_leveled,'focus',v_job.focus);
  insert into public.progression_requests values(p_club_id,p_request_id,'collect_training',v_existing,now());return v_existing;
end $$;

create or replace function public.refresh_market(p_club_id uuid)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_key text;v_start timestamptz;v_rotation public.market_rotations;v_result jsonb;
begin
  if not public.owns_progression_club(p_club_id) then raise exception 'not_allowed';end if;perform public.ensure_club_runtime(p_club_id);
  v_start=date_trunc('hour',now())-(extract(hour from now())::integer%6)*interval '1 hour';v_key=to_char(v_start,'YYYYMMDDHH24');
  insert into public.market_rotations(club_id,rotation_key,opens_at,expires_at) values(p_club_id,v_key,v_start,v_start+interval '6 hours') on conflict(club_id,rotation_key) do nothing;
  select * into v_rotation from public.market_rotations where club_id=p_club_id and rotation_key=v_key;
  if not exists(select 1 from public.market_offers where rotation_id=v_rotation.id) then
    insert into public.market_offers(rotation_id,club_id,player_id,server_price)
      select v_rotation.id,p_club_id,p.id,round(80+p.overall*4+case p.rarity when 'Lenda' then 900 when 'Craque' then 500 when 'Destaque' then 260 when 'Promessa' then 120 else 0 end)::integer
      from public.players p where p.active and not exists(select 1 from public.owned_players op where op.club_id=p_club_id and op.template_id=p.id)
      order by md5(p.id::text||p_club_id::text||v_key) limit 3;
  end if;
  select jsonb_build_object('rotation_id',v_rotation.id,'expires_at',v_rotation.expires_at,'offers',coalesce(jsonb_agg(jsonb_build_object('offer_id',o.id,'player_id',p.id,'name',p.display_name,'position',p.position,'rarity',p.rarity,'overall',p.overall,'potential',p.potential,'price',o.server_price,'purchased',o.purchased_at is not null) order by p.overall desc),'[]'::jsonb)) into v_result
    from public.market_offers o join public.players p on p.id=o.player_id where o.rotation_id=v_rotation.id;
  return v_result;
end $$;

create or replace function public.open_scouting_session(p_club_id uuid)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_key text;v_session public.scouting_sessions;v_bad smallint;v_result jsonb;
begin
  if not public.owns_progression_club(p_club_id) then raise exception 'not_allowed';end if;perform public.ensure_club_runtime(p_club_id);
  v_key=to_char(current_date,'YYYYMMDD');insert into public.scouting_state(club_id) values(p_club_id) on conflict do nothing;select bad_luck_cycles into v_bad from public.scouting_state where club_id=p_club_id;
  insert into public.scouting_sessions(club_id,rotation_key,guaranteed_promise,expires_at) values(p_club_id,v_key,v_bad>=2,date_trunc('day',now())+interval '1 day') on conflict(club_id,rotation_key) do nothing;
  select * into v_session from public.scouting_sessions where club_id=p_club_id and rotation_key=v_key;
  if not exists(select 1 from public.scouting_candidates where session_id=v_session.id) then
    insert into public.scouting_candidates(session_id,slot,player_id,visible_rarity,visible_overall,visible_potential,server_fee)
      select v_session.id,row_number() over()::smallint,p.id,p.rarity,p.overall,p.potential,round(55+p.overall*3+case p.rarity when 'Lenda' then 700 when 'Craque' then 400 when 'Destaque' then 210 when 'Promessa' then 90 else 0 end)::integer
      from public.players p where p.active and not exists(select 1 from public.owned_players op where op.club_id=p_club_id and op.template_id=p.id)
      order by case when v_session.guaranteed_promise and p.rarity in('Promessa','Destaque','Craque','Lenda') then 0 else 1 end,md5(p.id::text||p_club_id::text||v_key) limit 3;
  end if;
  select jsonb_build_object('session_id',v_session.id,'expires_at',v_session.expires_at,'guaranteed_promise',v_session.guaranteed_promise,'chosen_player_id',v_session.chosen_player_id,'candidates',coalesce(jsonb_agg(jsonb_build_object('player_id',p.id,'name',p.display_name,'position',p.position,'rarity',c.visible_rarity,'overall',c.visible_overall,'potential',c.visible_potential,'fee',c.server_fee) order by c.slot),'[]'::jsonb)) into v_result
    from public.scouting_candidates c join public.players p on p.id=c.player_id where c.session_id=v_session.id;
  return v_result;
end $$;

create or replace function public.claim_collection_milestone(p_club_id uuid,p_count integer,p_request_id text)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_found integer;v_coins integer;v_tokens integer;v_existing jsonb;
begin
  if not public.owns_progression_club(p_club_id) then raise exception 'not_allowed';end if;if p_count not in(5,10,20,40) then raise exception 'invalid_milestone';end if;
  select result into v_existing from public.progression_requests where club_id=p_club_id and request_id=p_request_id;if found then return v_existing;end if;
  select count(*) into v_found from public.player_progress where club_id=p_club_id and found_at is not null;if v_found<p_count then raise exception 'milestone_locked';end if;
  insert into public.collection_milestone_claims(club_id,milestone_count,request_id) values(p_club_id,p_count,p_request_id) on conflict(club_id,milestone_count) do nothing;if not found then raise exception 'milestone_claimed';end if;
  v_coins=case p_count when 5 then 80 when 10 then 160 when 20 then 320 else 700 end;v_tokens=case when p_count>=20 then 1 else 0 end;
  perform public.apply_wallet_entry(p_club_id,p_request_id,'collection_milestone',v_coins,v_tokens,0,jsonb_build_object('count',p_count));
  v_existing=jsonb_build_object('ok',true,'count',p_count,'coins',v_coins,'season_tokens',v_tokens);insert into public.progression_requests values(p_club_id,p_request_id,'claim_collection_milestone',v_existing,now());return v_existing;
end $$;

create or replace function public.reward_completed_match_club(p_match_id uuid,p_club_id uuid,p_result text,p_is_home boolean)
returns void language plpgsql security definer set search_path=public as $$
declare v_request text;v_coins integer;v_xp integer;v_support public.stadium_supporter_state;v_level smallint;v_capacity integer;v_gain integer;v_attendance integer;v_income integer;
begin
  v_request='match:'||p_match_id::text||':'||p_club_id::text;if exists(select 1 from public.progression_requests where club_id=p_club_id and request_id=v_request) then return;end if;
  v_coins=case p_result when 'win' then 70 when 'draw' then 50 else 35 end;v_xp=case p_result when 'win' then 60 when 'draw' then 45 else 35 end;
  perform public.apply_server_wallet_entry(p_club_id,v_request,'match_reward',v_coins,0,0,jsonb_build_object('match_id',p_match_id,'result',p_result));perform public.grant_club_xp_internal(p_club_id,v_xp);
  update public.daily_missions set progress=least(target,progress+1) where club_id=p_club_id and mission_date=current_date and mission_type='play_match' and claimed_at is null;
  if p_result='win' then update public.daily_missions set progress=least(target,progress+1) where club_id=p_club_id and mission_date=current_date and mission_type='win_match' and claimed_at is null;end if;
  update public.owned_players set shared_matches=shared_matches+1 where club_id=p_club_id and is_starter; -- energia e contrato ja sao debitados uma vez pelo motor da partida
  insert into public.stadium_supporter_state(club_id) values(p_club_id) on conflict do nothing;select * into v_support from public.stadium_supporter_state where club_id=p_club_id for update;
  select coalesce(level,0) into v_level from public.club_facilities where club_id=p_club_id and facility_key='stadium';v_level=coalesce(v_level,0);v_capacity=(array[500,1500,3000,6000,10000,18000])[v_level+1];v_gain=case p_result when 'win' then 35 when 'draw' then 18 else 8 end;
  v_attendance=case when p_is_home then least(v_capacity,round(280+(v_support.supporters+v_gain)*.82)::integer) else 0 end;v_income=case when p_is_home then greatest(15,round(v_attendance*(.025+v_level*.002))::integer) else 0 end;
  insert into public.stadium_match_claims(club_id,match_id,request_id,result_snapshot,income,attendance) values(p_club_id,p_match_id,v_request,p_result,v_income,v_attendance) on conflict(club_id,match_id) do nothing;
  update public.stadium_supporter_state set supporters=supporters+v_gain,reputation=reputation+case p_result when 'win' then 3 when 'draw' then 1 else 0 end,last_attendance=v_attendance,total_home_income=total_home_income+v_income,updated_at=now() where club_id=p_club_id;
  if v_income>0 then perform public.apply_server_wallet_entry(p_club_id,v_request,'home_match_income',v_income,0,0,jsonb_build_object('match_id',p_match_id,'attendance',v_attendance));end if;
  insert into public.progression_requests values(p_club_id,v_request,'match_reward',jsonb_build_object('ok',true,'coins',v_coins+v_income,'xp',v_xp,'result',p_result,'attendance',v_attendance),now());
end $$;
revoke all on function public.reward_completed_match_club(uuid,uuid,text,boolean) from public,anon,authenticated;

create or replace function public.reward_completed_season_match()
returns trigger language plpgsql security definer set search_path=public as $$
declare v_home text;v_away text;
begin
  if new.status<>'completed' or old.status='completed' then return new;end if;
  v_home=case when new.home_goals=new.away_goals then 'draw' when new.home_goals>new.away_goals then 'win' else 'loss' end;v_away=case v_home when 'draw' then 'draw' when 'win' then 'loss' else 'win' end;
  perform public.reward_completed_match_club(new.id,new.home_club_id,v_home,true);perform public.reward_completed_match_club(new.id,new.away_club_id,v_away,false);return new;
end $$;
drop trigger if exists reward_completed_season_match_after_update on public.season_matches;
create trigger reward_completed_season_match_after_update after update of status on public.season_matches for each row execute function public.reward_completed_season_match();

create or replace function public.get_my_game_snapshot()
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_club public.clubs;v_result jsonb;
begin
  select * into v_club from public.clubs where owner_id=auth.uid();if not found then return jsonb_build_object('club',null);end if;perform public.ensure_club_runtime(v_club.id);
  select jsonb_build_object(
    'server_time',now(),'club',to_jsonb(v_club),'progress',(select to_jsonb(x) from public.club_progress x where x.club_id=v_club.id),
    'wallet',(select to_jsonb(x) from public.club_wallets x where x.club_id=v_club.id),
    'players',(select coalesce(jsonb_agg(to_jsonb(op)||jsonb_build_object('template',to_jsonb(p)) order by op.is_starter desc,op.overall desc),'[]'::jsonb) from public.owned_players op left join public.players p on p.id=op.template_id where op.club_id=v_club.id),
    'training_jobs',(select coalesce(jsonb_agg(to_jsonb(j) order by j.started_at desc),'[]'::jsonb) from public.training_jobs j where j.club_id=v_club.id and j.collected_at is null),
    'daily_missions',(select coalesce(jsonb_agg(to_jsonb(m) order by m.slot),'[]'::jsonb) from public.daily_missions m where m.club_id=v_club.id and m.mission_date=current_date),
    'facilities',(select coalesce(jsonb_agg(to_jsonb(f) order by f.facility_key),'[]'::jsonb) from public.club_facilities f where f.club_id=v_club.id),
    'facility_definitions',(select coalesce(jsonb_agg(to_jsonb(d) order by d.facility_key,d.level),'[]'::jsonb) from public.facility_definitions d),
    'construction',(select to_jsonb(j) from public.facility_upgrade_jobs j where j.club_id=v_club.id and j.collected_at is null and j.canceled_at is null limit 1),
    'supporters',(select to_jsonb(s) from public.stadium_supporter_state s where s.club_id=v_club.id),
    'friend_code',(select friend_code from public.social_profiles where user_id=auth.uid())
  ) into v_result;return v_result;
end $$;

create or replace function public.get_my_social_hub()
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_code text;v_result jsonb;
begin
  v_code=public.ensure_social_profile();
  perform public.touch_social_presence(true);
  select jsonb_build_object(
    'friend_code',v_code,
    'settings',(select jsonb_build_object('allow_friend_requests',allow_friend_requests,'allow_challenges',allow_challenges) from public.social_profiles where user_id=auth.uid()),
    'friends',(select coalesce(jsonb_agg(jsonb_build_object(
      'friendship_id',f.id,'user_id',p.id,'nick',p.nick,'club_name',c.name,'division',c.division,'rating',c.rating,
      'status',f.status,'incoming',f.requester_id<>auth.uid(),'presence',case when pr.is_online then 'online' when now()-pr.last_seen_at<interval '2 hours' then 'recent' when now()-pr.last_seen_at<interval '1 day' then 'today' else 'away' end
    ) order by case f.status when 'pending' then 0 when 'accepted' then 1 else 2 end,f.updated_at desc),'[]'::jsonb)
      from public.friendships f join public.profiles p on p.id=case when f.user_low=auth.uid() then f.user_high else f.user_low end
      left join public.clubs c on c.owner_id=p.id left join public.player_presence pr on pr.user_id=p.id where auth.uid() in(f.user_low,f.user_high)),
    'challenges',(select coalesce(jsonb_agg(jsonb_build_object(
      'id',ch.id,'friend_user_id',p.id,'nick',p.nick,'club_name',c.name,'status',ch.status,'incoming',ch.away_user_id=auth.uid(),
      'my_tactic',case when ch.home_user_id=auth.uid() then ch.home_tactic else ch.away_tactic end,
      'opponent_tactic',case when ch.status='resolved' then case when ch.home_user_id=auth.uid() then ch.away_tactic else ch.home_tactic end else null end,
      'my_message',case when ch.home_user_id=auth.uid() then ch.home_message else ch.away_message end,
      'home_goals',ch.home_goals,'away_goals',ch.away_goals,'am_home',ch.home_user_id=auth.uid(),'created_at',ch.created_at,'expires_at',ch.expires_at
    ) order by ch.created_at desc),'[]'::jsonb)
      from public.friend_challenges ch join public.profiles p on p.id=case when ch.home_user_id=auth.uid() then ch.away_user_id else ch.home_user_id end
      left join public.clubs c on c.owner_id=p.id where auth.uid() in(ch.home_user_id,ch.away_user_id)),
    'blocked_count',(select count(*) from public.player_blocks where blocker_id=auth.uid()),
    'pending_reports',(select count(*) from public.name_reports where reporter_id=auth.uid() and status in('queued','reviewing'))
  ) into v_result;
  return v_result;
end $$;

revoke all on function public.get_my_social_hub() from public,anon;
grant execute on function public.get_my_social_hub() to authenticated;
comment on function public.get_my_social_hub() is 'Central social privada do usuario; nao expoe chat livre nem presenca exata.';
revoke all on function public.start_training(uuid,uuid,text,text),public.refresh_market(uuid),public.open_scouting_session(uuid),public.claim_collection_milestone(uuid,integer,text),public.get_my_game_snapshot() from public,anon;
grant execute on function public.start_training(uuid,uuid,text,text),public.refresh_market(uuid),public.open_scouting_session(uuid),public.claim_collection_milestone(uuid,integer,text),public.get_my_game_snapshot() to authenticated;

comment on function public.get_my_game_snapshot() is 'Snapshot unico do proprio clube para hidratar os modulos sem confiar em valores do cliente.';
comment on function public.reward_completed_match_club(uuid,uuid,text,boolean) is 'Premio atomico e idempotente executado somente pelo gatilho de partida concluida.';
