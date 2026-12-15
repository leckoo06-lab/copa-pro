import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';

const lineup=readFileSync(new URL('../bloco-6-elenco.html',import.meta.url),'utf8');
const tactics=readFileSync(new URL('../bloco-8-taticas.html',import.meta.url),'utf8');
const bridge=readFileSync(new URL('../copa-pro-bridge.js',import.meta.url),'utf8');
const main=readFileSync(new URL('../index.html',import.meta.url),'utf8');
let groups=0;const test=(name,fn)=>{fn();groups++};
const roster=source=>new Map([...source.matchAll(/make\('(p\d+)','([^']+)'/g)].map(m=>[m[1],m[2]]));

test('IDs legados significam o mesmo atleta',()=>{
  const a=roster(lineup),b=roster(tactics);
  for(const [id,name] of a)assert.equal(b.get(id),name,`${id} divergiu entre Elenco e Táticas`);
});
test('dois editores leem nivel real do clube',()=>{assert.match(lineup,/linkedClub\?\.level/);assert.match(tactics,/linkedClub\?\.level/)});
test('dois editores leem jogadores reais',()=>{assert.match(lineup,/linkedClub\.players\.map/);assert.match(tactics,/linkedClub\.players\.map/)});
test('save antigo migra por nome',()=>{assert.match(lineup,/migrateLinkedLineup/);assert.match(tactics,/migrateLinkedLineup/)});
test('ponte marca sincronizacao pendente',()=>{assert.match(bridge,/markServerSync\('identity'\)/);assert.match(bridge,/markServerSync\(page\.includes\('taticas'\)/)});
test('arena envia escalação v2 ao servidor',()=>{assert.match(main,/syncBridgeChangesToServer/);assert.match(main,/save_lineup_v2/)});
test('arena envia instrucoes por setor ao servidor',()=>{assert.match(main,/save_tactical_plan/);assert.match(main,/p_instructions:plan\.instructions/)});
test('sincronizacao acontece antes do campeonato',()=>assert.ok(main.indexOf('await syncBridgeChangesToServer();')<main.indexOf('await ensureChampionshipMembership();')));

console.log(`bridge-integration: ${groups} contratos de sincronizacao validados com sucesso`);
