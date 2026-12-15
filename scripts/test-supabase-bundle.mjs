import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';

const generator=readFileSync(new URL('./build-supabase-bundle.mjs',import.meta.url),'utf8');
const bundle=readFileSync(new URL('../supabase/APLICAR-07-A-17.sql',import.meta.url),'utf8');
const order=[...generator.matchAll(/'((?:0[7-9]|1[0-7])-[^']+\.sql)'/g)].map(match=>match[1]);
assert.deepEqual(order.map(file=>file.slice(0,2)),['07','08','09','10','11','12','13','14','15','16','17']);
assert.match(generator,/Faça backup/);
assert.match(generator,/arquivo INTEIRO/);
assert.match(generator,/APLICAR-07-A-17\.sql/);
assert.doesNotMatch(bundle,/^\+(?:--|select\b)/m,'o pacote não pode conter marcadores de diff');
assert.match(bundle,/^-- FIM DO PACOTE$/m);
assert.match(bundle,/^select 'COPA_PRO_CAMADAS_07_A_17_APLICADAS' as status;$/m);
console.log('supabase-bundle: ordem 07–17 e avisos de aplicação validados com sucesso');
