import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';

const html=readFileSync(new URL('../index.html',import.meta.url),'utf8');
let groups=0;const test=(name,fn)=>{fn();groups++};

test('cadastro usa Edge Function com Turnstile',()=>{assert.match(html,/CopaProTurnstile\.submit\(SUPA_URL,SUPA_KEY,authVerification,\{action:'register'/);assert.doesNotMatch(html,/rpc\('register_with_recovery'/)});
test('senha exige oito caracteres na interface',()=>{assert.match(html,/Senha \(mín\. 8\)/);assert.match(html,/pass\.length<8/)});
test('login oferece recuperacao sem email',()=>{assert.match(html,/id="forgotPass"/);assert.match(html,/screenRecoveryAccess/)});
test('troca de senha usa Edge Function com Turnstile',()=>{assert.match(html,/action:'recover',nick,code,password:pass/);assert.doesNotMatch(html,/rpc\('reset_password_with_recovery'/)});
test('codigo precisa ser confirmado antes de continuar',()=>{assert.match(html,/id="recoverySaved"/);assert.match(html,/id="recoveryContinue"[^>]*disabled/)});
test('orientacao inclui responsavel e alerta de privacidade',()=>{assert.match(html,/peça ajuda a um responsável/);assert.match(html,/Nunca envie esse código/)});
test('clube oferece central de seguranca',()=>{assert.match(html,/id="accountSafety"/);assert.match(html,/onclick=screenAccountSafety/)});
test('rotacao retorna para a central de seguranca',()=>assert.match(html,/screenRecoveryCode\(data,'club'\)/));

console.log(`account-recovery-ui: ${groups} fluxos de recuperacao validados com sucesso`);
