import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';

const html=readFileSync(new URL('../index.html',import.meta.url),'utf8');
const shell=readFileSync(new URL('../copa-pro-shell.js',import.meta.url),'utf8');
let groups=0;const test=(name,fn)=>{fn();groups++};

test('campeonato nao inventa rivais quando servidor falha',()=>{assert.doesNotMatch(html,/function demoChampionship/);assert.doesNotMatch(html,/Classificação de demonstração|Modo demonstração ativo/)});
test('campeonato indisponivel preserva dados e permite tentar de novo',()=>{assert.match(html,/function unavailableChampionship/);assert.match(html,/Seu progresso não foi alterado/);assert.match(html,/id="retryChampionship"/)});
test('ranking tem erro e vazio honestos',()=>{assert.match(html,/id="retryRanking"/);assert.match(html,/temporada está formando a primeira rodada/)});
test('missoes nao viram lista falsa quando consulta falha',()=>{assert.match(html,/loadError=true/);assert.match(html,/id="retryMissions"/)});
test('assinatura sem consumidor foi removida',()=>{assert.doesNotMatch(html,/rankSub/);assert.doesNotMatch(html,/refreshLeaderboard/)});
test('shell retorna ao produto online para areas persistentes',()=>{for(const route of ['screen=home','screen=squad','screen=play','screen=club','screen=rank','screen=album','screen=evolution','screen=facilities','screen=social'])assert.ok(shell.includes(route))});
test('editores especializados continuam disponiveis',()=>{assert.match(shell,/bloco-8-taticas\.html/);assert.match(shell,/bloco-2-estudio\.html/)});

console.log(`online-error-states: ${groups} contratos de falha honesta validados com sucesso`);
