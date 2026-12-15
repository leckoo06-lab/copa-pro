import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';

const html=readFileSync(new URL('../index.html',import.meta.url),'utf8');
const shell=readFileSync(new URL('../copa-pro-shell.css',import.meta.url),'utf8');
const online=readFileSync(new URL('../copa-pro-online.css',import.meta.url),'utf8');
let groups=0;const test=(name,fn)=>{fn();groups++};

test('foco visivel cobre controles principais e modulos',()=>{assert.match(html,/:where\(button,a,input,select,textarea,\[tabindex\]\):focus-visible/);assert.match(shell,/:where\(button, a, input, select, textarea, \[tabindex\]\):focus-visible/)});
test('campos e codigos podem ser selecionados',()=>{assert.match(html,/input,textarea,select,\.friend-code\{user-select:text/);assert.match(online,/\.friend-code\{user-select:text/)});
test('acoes compactas preservam alvo de toque',()=>assert.match(online,/\.facility-card \.system-action[^}]*min-height:44px/));
test('avisos dinamicos sao anunciados',()=>{assert.match(html,/setAttribute\('role','status'\)/);assert.match(html,/role="alert" aria-live="assertive"/)});
test('dialogos recebem semantica, foco e escape',()=>{assert.match(html,/function activateDialog/);assert.match(html,/aria-modal/);assert.match(html,/event\.key==='Escape'/);assert.match(html,/event\.key!=='Tab'/)});
test('tutorial pode ser pulado por escape sem prender estado',()=>assert.match(html,/activateDialog\(layer,'\.tutorial-card',\(\)=>finishTutorial\(false\)\)/));
test('presenca acompanha entrada, aba oculta e logout',()=>{assert.match(html,/touch_social_presence/);assert.match(html,/visibilitychange/);assert.match(html,/pagehide/);assert.match(html,/await setSocialPresence\(false\)/)});
test('script de produto e empacotavel como modulo',()=>assert.match(html,/<script type="module" src="\/copa-pro-online-ui\.js"><\/script>/));

test('zoom do navegador permanece disponível',()=>{assert.doesNotMatch(html,/user-scalable=no|maximum-scale=1/)});
test('documento principal declara estrutura e idioma',()=>{assert.match(html,/^<!doctype html>/i);assert.match(html,/<html lang="pt-BR">/);assert.match(html,/<head>/);assert.match(html,/<body>/)});

console.log(`accessibility-presence: ${groups} contratos de uso inclusivo validados com sucesso`);
