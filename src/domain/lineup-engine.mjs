export const LINEUP_SCHEMA_VERSION = 1;

export const FORMATIONS = Object.freeze({
  '4-3-3': { unlockLevel: 1, slots: [
    ['gol','GOL',50,91],['le','LE',14,69],['zag1','ZAG',38,73],['zag2','ZAG',62,73],['ld','LD',86,69],
    ['vol','VOL',50,56],['mc1','MC',29,43],['mc2','MC',71,43],['pe','PE',18,20],['ata','ATA',50,12],['pd','PD',82,20]
  ]},
  '4-4-2': { unlockLevel: 3, slots: [
    ['gol','GOL',50,91],['le','LE',14,69],['zag1','ZAG',38,73],['zag2','ZAG',62,73],['ld','LD',86,69],
    ['me','MC',17,45],['mc1','MC',39,51],['mc2','MC',61,51],['md','MC',83,45],['ata1','ATA',37,17],['ata2','ATA',63,17]
  ]},
  '4-2-3-1': { unlockLevel: 6, slots: [
    ['gol','GOL',50,91],['le','LE',14,69],['zag1','ZAG',38,73],['zag2','ZAG',62,73],['ld','LD',86,69],
    ['vol1','VOL',37,56],['vol2','VOL',63,56],['mei','MEI',50,36],['pe','PE',19,31],['pd','PD',81,31],['ata','ATA',50,13]
  ]},
  '3-5-2': { unlockLevel: 10, slots: [
    ['gol','GOL',50,91],['zag1','ZAG',27,72],['zag2','ZAG',50,76],['zag3','ZAG',73,72],
    ['alae','LE',12,48],['vol','VOL',50,57],['alad','LD',88,48],['mc','MC',34,39],['mei','MEI',66,39],['ata1','ATA',37,15],['ata2','ATA',63,15]
  ]},
  '5-3-2': { unlockLevel: 14, slots: [
    ['gol','GOL',50,91],['le','LE',10,63],['zag1','ZAG',30,72],['zag2','ZAG',50,76],['zag3','ZAG',70,72],['ld','LD',90,63],
    ['vol','VOL',50,52],['mc1','MC',31,39],['mc2','MC',69,39],['ata1','ATA',37,15],['ata2','ATA',63,15]
  ]}
});

export const TACTICS = Object.freeze({
  Equilibrada: { unlockLevel: 1, attack: 1, midfield: 1, defense: 1, conditionCost: 1 },
  Ofensiva: { unlockLevel: 2, attack: 1.1, midfield: 1.02, defense: 0.93, conditionCost: 1.08 },
  Defensiva: { unlockLevel: 2, attack: 0.92, midfield: 1.01, defense: 1.11, conditionCost: 0.95 },
  'Contra-ataque': { unlockLevel: 5, attack: 1.07, midfield: 0.96, defense: 1.04, conditionCost: 1.02 },
  Pressão: { unlockLevel: 9, attack: 1.05, midfield: 1.09, defense: 0.98, conditionCost: 1.15 }
});

const ADJACENT = Object.freeze({
  GOL: [], ZAG: ['VOL','LE','LD'], LE: ['ZAG','VOL'], LD: ['ZAG','VOL'],
  VOL: ['ZAG','MC','LE','LD'], MC: ['VOL','MEI'], MEI: ['MC','PE','PD','ATA'],
  PE: ['PD','MEI','ATA'], PD: ['PE','MEI','ATA'], ATA: ['PE','PD','MEI']
});

const WEIGHTS = Object.freeze({
  GOL: { defense:.45,physical:.2,pass:.15,pace:.08,dribble:.07,shot:.05 },
  ZAG: { defense:.38,physical:.26,pace:.13,pass:.12,dribble:.06,shot:.05 },
  LE: { pace:.25,defense:.24,physical:.16,pass:.15,dribble:.12,shot:.08 },
  LD: { pace:.25,defense:.24,physical:.16,pass:.15,dribble:.12,shot:.08 },
  VOL: { defense:.25,physical:.2,pass:.2,pace:.12,dribble:.12,shot:.11 },
  MC: { pass:.27,dribble:.2,physical:.15,defense:.14,pace:.13,shot:.11 },
  MEI: { pass:.25,dribble:.24,shot:.18,pace:.14,physical:.1,defense:.09 },
  PE: { pace:.25,dribble:.24,shot:.2,pass:.14,physical:.1,defense:.07 },
  PD: { pace:.25,dribble:.24,shot:.2,pass:.14,physical:.1,defense:.07 },
  ATA: { shot:.31,pace:.21,physical:.17,dribble:.15,pass:.1,defense:.06 }
});

const clamp = (value, min, max) => Math.min(max, Math.max(min, value));
const finite = (value, fallback = 0) => Number.isFinite(Number(value)) ? Number(value) : fallback;
const clone = (value) => structuredClone(value);

export function formationSlots(formationId) {
  const formation = FORMATIONS[formationId];
  if (!formation) throw new Error('unknown_formation');
  return formation.slots.map(([id, position, x, y]) => ({ id, position, x, y }));
}

export function unlockedFormations(clubLevel) {
  return Object.entries(FORMATIONS).filter(([,formation]) => finite(clubLevel,1) >= formation.unlockLevel).map(([id]) => id);
}

export function unlockedTactics(clubLevel) {
  return Object.entries(TACTICS).filter(([,tactic]) => finite(clubLevel,1) >= tactic.unlockLevel).map(([id]) => id);
}

export function positionFit(player, requiredPosition) {
  const primary = String(player.position ?? '');
  const alternatives = Array.isArray(player.alternativePositions) ? player.alternativePositions.map(String) : [];
  if (primary === requiredPosition) return 1;
  if (alternatives.includes(requiredPosition)) return .94;
  if (requiredPosition === 'GOL' || primary === 'GOL') return .05;
  if ((ADJACENT[primary] ?? []).includes(requiredPosition)) return .8;
  return .58;
}

export function playerSlotScore(player, requiredPosition, tactic = 'Equilibrada') {
  const weights = WEIGHTS[requiredPosition];
  if (!weights) throw new Error('unknown_position');
  const attributes = Object.entries(weights).reduce((sum,[attribute,weight]) => sum + clamp(finite(player[attribute],40),1,99)*weight,0);
  const fit = positionFit(player,requiredPosition);
  const condition = .72 + clamp(finite(player.condition ?? player.energy,100),0,100)*.0028;
  const morale = .9 + clamp(finite(player.morale,75),0,100)*.001;
  const familiarity = clamp(finite(player.tacticFamiliarity?.[tactic],70),0,100);
  const tacticFactor = .94 + familiarity*.0008;
  return Math.round((attributes*.72 + clamp(finite(player.overall,attributes),40,99)*.28)*fit*condition*morale*tacticFactor*100)/100;
}

export function createLineupState(formationId = '4-3-3', now = new Date().toISOString()) {
  const slots = Object.fromEntries(formationSlots(formationId).map((slot) => [slot.id,null]));
  return {
    schemaVersion: LINEUP_SCHEMA_VERSION,
    revision: 1,
    updatedAt: new Date(now).toISOString(),
    formationId,
    tactic: 'Equilibrada',
    slots,
    roles: { captainId:null,freeKickId:null,penaltyId:null }
  };
}

export function hydrateLineupState(raw, clubLevel = 1, now = new Date().toISOString()) {
  const allowed = unlockedFormations(clubLevel);
  const formationId = allowed.includes(raw?.formationId) ? raw.formationId : '4-3-3';
  const state = createLineupState(formationId,now);
  const allowedTactics = unlockedTactics(clubLevel);
  state.tactic = allowedTactics.includes(raw?.tactic) ? raw.tactic : 'Equilibrada';
  for (const slot of formationSlots(formationId)) state.slots[slot.id] = raw?.slots?.[slot.id] == null ? null : String(raw.slots[slot.id]);
  state.roles = {
    captainId: raw?.roles?.captainId == null ? null : String(raw.roles.captainId),
    freeKickId: raw?.roles?.freeKickId == null ? null : String(raw.roles.freeKickId),
    penaltyId: raw?.roles?.penaltyId == null ? null : String(raw.roles.penaltyId)
  };
  state.revision = Math.max(1,Math.round(finite(raw?.revision,1)));
  return state;
}

export function serializeLineupState(state) {
  return JSON.stringify({...state,schemaVersion:LINEUP_SCHEMA_VERSION});
}

export function changeFormation(state, formationId, clubLevel) {
  if (!unlockedFormations(clubLevel).includes(formationId)) throw new Error('formation_locked');
  const next = createLineupState(formationId);
  next.tactic = state.tactic;
  next.revision = state.revision+1;
  const retained = Object.values(state.slots).filter(Boolean);
  const slots = formationSlots(formationId);
  for (let i=0;i<Math.min(retained.length,slots.length);i+=1) next.slots[slots[i].id]=retained[i];
  const starters = new Set(Object.values(next.slots).filter(Boolean));
  next.roles = Object.fromEntries(Object.entries(state.roles).map(([key,id])=>[key,starters.has(id)?id:null]));
  return next;
}

export function setTactic(state, tactic, clubLevel) {
  if (!unlockedTactics(clubLevel).includes(tactic)) throw new Error('tactic_locked');
  return {...clone(state),tactic,revision:state.revision+1,updatedAt:new Date().toISOString()};
}

export function assignPlayer(state, slotId, playerId) {
  if (!(slotId in state.slots)) throw new Error('unknown_slot');
  const next = clone(state);
  const normalized = playerId == null ? null : String(playerId);
  const occupiedSlot = Object.entries(next.slots).find(([,id])=>id===normalized)?.[0];
  if (occupiedSlot && occupiedSlot!==slotId) {
    const displaced = next.slots[slotId];
    next.slots[occupiedSlot]=displaced;
  }
  next.slots[slotId]=normalized;
  const starters = new Set(Object.values(next.slots).filter(Boolean));
  for (const key of Object.keys(next.roles)) if (!starters.has(next.roles[key])) next.roles[key]=null;
  next.revision+=1;next.updatedAt=new Date().toISOString();
  return next;
}

export function setLineupRole(state, role, playerId) {
  if (!(role in state.roles)) throw new Error('unknown_role');
  const normalized=String(playerId);
  if (!Object.values(state.slots).includes(normalized)) throw new Error('role_player_not_starter');
  const next=clone(state);next.roles[role]=normalized;next.revision+=1;next.updatedAt=new Date().toISOString();return next;
}

// Hungarian algorithm: encontra a atribuição global máxima, em vez de escolher
// o melhor jogador de cada posição de forma gulosa.
function maximizeAssignment(scoreMatrix) {
  const n=scoreMatrix.length,m=scoreMatrix[0]?.length??0;
  if (!n || m<n) throw new Error('not_enough_players');
  const max=Math.max(...scoreMatrix.flat());
  const u=Array(n+1).fill(0),v=Array(m+1).fill(0),p=Array(m+1).fill(0),way=Array(m+1).fill(0);
  for(let i=1;i<=n;i+=1){
    p[0]=i;let j0=0;const minv=Array(m+1).fill(Infinity),used=Array(m+1).fill(false);
    do{
      used[j0]=true;const i0=p[j0];let delta=Infinity,j1=0;
      for(let j=1;j<=m;j+=1)if(!used[j]){const cur=(max-scoreMatrix[i0-1][j-1])-u[i0]-v[j];if(cur<minv[j]){minv[j]=cur;way[j]=j0}if(minv[j]<delta){delta=minv[j];j1=j}}
      for(let j=0;j<=m;j+=1){if(used[j]){u[p[j]]+=delta;v[j]-=delta}else minv[j]-=delta}j0=j1;
    }while(p[j0]!==0);
    do{const j1=way[j0];p[j0]=p[j1];j0=j1}while(j0!==0);
  }
  const assignment=Array(n).fill(-1);for(let j=1;j<=m;j+=1)if(p[j]>0&&p[j]<=n)assignment[p[j]-1]=j-1;return assignment;
}

export function autoBuildBestLineup(players, formationId, tactic = 'Equilibrada') {
  const slots=formationSlots(formationId);
  const eligible=players.filter((player)=>player.unlocked!==false&&finite(player.contractMatches,1)>0&&finite(player.condition??player.energy,100)>0);
  if (eligible.length<11) throw new Error('not_enough_eligible_players');
  const matrix=slots.map((slot)=>eligible.map((player)=>playerSlotScore(player,slot.position,tactic)));
  const assignment=maximizeAssignment(matrix);
  const state=createLineupState(formationId);state.tactic=tactic;
  slots.forEach((slot,index)=>{state.slots[slot.id]=String(eligible[assignment[index]].id)});
  const starters=assignment.map((index)=>eligible[index]);
  state.roles.captainId=String([...starters].sort((a,b)=>finite(b.leadership,50)-finite(a.leadership,50)||finite(b.overall)-finite(a.overall))[0].id);
  state.roles.freeKickId=String([...starters].sort((a,b)=>(finite(b.pass)+finite(b.shot))-(finite(a.pass)+finite(a.shot)))[0].id);
  state.roles.penaltyId=String([...starters].sort((a,b)=>finite(b.shot)-finite(a.shot))[0].id);
  return state;
}

export function validateLineup(state, players, clubLevel = 1) {
  const errors=[],warnings=[];
  if (!unlockedFormations(clubLevel).includes(state.formationId)) errors.push('formation_locked');
  if (!unlockedTactics(clubLevel).includes(state.tactic)) errors.push('tactic_locked');
  const byId=new Map(players.map((player)=>[String(player.id),player]));
  const ids=Object.values(state.slots).filter(Boolean);
  if (ids.length!==11) errors.push('lineup_needs_11');
  if (new Set(ids).size!==ids.length) errors.push('duplicate_player');
  for (const slot of formationSlots(state.formationId)) {
    const id=state.slots[slot.id];if(!id)continue;const player=byId.get(id);
    if(!player){errors.push(`unknown_player:${id}`);continue}
    if(player.unlocked===false)errors.push(`player_locked:${id}`);
    if(finite(player.contractMatches,1)<=0)errors.push(`contract_expired:${id}`);
    const fit=positionFit(player,slot.position);
    if(slot.position==='GOL'&&fit<.9)errors.push(`lineup_needs_keeper:${id}`);
    else if(fit<.75)warnings.push(`out_of_position:${id}:${slot.position}`);
    if(finite(player.condition??player.energy,100)<20)warnings.push(`low_condition:${id}`);
    if(finite(player.morale,75)<25)warnings.push(`low_morale:${id}`);
  }
  for (const [role,id] of Object.entries(state.roles)) if(id&&!ids.includes(id))errors.push(`invalid_role:${role}`);
  if(!state.roles.captainId)warnings.push('captain_missing');
  if(!state.roles.freeKickId)warnings.push('free_kick_taker_missing');
  if(!state.roles.penaltyId)warnings.push('penalty_taker_missing');
  return {valid:errors.length===0,errors:[...new Set(errors)],warnings:[...new Set(warnings)]};
}

export function calculateTeamMetrics(state, players) {
  const byId=new Map(players.map((player)=>[String(player.id),player]));
  const assigned=formationSlots(state.formationId).map((slot)=>({slot,player:byId.get(state.slots[slot.id])})).filter((item)=>item.player);
  if(!assigned.length)return {overall:0,attack:0,midfield:0,defense:0,chemistry:0,condition:0};
  const average=(values)=>values.reduce((sum,value)=>sum+value,0)/Math.max(1,values.length);
  const attack=average(assigned.filter(({slot})=>['ATA','PE','PD','MEI'].includes(slot.position)).map(({slot,player})=>playerSlotScore(player,slot.position,state.tactic)));
  const midfield=average(assigned.filter(({slot})=>['VOL','MC','MEI'].includes(slot.position)).map(({slot,player})=>playerSlotScore(player,slot.position,state.tactic)));
  const defense=average(assigned.filter(({slot})=>['GOL','ZAG','LE','LD','VOL'].includes(slot.position)).map(({slot,player})=>playerSlotScore(player,slot.position,state.tactic)));
  const positional=average(assigned.map(({slot,player})=>positionFit(player,slot.position)*100));
  const familiarity=average(assigned.map(({player})=>clamp(finite(player.tacticFamiliarity?.[state.tactic],70),0,100)));
  const continuity=average(assigned.map(({player})=>clamp(finite(player.sharedMatches,5)*4,0,100)));
  const morale=average(assigned.map(({player})=>clamp(finite(player.morale,75),0,100)));
  const condition=average(assigned.map(({player})=>clamp(finite(player.condition??player.energy,100),0,100)));
  const chemistry=positional*.42+familiarity*.25+continuity*.18+morale*.15;
  const modifiers=TACTICS[state.tactic]??TACTICS.Equilibrada;
  const tacticalAttack=attack*modifiers.attack,tacticalMidfield=midfield*modifiers.midfield,tacticalDefense=defense*modifiers.defense;
  const overall=(tacticalAttack*.34+tacticalMidfield*.32+tacticalDefense*.34)*(.9+chemistry*.001)*(.92+condition*.0008);
  return {overall:Math.round(overall),attack:Math.round(tacticalAttack),midfield:Math.round(tacticalMidfield),defense:Math.round(tacticalDefense),chemistry:Math.round(chemistry),condition:Math.round(condition)};
}

export function prepareLineupCommand(state, players, clubLevel = 1) {
  const validation=validateLineup(state,players,clubLevel);
  if(!validation.valid){const error=new Error('invalid_lineup');error.details=validation.errors;throw error}
  return {
    formationId:state.formationId,
    tactic:state.tactic,
    slots:formationSlots(state.formationId).map((slot)=>({slotId:slot.id,playerId:state.slots[slot.id]})),
    captainId:state.roles.captainId,
    freeKickId:state.roles.freeKickId,
    penaltyId:state.roles.penaltyId,
    clientRevision:state.revision
  };
}
