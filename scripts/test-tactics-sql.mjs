import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';

const sql=await readFile(new URL('../supabase/10-planos-taticos.sql',import.meta.url),'utf8');
const checks=[
  ['três setores obrigatórios',/p_instructions \?& array\['defense','midfield','attack'\]/i],
  ['sem campos extras',/jsonb_object_keys\(p_instructions\) key where key not in/i],
  ['opções defensivas',/protect_box','hold_shape','high_line/i],
  ['opções de meio',/keep_ball','support','fast_pass/i],
  ['opções de ataque',/counter','wings','mixed','central/i],
  ['usuário autenticado',/if auth\.uid\(\) is null then raise exception 'not_authenticated'/i],
  ['trava do clube',/where c\.owner_id=auth\.uid\(\) for update/i],
  ['trava da escalação',/where id=p_lineup_id and club_id=cid and is_active for update/i],
  ['controle de versão',/lineup_revision_conflict/i],
  ['idempotência',/last_tactical_request_id=p_request_id/i],
  ['snapshot antes da partida',/before insert on public\.match_simulations/i],
  ['funções críticas privadas',/revoke execute on function public\.tactical_plan_modifiers\(jsonb,text\) from public/i],
  ['única escrita pública via RPC',/grant execute on function public\.save_tactical_plan[\s\S]*to authenticated/i]
];
for(const [name,pattern] of checks)assert.match(sql,pattern,name);
assert.equal((sql.match(/\$\$/g)??[]).length%2,0,'blocos SQL balanceados');
assert.doesNotMatch(sql,/grant\s+(insert|update|delete)\s+on\s+public\.club_lineups/i);
console.log(`tactics-sql: ${checks.length+2} verificações estruturais aprovadas`);
