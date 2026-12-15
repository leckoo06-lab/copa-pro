-- Copa Pro - fechamento de permissoes RPC
-- Execute depois de 17-recuperacao-conta.sql.
-- O Supabase pode conceder EXECUTE a anon/authenticated por default privileges;
-- esta camada declara explicitamente a superficie publica, autenticada e interna.

begin;

-- Funcoes internas: somente triggers e outras funcoes SECURITY DEFINER podem chama-las.
revoke all on function
  public.handle_new_user(),
  public.level_for_xp(integer),
  public.regen_energy(uuid),
  public.record_cup_win(),
  public.register(text,text),
  public.enroll_club_in_shared_season(uuid),
  public.auto_enroll_new_club(),
  public.seed_season_entry_rating(),
  public.apply_completed_match_rating(),
  public.match_random(uuid,integer),
  public.simulate_match_phase(uuid,integer),
  public.valid_tactical_instructions(jsonb),
  public.tactical_plan_modifiers(jsonb,text),
  public.snapshot_match_tactical_plans(),
  public.club_xp_required(integer),
  public.apply_wallet_entry(uuid,text,text,integer,integer,integer,jsonb),
  public.check_social_rate(text,integer,interval),
  public.grant_club_xp_internal(uuid,integer),
  public.apply_server_wallet_entry(uuid,text,text,integer,integer,integer,jsonb),
  public.ensure_club_runtime(uuid),
  public.initialize_club_runtime_trigger(),
  public.link_owned_player_template(),
  public.initialize_owned_player_progress(),
  public.reward_completed_match_club(uuid,uuid,text,boolean),
  public.reward_completed_season_match(),
  public.ensure_match_lineup(uuid),
  public.ensure_prepared_club_lineup(),
  public.stamp_match_halftime(),
  public.new_recovery_code()
from public,anon,authenticated;

-- Comeca negando a superficie usada pelo cliente; os grants corretos vêm logo abaixo.
revoke all on function
  public.start_mission(text),
  public.collect_mission(),
  public.update_team(jsonb),
  public.create_club(text,text,text,text),
  public.set_lineup(uuid[]),
  public.update_club_style(text,text,text,text,text,text,text,text,text),
  public.update_club_tactic(text),
  public.join_shared_championship(),
  public.ready_for_season_match(uuid,text,text),
  public.send_season_match_message(uuid,text),
  public.division_for_rating(integer),
  public.get_season_leaderboard(uuid,integer,integer,text,text),
  public.get_my_season_ranking(uuid),
  public.save_lineup_v2(uuid,text,text,jsonb,uuid,uuid,uuid,integer),
  public.submit_halftime_decision(uuid,uuid,text,text,uuid,uuid),
  public.save_tactical_plan(uuid,uuid,integer,text,jsonb),
  public.owns_progression_club(uuid),
  public.buy_market_offer(uuid,uuid,text),
  public.choose_scout_candidate(uuid,uuid,uuid,text),
  public.collect_training(uuid,uuid,text),
  public.claim_daily_mission(uuid,date,smallint,text),
  public.start_facility_upgrade(uuid,text,text),
  public.cancel_facility_upgrade(uuid,uuid,text),
  public.collect_facility_upgrade(uuid,uuid,text),
  public.record_stadium_match(uuid,uuid,text),
  public.ensure_social_profile(),
  public.touch_social_presence(boolean),
  public.lookup_player_by_friend_code(text),
  public.send_friend_request(text),
  public.respond_friend_request(uuid,boolean),
  public.block_player(uuid),
  public.report_player_name(uuid,text),
  public.create_friend_challenge(uuid,text,text,text),
  public.prepare_friend_challenge(uuid,boolean,text,text),
  public.get_my_friend_challenges(),
  public.start_training(uuid,uuid,text,text),
  public.refresh_market(uuid),
  public.open_scouting_session(uuid),
  public.claim_collection_milestone(uuid,integer,text),
  public.get_my_game_snapshot(),
  public.get_my_social_hub(),
  public.resolve_expired_halftime(uuid),
  public.rotate_my_recovery_code(),
  public.register_with_recovery(text,text),
  public.reset_password_with_recovery(text,text,text)
from public,anon,authenticated;

-- Superficie autenticada do jogo.
grant execute on function
  public.start_mission(text),
  public.collect_mission(),
  public.update_team(jsonb),
  public.create_club(text,text,text,text),
  public.set_lineup(uuid[]),
  public.update_club_style(text,text,text,text,text,text,text,text,text),
  public.update_club_tactic(text),
  public.join_shared_championship(),
  public.ready_for_season_match(uuid,text,text),
  public.send_season_match_message(uuid,text),
  public.division_for_rating(integer),
  public.get_season_leaderboard(uuid,integer,integer,text,text),
  public.get_my_season_ranking(uuid),
  public.save_lineup_v2(uuid,text,text,jsonb,uuid,uuid,uuid,integer),
  public.submit_halftime_decision(uuid,uuid,text,text,uuid,uuid),
  public.save_tactical_plan(uuid,uuid,integer,text,jsonb),
  public.owns_progression_club(uuid),
  public.buy_market_offer(uuid,uuid,text),
  public.choose_scout_candidate(uuid,uuid,uuid,text),
  public.collect_training(uuid,uuid,text),
  public.claim_daily_mission(uuid,date,smallint,text),
  public.start_facility_upgrade(uuid,text,text),
  public.cancel_facility_upgrade(uuid,uuid,text),
  public.collect_facility_upgrade(uuid,uuid,text),
  public.record_stadium_match(uuid,uuid,text),
  public.ensure_social_profile(),
  public.touch_social_presence(boolean),
  public.lookup_player_by_friend_code(text),
  public.send_friend_request(text),
  public.respond_friend_request(uuid,boolean),
  public.block_player(uuid),
  public.report_player_name(uuid,text),
  public.create_friend_challenge(uuid,text,text,text),
  public.prepare_friend_challenge(uuid,boolean,text,text),
  public.get_my_friend_challenges(),
  public.start_training(uuid,uuid,text,text),
  public.refresh_market(uuid),
  public.open_scouting_session(uuid),
  public.claim_collection_milestone(uuid,integer,text),
  public.get_my_game_snapshot(),
  public.get_my_social_hub(),
  public.resolve_expired_halftime(uuid),
  public.rotate_my_recovery_code(),
  public.register_with_recovery(text,text),
  public.reset_password_with_recovery(text,text,text)
to authenticated;

-- As unicas RPCs anonimas: cadastro e recuperacao, ambas com validacao e rate limit.
grant execute on function
  public.register_with_recovery(text,text),
  public.reset_password_with_recovery(text,text,text)
to anon;

commit;

select 'COPA_PRO_CAMADA_18_PERMISSOES_APLICADA' as status;
