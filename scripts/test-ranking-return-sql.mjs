import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const sql = readFileSync(new URL('../supabase/19-ranking-retorno.sql', import.meta.url), 'utf8');

assert.match(sql, /"position"\s+bigint/i);
assert.match(sql, /l\.nick::text/i);
assert.match(sql, /l\.position::bigint/i);
assert.match(sql, /\(count\(\*\) over\(\)\)::bigint/i);
assert.match(sql, /from public,anon,authenticated/i);
assert.match(sql, /to authenticated/i);
assert.match(sql, /COPA_PRO_CAMADA_19_RANKING_APLICADA/);

console.log('ranking-return-sql: tipos da RPC paginada e permissões validados.');
