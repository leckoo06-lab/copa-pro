import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';

const sql=await readFile(new URL('../supabase/08-elenco-escalacao.sql',import.meta.url),'utf8');
const checks=[
  ['onze slots',/jsonb_array_length\(p_slots\)<>11/i],
  ['jogadores únicos',/distinct_players<>11/i],
  ['slots únicos',/distinct_slots<>11/i],
  ['goleiro obrigatório',/if keeper_count<>1 then raise exception 'lineup_needs_keeper'/i],
  ['propriedade do clube',/op\.id=x\.player_id and op\.club_id=cid/i],
  ['contrato e condição',/op\.contract_matches>0 and op\.energy>0/i],
  ['trava do clube',/where owner_id=auth\.uid\(\) for update/i],
  ['concorrência otimista',/lineup_revision_conflict/i],
  ['idempotência',/lineup\.last_request_id=p_request_id/i],
  ['sem escrita direta',/revoke all on public\.formations,public\.tactics,public\.club_lineups,public\.lineup_slots from anon,authenticated/i],
  ['função autenticada',/grant execute on function public\.save_lineup_v2[\s\S]*to authenticated/i]
];
for(const [name,pattern] of checks)assert.match(sql,pattern,name);
assert.equal((sql.match(/\$\$/g)??[]).length%2,0,'blocos SQL balanceados');
assert.doesNotMatch(sql,/grant\s+(insert|update|delete)\s+on\s+public\.(club_lineups|lineup_slots)/i);
console.log(`lineup-sql: ${checks.length+2} verificações estruturais aprovadas`);
