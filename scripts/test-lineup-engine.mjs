import assert from 'node:assert/strict';
import { assignPlayer, autoBuildBestLineup, calculateTeamMetrics, changeFormation, createLineupState, formationSlots, hydrateLineupState, positionFit, prepareLineupCommand, serializeLineupState, setLineupRole, setTactic, unlockedFormations, validateLineup } from '../src/domain/lineup-engine.mjs';

const positions=['GOL','ZAG','ZAG','LE','LD','VOL','MC','MC','MEI','PE','PD','ATA','ATA','ZAG'];
const players=positions.map((position,index)=>({
  id:`p${index+1}`,name:`Jogador ${index+1}`,position,alternativePositions:position==='MEI'?['MC']:[],overall:60+index,
  pace:55+index,shot:48+index,pass:52+index,dribble:50+index,defense:position==='GOL'||position==='ZAG'?75:45,physical:62,
  condition:index===13?0:85,morale:80,contractMatches:5,unlocked:true,leadership:index===5?90:50,sharedMatches:8,
  tacticFamiliarity:{Equilibrada:80,Ofensiva:65,Defensiva:70,'Contra-ataque':60,Pressão:55}
}));

let groups=0;const test=(name,fn)=>{fn();groups+=1};

test('formações respeitam nível',()=>{assert.deepEqual(unlockedFormations(1),['4-3-3']);assert.ok(unlockedFormations(10).includes('3-5-2'));assert.equal(formationSlots('4-3-3').length,11)});
test('compatibilidade distingue posição natural e improviso',()=>{assert.equal(positionFit(players[1],'ZAG'),1);assert.equal(positionFit(players[1],'VOL'),.8);assert.equal(positionFit(players[0],'ATA'),.05)});
test('melhor time preenche 11 vagas sem duplicar',()=>{const lineup=autoBuildBestLineup(players,'4-3-3');const ids=Object.values(lineup.slots);assert.equal(ids.length,11);assert.equal(new Set(ids).size,11);assert.ok(ids.includes('p1'))});
test('otimizador ignora jogador sem condição',()=>{const lineup=autoBuildBestLineup(players,'4-3-3');assert.ok(!Object.values(lineup.slots).includes('p14'))});
test('atribuição troca jogadores sem duplicar',()=>{let state=createLineupState();state=assignPlayer(state,'gol','p1');state=assignPlayer(state,'zag1','p2');state=assignPlayer(state,'gol','p2');assert.equal(state.slots.gol,'p2');assert.equal(state.slots.zag1,'p1')});
test('formação bloqueada é rejeitada',()=>{assert.throws(()=>changeFormation(createLineupState(),'5-3-2',2),/formation_locked/);assert.equal(changeFormation(createLineupState(),'4-4-2',3).formationId,'4-4-2')});
test('tática bloqueada é rejeitada',()=>{assert.throws(()=>setTactic(createLineupState(),'Pressão',3),/tactic_locked/);assert.equal(setTactic(createLineupState(),'Ofensiva',3).tactic,'Ofensiva')});
test('capitão precisa ser titular',()=>{const state=autoBuildBestLineup(players,'4-3-3');assert.throws(()=>setLineupRole(state,'captainId','p14'),/role_player_not_starter/)});
test('validação detecta escalação incompleta e goleiro inválido',()=>{const empty=validateLineup(createLineupState(),players,10);assert.ok(empty.errors.includes('lineup_needs_11'));let state=autoBuildBestLineup(players,'4-3-3');state=assignPlayer(state,'gol','p12');assert.ok(validateLineup(state,players,10).errors.some((error)=>error.startsWith('lineup_needs_keeper')))});
test('métricas respondem à tática',()=>{const balanced=autoBuildBestLineup(players,'4-3-3');const offensive=setTactic(balanced,'Ofensiva',10);assert.ok(calculateTeamMetrics(offensive,players).attack>calculateTeamMetrics(balanced,players).attack)});
test('comando seguro não envia força calculada',()=>{const state=autoBuildBestLineup(players,'4-3-3');const command=prepareLineupCommand(state,players,10);assert.equal(command.slots.length,11);assert.equal('overall' in command,false);assert.equal('strength' in command,false)});
test('persistência hidrata e bloqueia formação indisponível',()=>{const state=autoBuildBestLineup(players,'4-3-3');const restored=hydrateLineupState(JSON.parse(serializeLineupState(state)),1);assert.equal(restored.slots.gol,state.slots.gol);const hacked={...JSON.parse(serializeLineupState(state)),formationId:'5-3-2'};assert.equal(hydrateLineupState(hacked,1).formationId,'4-3-3')});

console.log(`lineup-engine: ${groups} grupos de regras validados com sucesso`);
