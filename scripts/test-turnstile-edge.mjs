import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
const source=readFileSync(new URL('../supabase/functions/account-access/index.ts',import.meta.url),'utf8');
const {createHandler}=await import('data:text/javascript;base64,'+Buffer.from(source).toString('base64'));
const origin='https://copa-pro.leckoo06.workers.dev';
const code='AB12-CD34-EF56-7890';
const defaults={action:'register',nick:'CraqueTest',password:'password-test',token:'test-token'};
let groups=0;
async function test(name,fn){await fn();groups++;}
function setup({verdict={success:true,hostname:new URL(origin).hostname,action:'register'},allowed=true,rpcOK=true,rpcData=code,missingSecret=false,networkError=false}={}){
  const calls=[];
  const handler=createHandler({env:name=>missingSecret?undefined:({TURNSTILE_SECRET_KEY:'test-secret',SUPABASE_URL:'https://test.supabase.co',SUPABASE_SERVICE_ROLE_KEY:'test-service'})[name],
    fetcher:async(url,options)=>{calls.push({url,...options,body:JSON.parse(options.body)});if(networkError)throw Error('private database detail');
      return new Response(JSON.stringify(url.includes('siteverify')?verdict:url.includes('consume_account_access_attempt')?allowed:rpcData),{status:url.includes('/rpc/')&&!url.includes('consume_')&&!rpcOK?400:200});}});
  const request=(body=defaults,method='POST',customOrigin=origin)=>handler(new Request('https://test/functions/v1/account-access',{method,headers:{origin:customOrigin,'content-type':'application/json'},...(method==='POST'?{body:JSON.stringify(body)}:{})}));
  return {request,handler,calls};
}
await test('registro verifica token antes de limite e RPC',async()=>{const s=setup();const r=await s.request();assert.equal(r.status,200);assert.deepEqual(await r.json(),{recoveryCode:code});assert.equal(r.headers.get('cache-control'),'no-store');assert.equal(s.calls.length,3);assert.match(s.calls[0].url,/siteverify$/);assert.match(s.calls[1].url,/consume_account_access_attempt$/);assert.match(s.calls[2].url,/register_with_recovery$/);assert.equal(s.calls[1].body.p_nick,'craquetest');assert.equal(s.calls[2].headers.apikey,'test-service');assert.equal(s.calls[0].body.secret,'test-secret');});
await test('recuperacao usa assinatura correta',async()=>{const s=setup({verdict:{success:true,hostname:new URL(origin).hostname,action:'recover'}});const r=await s.request({...defaults,action:'recover',code:code.toLowerCase()});assert.equal(r.status,200);assert.match(s.calls[2].url,/reset_password_with_recovery$/);assert.equal(s.calls[2].body.p_code,code);});
for(const verdict of [{success:false},{success:true,hostname:'attacker.test',action:'register'},{success:true,hostname:new URL(origin).hostname,action:'recover'}])await test('token falso, hostname ou acao errada bloqueia antes do banco',async()=>{const s=setup({verdict});assert.equal((await s.request()).status,403);assert.equal(s.calls.length,1);});
for(const body of [{...defaults,token:''},{...defaults,token:'x'.repeat(2049)},{...defaults,action:'arbitrary_rpc'},{...defaults,nick:'bad nick'},{...defaults,password:'short'},{...defaults,password:'😀'.repeat(20)},{...defaults,action:'recover',code:'invalid'},null])await test('payload invalido nao acessa servidor externo',async()=>{const s=setup();assert.equal((await s.request(body)).status,400);assert.equal(s.calls.length,0);});
await test('body grande rejeitado pelo tamanho real',async()=>{const s=setup();assert.equal((await s.request({...defaults,extra:'x'.repeat(9000)})).status,413);assert.equal(s.calls.length,0);});
await test('preflight permitido sem consumir token',async()=>{const s=setup();const r=await s.request(null,'OPTIONS');assert.equal(r.status,204);assert.equal(r.headers.get('access-control-allow-origin'),origin);assert.equal(s.calls.length,0);});
await test('origem estranha e GET rejeitados',async()=>{const s=setup();assert.equal((await s.request(defaults,'POST','https://attacker.test')).status,403);assert.equal((await s.request(null,'GET')).status,405);assert.equal(s.calls.length,0);});
await test('limite bloqueia a mutacao',async()=>{const s=setup({allowed:false});assert.equal((await s.request()).status,429);assert.equal(s.calls.length,2);});
await test('segredo ausente falha fechado',async()=>{const s=setup({missingSecret:true});assert.equal((await s.request()).status,503);assert.equal(s.calls.length,0);});
await test('rede indisponivel nao expõe erro interno',async()=>{const s=setup({networkError:true});const r=await s.request();assert.equal(r.status,503);assert.deepEqual(await r.json(),{error:'temporarily_unavailable'});});
await test('erro de recuperacao e generico',async()=>{const s=setup({verdict:{success:true,hostname:new URL(origin).hostname,action:'recover'},rpcOK:false,rpcData:{message:'private user data'}});const r=await s.request({...defaults,action:'recover',code});assert.equal(r.status,400);assert.deepEqual(await r.json(),{error:'recovery_invalid'});assert.equal(s.calls.length,3);});
await test('resposta inesperada nao chega ao cliente',async()=>{const s=setup({rpcData:{secret:'hidden'}});const r=await s.request();assert.equal(r.status,503);assert.doesNotMatch(await r.text(),/hidden/);});
await test('JSON malformado rejeitado',async()=>{const s=setup();const r=await s.handler(new Request('https://test',{method:'POST',headers:{origin,'content-type':'application/json'},body:'{'}));assert.equal(r.status,400);assert.equal(s.calls.length,0);});
console.log(`turnstile-edge: ${groups} cenarios de handler aprovados (dependencias simuladas)`);
