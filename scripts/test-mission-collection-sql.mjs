import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
const sql=readFileSync(new URL('../supabase/24-missoes-coleta-atomica.sql',import.meta.url),'utf8').replace(/\r/g,'');
const old=readFileSync(new URL('./fixtures/collect-mission-before24.sql',import.meta.url),'utf8').replace(/\r/g,'').split('$function$')[1];
const corrected=sql.split('$function$')[1];
assert.equal(corrected,old.replace('; newxp int;',';')
  .replace('where profile_id=me;','where profile_id=me for update;')
  .replace('  select xp into newxp from public.profiles where id=me;\n  newxp := newxp + d.xp;\n','')
  .replace('xp=newxp, level=public.level_for_xp(newxp)','xp=xp + d.xp, level=public.level_for_xp(xp + d.xp)'));
for(const body of [old,corrected])assert.ok(sql.includes(createHash('md5').update(body).digest('hex')));
assert.equal((sql.match(/CREATE OR REPLACE FUNCTION/g)||[]).length,1);
assert.match(sql,/RETURNS public\.profiles/);
assert.match(sql,/SECURITY DEFINER\s+SET search_path TO 'public'/);
assert.doesNotMatch(sql,/\b(?:grant|revoke|drop|truncate|alter table)\b/i);
assert.match(sql,/definition_changed/);
assert.match(sql,/commit;\s+select 'MISSOES_COLETA_ATOMICA_OK'/);
console.log('mission-collection-sql: lock, incremento atomico, hashes e escopo preservados');
