import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import vm from 'node:vm';

const context={window:{},AbortSignal};
vm.runInNewContext(readFileSync(new URL('../public/copa-pro-turnstile.js',import.meta.url),'utf8'),context);
const api=context.window.CopaProTurnstile;
const canonical='AB12-CD34-EF56-7890';
const accepted=[canonical,'AB12CD34EF567890','ab12cd34ef567890','ab12-cd34-ef56-7890','  AB12CD34EF567890  ','\nAB12-CD34-EF56-7890\r\n'];
for(const value of accepted)assert.equal(api.normalizeRecoveryCode(value),canonical);
for(const value of ['',null,undefined,123,'AB12CD34EF56789','AB12CD34EF5678900','GB12CD34EF567890','AB12-CD34EF56-7890','AB12_CD34_EF56_7890','AB12 CD34 EF56 7890','AB12—CD34—EF56—7890'])assert.equal(api.normalizeRecoveryCode(value),null);

// Exercise the real client with the unchanged Edge handler (external services mocked).
const edgeSource=readFileSync(new URL('../supabase/functions/account-access/index.ts',import.meta.url),'utf8');
const {createHandler}=await import('data:text/javascript;base64,'+Buffer.from(edgeSource).toString('base64'));
let mutations=0,tokens=0,resets=0,requests=0;
const handler=createHandler({env:name=>({TURNSTILE_SECRET_KEY:'test-secret',SUPABASE_URL:'https://test.supabase.co',SUPABASE_SERVICE_ROLE_KEY:'test-service'})[name],fetcher:async(url,options)=>{
  if(url.includes('siteverify'))return Response.json({success:true,hostname:'copa-pro.leckoo06.workers.dev',action:'recover'});
  if(url.includes('consume_account_access_attempt'))return Response.json(true);
  assert.match(url,/reset_password_with_recovery$/);
  assert.equal(JSON.parse(options.body).p_code,canonical);mutations++;
  return Response.json(canonical);
}});
context.fetch=async(url,options)=>{requests++;assert.equal(JSON.parse(options.body).code,canonical);return handler(new Request(url,{...options,headers:{...options.headers,origin:'https://copa-pro.leckoo06.workers.dev'}}));};
const widget={take:()=>{tokens++;return 'test-token'},reset:()=>resets++};
for(const code of accepted){const payload={action:'recover',nick:'qatest',password:'test-pass-123',code};assert.equal(await api.submit('https://test.supabase.co','test-public',widget,payload),canonical);assert.equal(payload.code,code);}
assert.equal(mutations,accepted.length);assert.equal(resets,accepted.length);
await assert.rejects(()=>api.submit('https://test.supabase.co','test-public',widget,{action:'recover',code:'bad'}),/invalid_recovery_format/);
assert.equal(tokens,accepted.length);assert.equal(requests,accepted.length);
const html=readFileSync(new URL('../index.html',import.meta.url),'utf8');
assert.match(html,/normalizeRecoveryCode\(document\.getElementById\('recoverCode'\)\.value\)/);
assert.match(html,/id="recoverCode" maxlength="64"/);
assert.match(html,/com ou sem hífens/);
assert.doesNotMatch(html,/O código deve ter quatro blocos/);
console.log('recovery-code-format: formatos com/sem hifens, caixa, colagem, invalidos e compatibilidade cliente/Edge aprovados');
