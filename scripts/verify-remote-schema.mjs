import { readFileSync } from 'node:fs';

const html = readFileSync(new URL('../index.html', import.meta.url), 'utf8');
const url = html.match(/const SUPA_URL='([^']+)'/)?.[1];
const key = html.match(/const SUPA_KEY='([^']+)'/)?.[1];

if (!url || !key) throw new Error('Configuração pública do Supabase não encontrada em index.html.');

const tables = [
  'rating_history', 'club_lineups', 'match_events',
  'players', 'club_progress', 'facility_definitions', 'social_profiles',
  'stadium_match_claims', 'account_recovery_codes',
];
const functions = [
  { name: 'get_season_leaderboard' },
  { name: 'ensure_social_profile' },
  { name: 'get_my_friend_challenges' },
  { name: 'get_my_game_snapshot' },
  { name: 'get_my_social_hub' },
  { name: 'rotate_my_recovery_code' },
  { name: 'valid_tactical_instructions', query: '?p_instructions=%7B%7D' },
];

async function inspect(path, missingCode) {
  const response = await fetch(`${url}${path}`, { headers: { apikey: key } });
  let code = '';
  try { code = JSON.parse(await response.text()).code ?? ''; } catch {}
  return { present: !(response.status === 404 && code === missingCode), status: response.status, code };
}

const results = [];
for (const table of tables) {
  results.push({ kind: 'table', name: table, ...(await inspect(`/rest/v1/${table}?select=*&limit=0`, 'PGRST205')) });
}
for (const fn of functions) {
  results.push({ kind: 'rpc', name: fn.name, ...(await inspect(`/rest/v1/rpc/${fn.name}${fn.query ?? ''}`, 'PGRST202')) });
}

const privateTables = [
  { name: 'club_progress', column: 'club_id' },
  { name: 'social_profiles', column: 'user_id' },
  { name: 'stadium_match_claims', column: 'club_id' },
];
const leaks = [];
for (const table of privateTables) {
  const response = await fetch(`${url}/rest/v1/${table.name}?select=${table.column}&limit=1`, { headers: { apikey: key } });
  let count = 0;
  try { const body = JSON.parse(await response.text()); count = Array.isArray(body) ? body.length : 0; } catch {}
  console.log(`${count === 0 ? 'OK' : 'LEAK'} rls   ${table.name} [anon rows ${count}]`);
  if (count > 0) leaks.push(table.name);
}

const anonymousBlocked = (result) => result.status === 401 || result.status === 403 || result.code === '42501';
for (const result of results) {
  const state = !result.present ? 'MISSING' : result.kind === 'rpc' && !anonymousBlocked(result) ? 'EXPOSED' : 'OK';
  console.log(`${state} ${result.kind.padEnd(5)} ${result.name} [HTTP ${result.status}${result.code ? ` ${result.code}` : ''}]`);
}

const missing = results.filter((result) => !result.present);
const exposed = results.filter((result) => result.kind === 'rpc' && result.present && !anonymousBlocked(result));
if (missing.length || exposed.length || leaks.length) {
  if (missing.length) console.error(`Schema remoto incompleto: ${missing.map((item) => item.name).join(', ')}`);
  if (exposed.length) console.error(`RPCs que ainda aceitam chamada anônima: ${exposed.map((item) => item.name).join(', ')}`);
  if (leaks.length) console.error(`Tabelas privadas com linhas visíveis para anon: ${leaks.join(', ')}`);
  process.exitCode = 1;
} else {
  console.log(`Supabase remoto: ${tables.length} tabelas e ${functions.length} RPCs confirmadas; RPCs privadas bloqueadas e RLS sensível sem vazamento anônimo.`);
}