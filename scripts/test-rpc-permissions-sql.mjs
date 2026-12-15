import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const sql = readFileSync(new URL('../supabase/18-permissoes-rpc.sql', import.meta.url), 'utf8');

assert.match(sql, /from public,anon,authenticated;/i);
assert.match(sql, /public\.handle_new_user\(\)[\s\S]*from public,anon,authenticated;/i);
assert.match(sql, /public\.get_my_friend_challenges\(\)[\s\S]*to authenticated;/i);
assert.match(sql, /public\.valid_tactical_instructions\(jsonb\)[\s\S]*from public,anon,authenticated;/i);
assert.match(sql, /public\.register_with_recovery\(text,text\),[\s\S]*public\.reset_password_with_recovery\(text,text,text\)[\s\S]*to anon;/i);
assert.doesNotMatch(sql, /public\.rotate_my_recovery_code\(\)[\s\S]{0,120}to anon/i);
assert.doesNotMatch(sql, /grant execute on function[\s\S]*public\.register\(text,text\)/i);
assert.match(sql, /public\.record_cup_win\(\)[\s\S]*from public,anon,authenticated;/i);
assert.doesNotMatch(sql, /public\.record_cup_win\(\)[\s\S]{0,400}to authenticated/i);
assert.match(sql, /COPA_PRO_CAMADA_18_PERMISSOES_APLICADA/);

console.log('rpc-permissions-sql: superfície anônima, autenticada e interna validada.');
