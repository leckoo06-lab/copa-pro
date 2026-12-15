import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';

const sql=readFileSync(new URL('../supabase/15-integracao-produto.sql',import.meta.url),'utf8');
const evolution=readFileSync(new URL('../supabase/11-evolucao-colecao.sql',import.meta.url),'utf8');
let groups=0;const test=(name,fn)=>{fn();groups++};

test('catalogo existe antes de owned_players',()=>{
  const catalog=evolution.search(/create table if not exists public\.players/i);
  const owned=evolution.search(/alter table public\.owned_players add column if not exists template_id/i);
  assert.ok(catalog>=0&&owned>catalog);
});
test('catalogo inicial possui atletas ficticios',()=>{
  assert.match(evolution,/insert into public\.players\(code,display_name,position,rarity/i);
  assert.match(evolution,/on conflict\(code\) do update/i);
});
test('clube novo recebe runtime completo',()=>{
  assert.match(sql,/create or replace function public\.ensure_club_runtime/i);
  assert.match(sql,/initialize_club_runtime_after_insert/i);
  assert.match(sql,/club_wallets|club_facilities|stadium_supporter_state|daily_missions/i);
});
test('jogador contratado entra no elenco e na colecao',()=>{
  assert.match(evolution,/insert into public\.owned_players\(club_id,template_id,display_name/i);
  assert.match(sql,/initialize_owned_player_progress_after_insert/i);
});
test('treino valida dono energia vaga custo e horario',()=>{
  assert.match(sql,/owns_progression_club\(p_club_id\)/i);
  assert.match(sql,/player_tired/i);assert.match(sql,/training_slots_full/i);
  assert.match(sql,/now\(\)\+make_interval\(secs=>v_seconds\)/i);
});
test('coleta de treino evolui elenco real',()=>{
  assert.match(sql,/update public\.owned_players set player_xp=/i);
  assert.match(sql,/update public\.daily_missions set progress=/i);
  assert.match(sql,/grant_club_xp_internal\(p_club_id,20\)/i);
});
test('mercado e peneira excluem atletas possuidos',()=>{
  const excluded=sql.match(/not exists\(select 1 from public\.owned_players op where op\.club_id=p_club_id and op\.template_id=p\.id\)/gi)??[];
  assert.ok(excluded.length>=2);
});
test('recompensa de partida e atomica e idempotente',()=>{
  assert.match(sql,/v_request='match:'\|\|p_match_id::text\|\|':'\|\|p_club_id::text/i);
  assert.match(sql,/progression_requests where club_id=p_club_id and request_id=v_request/i);
  assert.match(sql,/reward_completed_season_match_after_update/i);
});
test('partida paga os dois clubes e renda apenas ao mandante',()=>{
  assert.match(sql,/reward_completed_match_club\(new\.id,new\.home_club_id,v_home,true\)/i);
  assert.match(sql,/reward_completed_match_club\(new\.id,new\.away_club_id,v_away,false\)/i);
  assert.match(sql,/case when p_is_home then/i);
});
test('snapshot hidrata todos os sistemas sem valores do cliente',()=>{
  assert.match(sql,/create or replace function public\.get_my_game_snapshot\(\)/i);
  for(const key of ['wallet','players','training_jobs','daily_missions','facilities','construction','supporters','friend_code'])assert.match(sql,new RegExp(`'${key}'`,'i'));
});
test('mutadores internos continuam privados',()=>{
  assert.match(sql,/revoke all on function public\.grant_club_xp_internal[\s\S]*from public,anon,authenticated/i);
  assert.match(sql,/revoke all on function public\.apply_server_wallet_entry[\s\S]*from public,anon,authenticated/i);
});
test('somente RPCs de produto sao expostas ao autenticado',()=>{
  assert.match(sql,/grant execute on function public\.start_training/i);
  assert.match(sql,/public\.get_my_game_snapshot\(\) to authenticated/i);
});

console.log(`product-integration-sql: ${groups} contratos estruturais validados com sucesso`);
