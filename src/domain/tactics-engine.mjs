import { autoBuildBestLineup, calculateTeamMetrics, prepareLineupCommand, unlockedFormations } from './lineup-engine.mjs';

export const TACTICS_SCHEMA_VERSION=1;

export const STYLE_PRESETS=Object.freeze({
  defensive:{label:'Defensivo',tactic:'Defensiva',instructions:{defense:'protect_box',midfield:'keep_ball',attack:'counter'},summary:'Primeiro protege, depois acelera quando recuperar a bola.'},
  balanced:{label:'Equilibrado',tactic:'Equilibrada',instructions:{defense:'hold_shape',midfield:'support',attack:'mixed'},summary:'O time mantém as linhas juntas e escolhe a hora certa.'},
  offensive:{label:'Ofensivo',tactic:'Ofensiva',instructions:{defense:'high_line',midfield:'fast_pass',attack:'central'},summary:'Mais jogadores atacam, mas sobra espaço nas costas.'}
});

export const SECTOR_OPTIONS=Object.freeze({
  defense:Object.freeze({
    protect_box:{label:'Proteger a área',child:'Os zagueiros ficam perto do gol.',effects:{attack:-2,midfield:-2,defense:8,fatigue:-3,risk:-6}},
    hold_shape:{label:'Manter posição',child:'Cada defensor cuida do seu espaço.',effects:{attack:0,midfield:1,defense:3,fatigue:0,risk:0}},
    high_line:{label:'Linha adiantada',child:'A defesa sobe para apertar o rival.',effects:{attack:3,midfield:4,defense:1,fatigue:7,risk:9}}
  }),
  midfield:Object.freeze({
    keep_ball:{label:'Cuidar da bola',child:'O meio troca passes sem ter pressa.',effects:{attack:-1,midfield:7,defense:2,fatigue:1,risk:-3}},
    support:{label:'Apoiar juntos',child:'O meio ajuda a defesa e o ataque.',effects:{attack:2,midfield:4,defense:2,fatigue:2,risk:0}},
    fast_pass:{label:'Passe rápido',child:'A bola chega logo aos atacantes.',effects:{attack:6,midfield:2,defense:-2,fatigue:5,risk:5}}
  }),
  attack:Object.freeze({
    counter:{label:'Contra-atacar',child:'Recuperou a bola? Corre para o gol.',effects:{attack:4,midfield:-1,defense:2,fatigue:2,risk:2}},
    wings:{label:'Jogar pelas pontas',child:'Os pontas abrem o campo pelos lados.',effects:{attack:6,midfield:1,defense:-1,fatigue:4,risk:2}},
    mixed:{label:'Misturar jogadas',child:'O time ataca pelo lado e pelo meio.',effects:{attack:3,midfield:2,defense:0,fatigue:1,risk:0}},
    central:{label:'Atacar pelo meio',child:'Meias e atacante tabelam por dentro.',effects:{attack:7,midfield:2,defense:-2,fatigue:4,risk:4}}
  })
});

const clamp=(value,min,max)=>Math.min(max,Math.max(min,value));
const finite=(value,fallback=0)=>Number.isFinite(Number(value))?Number(value):fallback;
const clone=value=>structuredClone(value);

export function createTacticalPlan(style='balanced'){
  const preset=STYLE_PRESETS[style];if(!preset)throw new Error('unknown_style');
  return {schemaVersion:TACTICS_SCHEMA_VERSION,revision:1,style,instructions:clone(preset.instructions),updatedAt:new Date().toISOString()};
}

export function hydrateTacticalPlan(raw){
  const style=STYLE_PRESETS[raw?.style]?raw.style:'balanced',plan=createTacticalPlan(style);
  for(const sector of Object.keys(SECTOR_OPTIONS)){const value=raw?.instructions?.[sector];if(SECTOR_OPTIONS[sector][value])plan.instructions[sector]=value}
  plan.revision=Math.max(1,Math.round(finite(raw?.revision,1)));return plan;
}

export function serializeTacticalPlan(plan){return JSON.stringify({...plan,schemaVersion:TACTICS_SCHEMA_VERSION})}

export function applyStylePreset(plan,style){
  const preset=STYLE_PRESETS[style];if(!preset)throw new Error('unknown_style');
  return {...clone(plan),style,instructions:clone(preset.instructions),revision:plan.revision+1,updatedAt:new Date().toISOString()};
}

export function setSectorInstruction(plan,sector,instruction){
  if(!SECTOR_OPTIONS[sector])throw new Error('unknown_sector');if(!SECTOR_OPTIONS[sector][instruction])throw new Error('unknown_instruction');
  return {...clone(plan),instructions:{...plan.instructions,[sector]:instruction},revision:plan.revision+1,updatedAt:new Date().toISOString()};
}

function summedEffects(plan){
  const total={attack:0,midfield:0,defense:0,fatigue:0,risk:0};
  for(const sector of Object.keys(SECTOR_OPTIONS)){const effects=SECTOR_OPTIONS[sector][plan.instructions[sector]]?.effects;if(!effects)continue;for(const key of Object.keys(total))total[key]+=finite(effects[key])}
  return total;
}

export function calculateTacticalProfile(lineup,players,plan){
  const base=calculateTeamMetrics(lineup,players),effects=summedEffects(plan),style=STYLE_PRESETS[plan.style]??STYLE_PRESETS.balanced;
  const styleEffects=style===STYLE_PRESETS.defensive?{attack:.94,midfield:1,defense:1.08,risk:-4,fatigue:-2}:style===STYLE_PRESETS.offensive?{attack:1.08,midfield:1.03,defense:.94,risk:6,fatigue:5}:{attack:1,midfield:1,defense:1,risk:0,fatigue:0};
  return {overall:base.overall,attack:Math.round((base.attack+effects.attack)*styleEffects.attack),midfield:Math.round((base.midfield+effects.midfield)*styleEffects.midfield),defense:Math.round((base.defense+effects.defense)*styleEffects.defense),chemistry:base.chemistry,condition:base.condition,risk:clamp(20+effects.risk+styleEffects.risk,0,100),fatigueCost:clamp(10+effects.fatigue+styleEffects.fatigue,4,35)};
}

export function validateTacticalPlan(plan,lineup,players){
  const errors=[],warnings=[];
  if(!STYLE_PRESETS[plan?.style])errors.push('unknown_style');
  for(const sector of Object.keys(SECTOR_OPTIONS))if(!SECTOR_OPTIONS[sector][plan?.instructions?.[sector]])errors.push(`invalid_instruction:${sector}`);
  if(plan.style==='defensive'&&plan.instructions?.defense==='high_line')warnings.push('defensive_high_line_conflict');
  if(plan.style==='offensive'&&plan.instructions?.defense==='protect_box')warnings.push('offensive_low_block_conflict');
  if(plan.instructions?.defense==='high_line'&&plan.instructions?.midfield==='fast_pass')warnings.push('large_space_risk');
  if(plan.instructions?.attack==='central'&&players.filter(player=>Object.values(lineup.slots).includes(String(player.id))&&['MEI','MC','ATA'].includes(player.position)).length<3)warnings.push('central_players_missing');
  const profile=errors.length?null:calculateTacticalProfile(lineup,players,plan);
  if(profile&&profile.condition<55&&profile.fatigueCost>=18)warnings.push('fatigue_too_high');
  return {valid:errors.length===0,errors:[...new Set(errors)],warnings:[...new Set(warnings)]};
}

export function compareWithOpponent(ourProfile,opponent){
  const rival={attack:finite(opponent.attack,65),midfield:finite(opponent.midfield,65),defense:finite(opponent.defense,65),risk:finite(opponent.risk,20),name:String(opponent.name??'Rival')};
  const duels={whenWeAttack:ourProfile.attack-rival.defense,midfield:ourProfile.midfield-rival.midfield,whenWeDefend:ourProfile.defense-rival.attack};
  const expected=clamp(50+duels.whenWeAttack*.7+duels.midfield*.45+duels.whenWeDefend*.7-ourProfile.risk*.12+rival.risk*.08,5,95);
  const advantages=[],threats=[];
  if(duels.whenWeAttack>=4)advantages.push('Nosso ataque pode criar boas chances.');else if(duels.whenWeAttack<=-4)threats.push('Vai ser difícil passar pela defesa rival.');
  if(duels.midfield>=4)advantages.push('Temos chance de mandar no meio-campo.');else if(duels.midfield<=-4)threats.push('O rival pode ficar mais tempo com a bola.');
  if(duels.whenWeDefend>=4)advantages.push('Nossa defesa está preparada para o ataque deles.');else if(duels.whenWeDefend<=-4)threats.push('O ataque rival é perigoso e precisa de atenção.');
  return {opponent:rival,duels,expectedControl:Math.round(expected),advantages,threats};
}

export function explainPlanForChild(plan,matchup){
  const preset=STYLE_PRESETS[plan.style],sentences=[preset.summary];
  for(const sector of ['defense','midfield','attack'])sentences.push(SECTOR_OPTIONS[sector][plan.instructions[sector]].child);
  if(matchup?.advantages?.length)sentences.push(`Ponto forte: ${matchup.advantages[0]}`);
  if(matchup?.threats?.length)sentences.push(`Cuidado: ${matchup.threats[0]}`);
  return sentences;
}

function planScore(profile,opponent){const matchup=compareWithOpponent(profile,opponent);return matchup.expectedControl-profile.risk*.08-profile.fatigueCost*.06}

export function suggestTacticalSetup(players,opponent,clubLevel){
  let best=null;
  for(const formationId of unlockedFormations(clubLevel))for(const [style,preset] of Object.entries(STYLE_PRESETS)){
    let lineup;try{lineup=autoBuildBestLineup(players,formationId,preset.tactic)}catch{continue}
    const defenseChoices=Object.keys(SECTOR_OPTIONS.defense),midfieldChoices=Object.keys(SECTOR_OPTIONS.midfield),attackChoices=Object.keys(SECTOR_OPTIONS.attack);
    for(const defense of defenseChoices)for(const midfield of midfieldChoices)for(const attack of attackChoices){
      const plan={...createTacticalPlan(style),instructions:{defense,midfield,attack}},profile=calculateTacticalProfile(lineup,players,plan),score=planScore(profile,opponent);
      if(!best||score>best.score)best={score,lineup,plan,profile,matchup:compareWithOpponent(profile,opponent)};
    }
  }
  if(!best)throw new Error('no_valid_tactical_setup');
  best.explanation=explainPlanForChild(best.plan,best.matchup);return best;
}

export function prepareTacticalCommand(lineup,players,plan,clubLevel){
  const validation=validateTacticalPlan(plan,lineup,players);if(!validation.valid){const error=new Error('invalid_tactical_plan');error.details=validation.errors;throw error}
  const lineupCommand=prepareLineupCommand(lineup,players,clubLevel);
  return {...lineupCommand,style:plan.style,instructions:{...plan.instructions},tacticalRevision:plan.revision};
}
