import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';

const html=readFileSync(new URL('../index.html',import.meta.url),'utf8');
let groups=0;const test=(name,fn)=>{fn();groups++};

test('intervalo possui status próprio',()=>assert.match(html,/m\.status==='halftime'\)return 'Intervalo: decidir'/));
test('partida no intervalo abre prancheta',()=>assert.match(html,/screenHalftimeSeasonMatch\(m\)/));
test('lances do primeiro tempo são carregados',()=>{assert.match(html,/from\('match_events'\)/);assert.match(html,/matchEventText/)});
test('decisão tem três mentalidades',()=>{for(const mode of ['attack','balance','defend'])assert.ok(html.includes(`data-half-mentality="${mode}"`))});
test('táticas respeitam nível do clube',()=>assert.match(html,/tactics=\[\['Defensiva',2\]/));
test('substituição é opcional e completa',()=>{assert.match(html,/halfOut/);assert.match(html,/halfIn/);assert.match(html,/Escolha quem sai e quem entra/)});
test('decisão usa idempotência e servidor',()=>{assert.match(html,/submit_halftime_decision/);assert.match(html,/p_request_id:crypto\.randomUUID\(\)/)});
test('partida expirada tenta resolução segura',()=>assert.match(html,/resolve_expired_halftime/));
test('realtime também observa a tela de intervalo',()=>assert.match(html,/champ-hero,\.online-halftime/));

console.log(`championship-ui: ${groups} contratos do intervalo online validados com sucesso`);
