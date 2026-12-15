import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
const sql=readFileSync(new URL('../supabase/23-partidas-autorizacao.sql',import.meta.url),'utf8');
const baseline=JSON.parse(readFileSync(new URL('./fixtures/match-access-before23.json',import.meta.url),'utf8'));
const definitions=[...sql.matchAll(/CREATE OR REPLACE FUNCTION[\s\S]*?\$function\$[\s\S]*?\$function\$/g)].map(m=>m[0]);
assert.equal(definitions.length,4);
for(const [i,old] of baseline.entries()){
  const original=old.definition.split('$function$')[1];
  const updated=definitions[i].split('$function$')[1];
  const club=old.signature.includes('resolve_expired')?'v_club':'cid';
  const row=club==='v_club'?'v_match':'m';
  const guard=`if ${club} is null then raise exception 'club_missing'; end if;`;
  assert.ok(updated.indexOf(guard)>updated.indexOf('from public.clubs'));
  assert.ok(updated.indexOf(guard)<updated.indexOf('from public.season_matches'));
  const member=`${row}.id is null or (${club}=${row}.home_club_id or ${club}=${row}.away_club_id) is not true`;
  assert.ok(updated.includes(member));
  const oldMember=club==='v_club'?'v_match.id is null or v_club not in(v_match.home_club_id,v_match.away_club_id)':'m.id is null or cid not in (m.home_club_id,m.away_club_id)';
  assert.equal(updated.replace('\n  '+guard,'').replace(member,oldMember),original,'Only access checks may change');
  for(const source of [original,updated])assert.ok(sql.includes(createHash('md5').update(source).digest('hex')));
}
assert.doesNotMatch(sql,/\b(?:grant|revoke|drop|truncate)\s+(?:execute|all|table|function)/i);
assert.match(sql,/definition_changed/);assert.match(sql,/PARTIDAS_ACESSO_CORRIGIDO_OK/);
console.log('match-access-sql: quatro funcoes, protecao contra divergencia e regras de jogo preservadas');
