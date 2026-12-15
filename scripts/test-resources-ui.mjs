import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import vm from 'node:vm';
const source=readFileSync(new URL('../public/copa-pro-resources.js',import.meta.url),'utf8');
const html=readFileSync(new URL('../index.html',import.meta.url),'utf8');
const css=readFileSync(new URL('../public/copa-pro-resources.css',import.meta.url),'utf8');
const nodes=new Map(),timers=new Map();let clockId=0,output='',uid='user-1',clubId='club-1',walletError=false,ledgerError=false,missingWallet=false,release=null,pause=false;
const requests=[],navigation=[];
const now=Date.now(),profile={id:uid,coins:999,energy:2,energy_max:5,last_energy:new Date(now-15*60000).toISOString()};
const wallet={club_id:clubId,coins:500,updated_at:new Date(now).toISOString()};
function answer(table){return table==='profiles'?{data:profile}:table==='club_wallets'?{data:missingWallet?null:wallet,error:walletError?{message:'offline'}:null}:{data:[{id:'entry-1',reason:'market_signing',coins_delta:-100,balance_coins:500,created_at:new Date(now).toISOString()}],error:ledgerError?{message:'ledger offline'}:null};}
function from(table){const q={table,filters:[]};requests.push(q);const result=()=>pause?new Promise(resolve=>{release=()=>resolve(answer(table));}):Promise.resolve(answer(table));return {select(fields){q.fields=fields;return this},eq(key,value){q.filters.push([key,value]);return this},order(){return this},limit(n){q.limit=n;return this},maybeSingle:result,then(ok,bad){return result().then(ok,bad)}};}
const document={getElementById:id=>nodes.get(id)||null};
const context={window:{},document,Date,console,setInterval:fn=>{timers.set(++clockId,fn);return clockId},clearInterval:id=>timers.delete(id)};
vm.runInNewContext(source,context);
const {energyState,amount}=context.window.CopaProResourceRules;
const baseline={energy:2,energy_max:5,last_energy:new Date(0).toISOString()};
assert.equal(energyState(baseline,15*60000).current,2);
assert.equal(energyState(baseline,30*60000).current,3);
assert.equal(energyState(baseline,300*60000).current,5);
assert.equal(energyState(baseline,300*60000).nextMs,0);
assert.equal(energyState(baseline,-10000).current,2);
assert.equal(energyState({...baseline,last_energy:'invalid'},0).nextMs,null);
assert.equal(energyState(null),null);assert.equal(energyState({...baseline,energy_max:0}),null);
assert.equal(amount(null),'—');assert.equal(amount(undefined),'—');assert.equal(amount(0),'0');
const escape=value=>String(value).replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
let ui;
const ctx={client:()=>({from}),user:()=>uid,club:()=>({id:clubId,bonus_coins:77777}),escape,
  frame(active,body){output=body;nodes.clear();for(const id of ['proEnergy','proGolions','proEnergyValue','proGolionsValue',...Array.from(body.matchAll(/id="([^"]+)"/g),m=>m[1])])nodes.set(id,{textContent:id==='proGolionsValue'?'— GL':'',addEventListener(type,fn){this['on'+type]=fn}});ui.bind();},
  back:()=>navigation.push('club'),missions:()=>navigation.push('missions'),progression:()=>navigation.push('progression'),championship:()=>navigation.push('championship'),facilities:()=>navigation.push('facilities')};
ui=context.window.CopaProResources(ctx);
const flush=()=>new Promise(resolve=>setImmediate(resolve));
ctx.frame('home','');await flush();
assert.equal(nodes.get('proGolionsValue').textContent,'500 GL','header uses only official wallet, not profile or local bonuses');
assert.ok(nodes.get('proEnergy').onclick);assert.ok(nodes.get('proGolions').onclick);
await nodes.get('proGolions').onclick();await flush();
assert.match(output,/500 <small>GL/);assert.match(output,/999 créditos/);assert.match(output,/-100 GL/);assert.doesNotMatch(output,/77777/);
nodes.get('financeMissions').onclick();nodes.get('financeGames').onclick();nodes.get('financeStadium').onclick();assert.deepEqual(navigation,['progression','championship','facilities']);
for(const req of requests){assert.ok(req.filters.some(([key,value])=>key===(req.table==='profiles'?'id':'club_id')&&value===(req.table==='profiles'?uid:clubId)));}
assert.equal(requests.find(r=>r.table==='wallet_ledger').limit,20);
ledgerError=true;await ui.finances();await flush();assert.match(output,/extrato está indisponível/);assert.match(output,/500 <small>GL/);ledgerError=false;
walletError=true;await ui.finances();await flush();assert.match(output,/saldo não foi substituído por zero/);assert.equal(nodes.get('proGolionsValue').textContent,'— GL');walletError=false;
missingWallet=true;await ui.finances();await flush();assert.match(output,/Não foi possível consultar/);missingWallet=false;
await ui.energy();await flush();assert.equal(nodes.get('energyTotal').textContent,'2 / 5');assert.match(output,/não está disponível/);assert.equal(timers.size,1);nodes.get('energyMissions').onclick();assert.equal(navigation.at(-1),'missions');
ctx.frame('home','');await flush();assert.equal(timers.size,0,'navigation stops countdown');
// Delayed response from an old account must never populate a new account's header.
const delayed=[];ctx.client=()=>({from(table){return {select(){return this},eq(){return this},maybeSingle(){return new Promise(resolve=>delayed.push(()=>resolve(answer(table))))}}}});
ctx.frame('home','');uid='user-2';clubId='club-2';ui.stop();delayed.forEach(resolve=>resolve());await flush();assert.equal(nodes.get('proGolionsValue').textContent,'— GL');
assert.doesNotMatch(source,/\.rpc\(|\.insert\(|\.update\(|\.delete\(|localStorage|service_role/);
assert.match(html,/id="proEnergy" aria-label=/);assert.match(html,/id="proGolions" aria-label=/);
const top=html.split('function proTop()')[1].split('function proNav')[0];assert.doesNotMatch(top,/p\.coins|bonus_coins/);
assert.match(html,/getResourceUI\(\)\.bind\(\)/);assert.match(css,/focus-visible/);assert.match(css,/min-height:44px/);
assert.match(readFileSync(new URL('../public/sw.js',import.meta.url),'utf8'),/copa-pro-resources\.js/);
console.log('resources-ui: official wallet, energy forecast, navigation, ledger, errors, account race and read-only contract passed');
