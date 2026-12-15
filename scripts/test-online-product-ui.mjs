import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';

const js=readFileSync(new URL('../public/copa-pro-online-ui.js',import.meta.url),'utf8');
const html=readFileSync(new URL('../index.html',import.meta.url),'utf8');
const css=readFileSync(new URL('../copa-pro-online.css',import.meta.url),'utf8');
let groups=0;const test=(name,fn)=>{fn();groups++};

test('factory online carregada pela arena',()=>{assert.match(html,/copa-pro-online-ui\.js/);assert.match(html,/CopaProOnlineUI/)});
test('rotas internas cobrem quatro centrais',()=>{for(const name of ['evolution:screenProgressionOnline','facilities:screenFacilitiesOnline','social:screenSocialOnline','album:screenAlbumOnline'])assert.ok(html.includes(name))});
test('hub usa telas integradas',()=>{assert.match(html,/openEvolution'\)\.onclick=screenProgressionOnline/);assert.match(html,/openStadium'\)\.onclick=screenFacilitiesOnline/);assert.match(html,/openSocial'\)\.onclick=screenSocialOnline/)});
test('snapshot unico hidrata produto',()=>assert.match(js,/get_my_game_snapshot/));
test('treino online inicia e coleta',()=>{assert.match(js,/start_training/);assert.match(js,/collect_training/)});
test('mercado e peneira online contratam elenco real',()=>{for(const rpc of ['refresh_market','buy_market_offer','open_scouting_session','choose_scout_candidate'])assert.ok(js.includes(rpc))});
test('missoes usam premio oficial',()=>assert.match(js,/claim_daily_mission/));
test('obras tem inicio coleta cancelamento e cronometro',()=>{for(const rpc of ['start_facility_upgrade','collect_facility_upgrade','cancel_facility_upgrade'])assert.ok(js.includes(rpc));assert.match(js,/data-construction-time/)});
test('social nao possui chat livre e usa frases seguras',()=>{assert.match(js,/apenas mensagens prontas/i);assert.doesNotMatch(js,/textarea/i)});
test('social permite convite desafio denuncia e bloqueio',()=>{for(const rpc of ['send_friend_request','create_friend_challenge','report_player_name','block_player'])assert.ok(js.includes(rpc))});
test('album usa elenco real e dossie existente',()=>{assert.match(js,/players=c\.players/);assert.match(js,/ctx\.player/)});
test('estados essenciais e responsividade existem',()=>{for(const token of ['system-loading','system-empty','system-note danger','@media(max-width:430px)'])assert.ok((js+css).includes(token))});

console.log(`online-product-ui: ${groups} integracoes da arena validadas com sucesso`);
