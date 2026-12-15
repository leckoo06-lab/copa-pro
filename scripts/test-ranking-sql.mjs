import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';

const sql = await readFile(new URL('../supabase/07-ranking-temporada.sql', import.meta.url), 'utf8');
const groups = [
  ['histórico idempotente', /unique\s*\(match_id,club_id\)/i],
  ['trava determinística', /order by club_id\s+for update/i],
  ['rating limitado', /greatest\(-50,least\(50/i],
  ['troca simétrica', /rating_delta=-exchange/i],
  ['fonte autenticada', /if auth\.uid\(\) is null then raise exception 'not_authenticated'/i],
  ['paginação máxima', /least\(50,greatest\(1,coalesce\(p_page_size,20\)\)\)/i],
  ['colocação', /\(e\.played>=3\) as eligible/i],
  ['desempate', /rating desc,wins desc,goal_difference desc,rating_reached_at/i],
  ['sem escrita direta do cliente', /revoke all on public\.rating_history from anon,authenticated/i],
  ['função crítica privada', /revoke execute on function public\.apply_completed_match_rating\(\) from public/i]
];

for (const [name, pattern] of groups) assert.match(sql, pattern, name);
assert.equal((sql.match(/\$\$/g) ?? []).length % 2, 0, 'blocos SQL devem estar balanceados');
assert.doesNotMatch(sql, /grant\s+(insert|update|delete)\s+on\s+public\.rating_history/i);
console.log(`ranking-sql: ${groups.length + 2} verificações estruturais aprovadas`);

