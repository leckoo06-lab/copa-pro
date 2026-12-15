import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import vm from 'node:vm';
const source=readFileSync(new URL('../public/copa-pro-turnstile.js',import.meta.url),'utf8');
let options,removed=0,resets=0,observed,fetches=0;
const container={isConnected:true};
const context={window:{turnstile:{render:(element,opts)=>{assert.equal(element,container);options=opts;return 'widget';},remove:()=>removed++,reset:()=>resets++}},document:{body:{}},MutationObserver:class {constructor(fn){observed=fn}observe(){}disconnect(){}},AbortSignal,
  fetch:async(url,request)=>{fetches++;assert.match(url,/functions\/v1\/account-access$/);assert.equal(JSON.parse(request.body).token,'token-2');return new Response(JSON.stringify({recoveryCode:'AB12-CD34-EF56-7890'}));}};
vm.runInNewContext(source,context);
const api=context.window.CopaProTurnstile,reports=[];
const widget=api.mount(container,'register',message=>reports.push(message));
await Promise.resolve();
assert.equal(options.action,'register');assert.equal(options.sitekey,'0x4AAAAAAEkrfbGju33XCCi-');
assert.throws(()=>widget.take(),/verification_required/);
options.callback('token-1');assert.equal(widget.take(),'token-1');assert.throws(()=>widget.take(),/verification_required/);
options.callback('expired');options['expired-callback']();assert.throws(()=>widget.take(),/verification_required/);
options.callback('token-2');assert.equal(await api.submit('https://test','public-key',widget,{action:'register'}),'AB12-CD34-EF56-7890');assert.equal(resets,1);assert.equal(fetches,1);
await assert.rejects(()=>api.submit('https://test','public-key',widget,{}),/verification_required/);assert.equal(fetches,1);
options.callback('token-2');context.fetch=async()=>{throw Error('network')};await assert.rejects(()=>api.submit('https://test','public-key',widget,{}),/network/);assert.equal(resets,2);
options.callback('last');container.isConnected=false;observed();assert.equal(removed,1);assert.throws(()=>widget.take(),/verification_required/);widget.dispose();assert.equal(removed,1);
assert.doesNotMatch(source,/service_role|TURNSTILE_SECRET_KEY|\.rpc\(/);
const html=readFileSync(new URL('../index.html',import.meta.url),'utf8');
assert.match(html,/mountAuthVerification\('recover','recoverErr'\)/);
assert.match(html,/mountAuthVerification\('register','aerr'\)/);
assert.match(html,/if\(authBusy\)return/);
// Parse every classic inline script to catch syntax regressions in the large legacy page.
for(const match of html.matchAll(/<script(?:\s[^>]*)?>([\s\S]*?)<\/script>/g))if(match[1].trim())new vm.Script(match[1]);
console.log('turnstile-client: consumo unico, expiracao, falha, limpeza, montagem e sintaxe aprovados');
