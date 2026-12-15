export const FACILITIES_SCHEMA_VERSION=1;

export const FACILITY_DEFINITIONS=Object.freeze({
  training_center:{label:'Centro de Treino',icon:'CT',unlockLevel:6,maxLevel:5,levels:[
    {cost:400,minutes:30,benefit:'Treinos dão +8% XP.'},{cost:750,minutes:90,benefit:'Treinos dão +16% XP e duram 5% menos.'},{cost:1250,minutes:180,benefit:'Treinos dão +24% XP e duram 10% menos.'},{cost:1900,minutes:360,benefit:'Libera a segunda vaga de treino.'},{cost:2800,minutes:720,benefit:'Treinos dão +40% XP e duram 20% menos.'}]},
  scouting_office:{label:'Departamento de Olheiros',icon:'OL',unlockLevel:6,maxLevel:5,levels:[
    {cost:450,minutes:45,benefit:'Mostra uma faixa de potencial mais precisa.'},{cost:800,minutes:120,benefit:'Uma troca gratuita por rotação.'},{cost:1350,minutes:240,benefit:'Proteção contra azar ativa um ciclo antes.'},{cost:2050,minutes:480,benefit:'Mercado mostra 2 ofertas extras.'},{cost:3000,minutes:900,benefit:'Uma Promessa ou melhor em toda terceira peneira.'}]},
  medical_department:{label:'Departamento Médico',icon:'DM',unlockLevel:6,maxLevel:5,levels:[
    {cost:350,minutes:30,benefit:'Recuperação de condição +10%.'},{cost:700,minutes:90,benefit:'Recuperação +20% e alerta de fadiga.'},{cost:1150,minutes:180,benefit:'Uma recuperação rápida por dia.'},{cost:1750,minutes:360,benefit:'Recuperação +35% e lesões leves mais curtas.'},{cost:2550,minutes:720,benefit:'Recuperação +50%; nunca melhora força em partida.'}]},
  stadium:{label:'Estádio',icon:'ES',unlockLevel:6,maxLevel:5,levels:[
    {cost:600,minutes:60,benefit:'Capacidade 1.500 e primeiro tema da arquibancada.'},{cost:1000,minutes:180,benefit:'Capacidade 3.000 e bandeiras do clube.'},{cost:1650,minutes:360,benefit:'Capacidade 6.000 e mosaicos cosméticos.'},{cost:2450,minutes:720,benefit:'Capacidade 10.000 e túnel personalizado.'},{cost:3600,minutes:1440,benefit:'Capacidade 18.000 e fachada de campeão.'}]}
});

const CAPACITY=[500,1500,3000,6000,10000,18000];
const clone=value=>structuredClone(value);
const finite=(value,fallback=0)=>Number.isFinite(Number(value))?Number(value):fallback;
const clamp=(value,min,max)=>Math.min(max,Math.max(min,value));
const iso=value=>{const date=new Date(value);if(Number.isNaN(date.getTime()))throw new Error('invalid_time');return date.toISOString()};
const requiredId=value=>{if(!value)throw new Error('request_id_required');return String(value)};
const processed=(state,id)=>state.processedRequestIds.includes(String(id));
const mark=(state,id)=>{state.processedRequestIds=[...state.processedRequestIds,String(id)].slice(-800)};
function ledger(state,{requestId,reason,coins}){const delta=Math.round(finite(coins));if(state.wallet.coins+delta<0)throw new Error('insufficient_funds');state.wallet.coins+=delta;state.ledger.push({id:`${requestId}:${state.ledger.length}`,requestId:String(requestId),reason,coins:delta,balance:state.wallet.coins,at:new Date().toISOString()})}

export function createFacilitiesState({clubLevel=6,coins=2400,now=new Date()}={}){
  const facilities={};for(const id of Object.keys(FACILITY_DEFINITIONS))facilities[id]={level:0,completedAt:null};
  const state={schemaVersion:FACILITIES_SCHEMA_VERSION,clubLevel:clamp(Math.round(finite(clubLevel,6)),1,50),wallet:{coins:0},ledger:[],facilities,construction:{slots:1,jobs:[]},fans:{count:350,reputation:0,lastAttendance:0,totalHomeIncome:0},processedRequestIds:[],updatedAt:iso(now)};
  ledger(state,{requestId:'bootstrap',reason:'facility_test_grant',coins:Math.max(0,Math.round(finite(coins,2400)))});return state;
}

export function hydrateFacilitiesState(raw,now=new Date()){
  const base=createFacilitiesState({clubLevel:raw?.clubLevel??6,coins:0,now});if(!raw||typeof raw!=='object')return createFacilitiesState({now});const state=clone(base);
  state.wallet.coins=Math.max(0,Math.round(finite(raw.wallet?.coins)));state.ledger=Array.isArray(raw.ledger)?raw.ledger.slice(-1500):[];
  for(const id of Object.keys(state.facilities)){const level=clamp(Math.round(finite(raw.facilities?.[id]?.level)),0,FACILITY_DEFINITIONS[id].maxLevel);state.facilities[id]={level,completedAt:raw.facilities?.[id]?.completedAt??null}}
  state.construction={slots:clamp(Math.round(finite(raw.construction?.slots,1)),1,2),jobs:Array.isArray(raw.construction?.jobs)?raw.construction.jobs.filter(job=>FACILITY_DEFINITIONS[job.facilityId]):[]};
  state.fans={...state.fans,...raw.fans,count:Math.max(0,Math.round(finite(raw.fans?.count,350))),reputation:Math.max(0,Math.round(finite(raw.fans?.reputation)))};state.processedRequestIds=[...new Set(Array.isArray(raw.processedRequestIds)?raw.processedRequestIds.map(String):[])].slice(-800);state.updatedAt=iso(now);return state;
}
export const serializeFacilitiesState=state=>JSON.stringify({...state,schemaVersion:FACILITIES_SCHEMA_VERSION});

export function facilityUpgradeQuote(state,facilityId){const definition=FACILITY_DEFINITIONS[facilityId];if(!definition)throw new Error('facility_not_found');const level=state.facilities[facilityId]?.level??0;if(level>=definition.maxLevel)return{facilityId,currentLevel:level,maxed:true,nextLevel:null,cost:0,minutes:0,benefit:'Nível máximo alcançado.'};const next=definition.levels[level];return{facilityId,currentLevel:level,nextLevel:level+1,maxed:false,cost:next.cost,minutes:next.minutes,benefit:next.benefit,unlocked:state.clubLevel>=definition.unlockLevel,unlockLevel:definition.unlockLevel}}

export function startFacilityUpgrade(input,facilityId,requestId,now=new Date()){
  const id=requiredId(requestId);if(processed(input,id))return{state:input,duplicate:true,job:null};const quote=facilityUpgradeQuote(input,facilityId);if(quote.maxed)throw new Error('facility_maxed');if(!quote.unlocked)throw new Error('facility_locked');if(input.construction.jobs.length>=input.construction.slots)throw new Error('construction_slots_full');if(input.construction.jobs.some(job=>job.facilityId===facilityId))throw new Error('facility_already_upgrading');if(input.wallet.coins<quote.cost)throw new Error('insufficient_funds');
  const state=clone(input),started=new Date(now),job={id:`upgrade:${id}`,facilityId,fromLevel:quote.currentLevel,toLevel:quote.nextLevel,cost:quote.cost,benefit:quote.benefit,startedAt:started.toISOString(),completesAt:new Date(started.getTime()+quote.minutes*60000).toISOString(),cancelUntil:new Date(started.getTime()+5*60000).toISOString()};mark(state,id);ledger(state,{requestId:id,reason:`upgrade_${facilityId}_${quote.nextLevel}`,coins:-quote.cost});state.construction.jobs.push(job);state.updatedAt=iso(now);return{state,duplicate:false,job,quote}}

export function cancelFacilityUpgrade(input,jobId,requestId,now=new Date()){
  const id=requiredId(requestId);if(processed(input,id))return{state:input,duplicate:true};const job=input.construction.jobs.find(item=>item.id===jobId);if(!job)throw new Error('upgrade_job_not_found');if(new Date(now)>new Date(job.cancelUntil))throw new Error('cancel_window_closed');const state=clone(input);mark(state,id);ledger(state,{requestId:id,reason:`refund_${job.facilityId}_${job.toLevel}`,coins:job.cost});state.construction.jobs=state.construction.jobs.filter(item=>item.id!==jobId);return{state,duplicate:false,refund:job.cost}}

export function collectFacilityUpgrade(input,jobId,requestId,now=new Date()){
  const id=requiredId(requestId);if(processed(input,id))return{state:input,duplicate:true};const job=input.construction.jobs.find(item=>item.id===jobId);if(!job)throw new Error('upgrade_job_not_found');if(new Date(now)<new Date(job.completesAt))throw new Error('upgrade_not_ready');if((input.facilities[job.facilityId]?.level??0)!==job.fromLevel)throw new Error('facility_level_conflict');const state=clone(input);mark(state,id);state.facilities[job.facilityId]={level:job.toLevel,completedAt:iso(now)};state.construction.jobs=state.construction.jobs.filter(item=>item.id!==jobId);state.updatedAt=iso(now);return{state,duplicate:false,facilityId:job.facilityId,newLevel:job.toLevel,benefit:job.benefit}}

export function calculateFacilityBenefits(state){const training=state.facilities.training_center.level,scouting=state.facilities.scouting_office.level,medical=state.facilities.medical_department.level,stadium=state.facilities.stadium.level;return{
  training:{xpBonusPercent:training*8,durationDiscountPercent:[0,0,5,10,10,20][training],trainingSlots:training>=4?2:1},
  scouting:{potentialPrecision:['ampla','melhor','melhor','precisa','precisa','exata'][scouting],freeRefreshes:scouting>=2?1:0,pityCycles:scouting>=3?1:2,extraMarketOffers:scouting>=4?2:0},
  medical:{recoveryBonusPercent:[0,10,20,25,35,50][medical],fastRecoveryPerDay:medical>=3?1:0,fatigueWarning:medical>=2},
  stadium:{capacity:CAPACITY[stadium],cosmeticTier:stadium,competitiveBonus:0}
}}

export function completeFacilityMatch(input,{result='draw',home=true,requestId}){
  const id=requiredId(requestId);if(processed(input,id))return{state:input,duplicate:true};if(!['win','draw','loss'].includes(result))throw new Error('invalid_result');const state=clone(input),benefits=calculateFacilityBenefits(state),change=result==='win'?35:result==='draw'?18:8;mark(state,id);state.fans.count+=change;state.fans.reputation+=result==='win'?3:result==='draw'?1:0;const attendance=home?Math.min(benefits.stadium.capacity,Math.round(280+state.fans.count*.82)):0;const income=home?Math.max(15,Math.round(attendance*(.025+state.facilities.stadium.level*.002))):0;state.fans.lastAttendance=attendance;if(income){ledger(state,{requestId:id,reason:'home_match_income',coins:income});state.fans.totalHomeIncome+=income}return{state,duplicate:false,fansGained:change,attendance,income}}

export function auditFacilitiesEconomy(state){const calculated=state.ledger.reduce((sum,item)=>sum+Math.round(finite(item.coins)),0);return{valid:calculated===state.wallet.coins,calculated,actual:state.wallet.coins}}


