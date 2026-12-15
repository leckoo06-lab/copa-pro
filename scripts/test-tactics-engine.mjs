import assert from 'node:assert/strict';
import { autoBuildBestLineup } from '../src/domain/lineup-engine.mjs';
import { applyStylePreset, calculateTacticalProfile, compareWithOpponent, createTacticalPlan, explainPlanForChild, hydrateTacticalPlan, prepareTacticalCommand, serializeTacticalPlan, setSectorInstruction, suggestTacticalSetup, validateTacticalPlan } from '../src/domain/tactics-engine.mjs';

const positions=['GOL','ZAG','ZAG','LE','LD','VOL','MC','MC','MEI','PE','PD','ATA','ATA','ZAG','GOL'];
const players=positions.map((position,index)=>({id:`p${index}`,name:`Jogador ${index}`,position,alternativePositions:[],overall:64+index%8,pace:66+index%7,shot:55+index%12,pass:61+index%10,dribble:60+index%11,defense:['GOL','ZAG','LE','LD','VOL'].includes(position)?72:48,physical:68,condition:82,morale:78,contractMatches:8,unlocked:true,sharedMatches:7,tacticFamiliarity:{Equilibrada:80,Defensiva:72,Ofensiva:70}}));
const lineup=autoBuildBestLineup(players,'4-3-3','Equilibrada'),opponent={name:'Muralha FC',attack:69,midfield:71,defense:76,risk:18};
let groups=0;const test=(name,fn)=>{fn();groups+=1};

test('preset infantil nasce completo',()=>{const plan=createTacticalPlan('balanced');assert.deepEqual(Object.keys(plan.instructions),['defense','midfield','attack']);assert.equal(plan.instructions.attack,'mixed')});
test('estilo troca todas as instruções de uma vez',()=>{const plan=applyStylePreset(createTacticalPlan(),'offensive');assert.equal(plan.style,'offensive');assert.equal(plan.instructions.defense,'high_line')});
test('setor pode ser ajustado isoladamente',()=>{const plan=setSectorInstruction(createTacticalPlan(),'attack','wings');assert.equal(plan.instructions.attack,'wings');assert.throws(()=>setSectorInstruction(plan,'attack','inventado'),/unknown_instruction/)});
test('instruções alteram força e risco',()=>{const safe=calculateTacticalProfile(lineup,players,createTacticalPlan('defensive'));const bold=calculateTacticalProfile(lineup,players,createTacticalPlan('offensive'));assert.ok(safe.defense>bold.defense);assert.ok(bold.attack>safe.attack);assert.ok(bold.risk>safe.risk)});
test('conflitos viram aviso e não bloqueio invisível',()=>{let plan=createTacticalPlan('defensive');plan=setSectorInstruction(plan,'defense','high_line');const result=validateTacticalPlan(plan,lineup,players);assert.equal(result.valid,true);assert.ok(result.warnings.includes('defensive_high_line_conflict'))});
test('comparação separa três duelos',()=>{const profile=calculateTacticalProfile(lineup,players,createTacticalPlan());const result=compareWithOpponent(profile,opponent);assert.deepEqual(Object.keys(result.duels),['whenWeAttack','midfield','whenWeDefend']);assert.ok(result.expectedControl>=5&&result.expectedControl<=95)});
test('explicação usa frases simples e aponta cuidado',()=>{const profile=calculateTacticalProfile(lineup,players,createTacticalPlan());const matchup=compareWithOpponent(profile,{name:'Gigante',attack:95,midfield:95,defense:95});const lines=explainPlanForChild(createTacticalPlan(),matchup);assert.ok(lines.length>=5);assert.ok(lines.some(line=>line.startsWith('Cuidado:')))});
test('sugestão encontra escalação e plano válidos',()=>{const suggestion=suggestTacticalSetup(players,opponent,14);assert.equal(Object.values(suggestion.lineup.slots).filter(Boolean).length,11);assert.equal(validateTacticalPlan(suggestion.plan,suggestion.lineup,players).valid,true);assert.ok(suggestion.explanation.length>=4)});
test('sugestão é determinística',()=>{const first=suggestTacticalSetup(players,opponent,10),second=suggestTacticalSetup(players,opponent,10);assert.equal(first.lineup.formationId,second.lineup.formationId);assert.deepEqual(first.plan.instructions,second.plan.instructions)});
test('comando seguro não envia comparação nem força',()=>{const plan=createTacticalPlan(),command=prepareTacticalCommand(lineup,players,plan,14);assert.equal(command.slots.length,11);assert.equal('profile' in command,false);assert.equal('opponent' in command,false);assert.equal('risk' in command,false)});
test('hidratação descarta instrução adulterada',()=>{const restored=hydrateTacticalPlan({style:'inventado',instructions:{attack:'hack'}});assert.equal(restored.style,'balanced');assert.equal(restored.instructions.attack,'mixed')});
test('serialização preserva revisão',()=>{const plan=setSectorInstruction(createTacticalPlan(),'midfield','fast_pass');assert.equal(hydrateTacticalPlan(JSON.parse(serializeTacticalPlan(plan))).revision,2)});

console.log(`tactics-engine: ${groups} grupos de regras validados com sucesso`);
