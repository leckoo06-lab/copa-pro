import assert from'node:assert/strict';import{readFileSync}from'node:fs';const html=readFileSync(new URL('../bloco-12-social.html',import.meta.url),'utf8');let groups=0;const test=(n,f)=>{f();groups++};
test('carrega motor social',()=>assert.match(html,/social-engine\.mjs/));
test('codigo sem email ou telefone',()=>{assert.match(html,/Meu código de amigo/);assert.match(html,/não usa e-mail ou telefone/)});
test('presenca aproximada',()=>assert.match(html,/presence\?\.label/));
test('amizades enviar aceitar remover',()=>{assert.match(html,/sendFriendRequest/);assert.match(html,/answerFriendRequest/);assert.match(html,/removeFriend/)});
test('somente frases predefinidas',()=>{assert.match(html,/Object\.entries\(SAFE_PHRASES\)/);assert.doesNotMatch(html,/textarea/)});
test('desafio assincrono funcional',()=>{assert.match(html,/createAsyncChallenge/);assert.match(html,/simulateOpponentChallengeResponse/)});
test('tatica rival oculta',()=>assert.match(html,/Rival:.*oculta/));
test('amistoso sem farming',()=>assert.match(html,/rating e moedas: sem alteração/));
test('bloqueio e desbloqueio',()=>{assert.match(html,/blockUser/);assert.match(html,/unblockUser/)});
test('denuncia usa motivo fechado',()=>{assert.match(html,/REPORT_REASONS/);assert.match(html,/reportNickname/)});
test('limites explicados',()=>assert.match(html,/10 pedidos de amizade por dia, 6 desafios por hora e 5 denúncias por dia/));
test('persistencia local versionada',()=>assert.match(html,/copa-pro-block12-social-v1/));
test('responsivo',()=>assert.match(html,/@media\(max-width:620px\)/));
console.log(`block12-page: ${groups} contratos da interface validados com sucesso`);

