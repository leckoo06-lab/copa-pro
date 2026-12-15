import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';

const sql=await readFile(new URL('../supabase/09-motor-partida.sql',import.meta.url),'utf8');
const checks=[
  ['semente privada',/revoke all on public\.match_simulations,public\.match_events,public\.match_halftime_decisions from anon,authenticated/i],
  ['prng determinístico',/md5\(p_seed::text\|\|':'\|\|p_step::text\)/i],
  ['versão das regras',/rules text:='1\.0\.0'/i],
  ['trava da partida',/where id=p_match_id for update/i],
  ['onze jogadores',/lineup_needs_11/i],
  ['duas fases',/p_phase not in \(1,2\)/i],
  ['intervalo assíncrono',/match_halftime_decisions/i],
  ['idempotência da decisão',/unique\(match_id,request_id\)/i],
  ['resultado único',/if m\.status='completed' then return m/i],
  ['desgaste no servidor',/energy=greatest\(0,energy-9\),contract_matches=greatest\(0,contract_matches-1\)/i],
  ['hash de auditoria',/audit_hash=digest/i],
  ['sem random volátil',/match_random\(sim\.seed/i],
  ['função crítica privada',/revoke execute on function public\.simulate_match_phase\(uuid,int\) from public/i]
];
for(const [name,pattern] of checks)assert.match(sql,pattern,name);
assert.equal((sql.match(/\$\$/g)??[]).length%2,0,'blocos SQL balanceados');
assert.doesNotMatch(sql,/grant\s+(insert|update|delete)\s+on\s+public\.(match_simulations|match_events|match_halftime_decisions)/i);
assert.doesNotMatch(sql,/\brandom\s*\(\s*\)/i);
console.log(`match-sql: ${checks.length+3} verificações estruturais aprovadas`);
