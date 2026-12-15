export const MATCH_RULES_VERSION='1.0.0';

const TACTICS=Object.freeze({
  Equilibrada:{attack:1,midfield:1,defense:1,tempo:1,fatigue:1},
  Ofensiva:{attack:1.12,midfield:1.03,defense:.91,tempo:1.12,fatigue:1.1},
  Defensiva:{attack:.9,midfield:.98,defense:1.13,tempo:.9,fatigue:.94},
  'Contra-ataque':{attack:1.08,midfield:.94,defense:1.04,tempo:1.02,fatigue:1.02},
  Pressão:{attack:1.06,midfield:1.11,defense:.98,tempo:1.16,fatigue:1.17}
});
const MENTALITIES=Object.freeze({attack:{attack:1.09,defense:.94,tempo:1.08},balance:{attack:1,defense:1,tempo:1},defend:{attack:.93,defense:1.08,tempo:.92}});
const COUNTERS=Object.freeze({Defensiva:'Ofensiva',Ofensiva:'Equilibrada',Equilibrada:'Defensiva','Contra-ataque':'Pressão',Pressão:'Defensiva'});
const clamp=(value,min,max)=>Math.min(max,Math.max(min,value));
const finite=(value,fallback=0)=>Number.isFinite(Number(value))?Number(value):fallback;
const clone=value=>structuredClone(value);

function hashSeed(value){let h=2166136261;for(const char of String(value)){h^=char.charCodeAt(0);h=Math.imul(h,16777619)}return h>>>0||0x9e3779b9}
function nextRandom(state){let x=state>>>0;x^=x<<13;x^=x>>>17;x^=x<<5;return [(x>>>0)/4294967296,x>>>0]}
function takeRandom(match){const [value,next]=nextRandom(match.rngState);match.rngState=next;return value}
function stableHash(value){const text=JSON.stringify(value);let h=2166136261;for(let i=0;i<text.length;i+=1){h^=text.charCodeAt(i);h=Math.imul(h,16777619)}return (h>>>0).toString(16).padStart(8,'0')}

function normalizePlayer(player){
  const id=String(player.id??'');if(!id)throw new Error('player_id_required');
  const position=String(player.position??'');if(!['GOL','ZAG','LE','LD','VOL','MC','MEI','PE','PD','ATA'].includes(position))throw new Error('invalid_player_position');
  const attribute=name=>clamp(finite(player[name],finite(player.overall,60)),1,99);
  return {id,name:String(player.name??player.displayName??'Jogador'),position,overall:clamp(finite(player.overall,60),40,99),pace:attribute('pace'),shot:attribute('shot'),pass:attribute('pass'),dribble:attribute('dribble'),defense:attribute('defense'),physical:attribute('physical'),condition:clamp(finite(player.condition??player.energy,100),0,100),morale:clamp(finite(player.morale,75),0,100)};
}

function normalizeTeam(team,side){
  if(!team?.id)throw new Error(`${side}_team_id_required`);
  if(!TACTICS[team.tactic])throw new Error('invalid_tactic');
  const starters=(team.starters??team.players??[]).map(normalizePlayer),bench=(team.bench??[]).map(normalizePlayer);
  if(starters.length!==11)throw new Error(`${side}_lineup_needs_11`);
  const ids=[...starters,...bench].map(player=>player.id);if(new Set(ids).size!==ids.length)throw new Error(`${side}_duplicate_player`);
  if(starters.filter(player=>player.position==='GOL').length!==1)throw new Error(`${side}_lineup_needs_one_keeper`);
  return {id:String(team.id),name:String(team.name??side),formation:String(team.formation??'4-3-3'),tactic:team.tactic,starters,bench};
}

export function validateMatchConfig(config){
  if(!config?.matchId)throw new Error('match_id_required');if(!config?.seed)throw new Error('seed_required');
  const home=normalizeTeam(config.home,'home'),away=normalizeTeam(config.away,'away');if(home.id===away.id)throw new Error('same_team_match');
  return {matchId:String(config.matchId),seed:String(config.seed),home,away};
}

function playerSectorRating(player,sector){
  const condition=.78+player.condition*.0022,morale=.94+player.morale*.0008;
  const value=sector==='attack'?player.shot*.32+player.dribble*.22+player.pace*.19+player.pass*.14+player.physical*.09+player.defense*.04:sector==='midfield'?player.pass*.28+player.dribble*.2+player.physical*.15+player.defense*.14+player.pace*.13+player.shot*.1:player.defense*.34+player.physical*.23+player.pace*.14+player.pass*.12+player.dribble*.09+player.shot*.08;
  return value*condition*morale;
}

function teamProfile(team,mentality='balance'){
  const outfield=team.starters.filter(player=>player.position!=='GOL'),keeper=team.starters.find(player=>player.position==='GOL');
  const avg=values=>values.reduce((sum,value)=>sum+value,0)/Math.max(1,values.length),tactic=TACTICS[team.tactic],mental=MENTALITIES[mentality]??MENTALITIES.balance;
  const attackers=outfield.filter(player=>['ATA','PE','PD','MEI'].includes(player.position));
  const mids=outfield.filter(player=>['VOL','MC','MEI'].includes(player.position));
  const defenders=outfield.filter(player=>['ZAG','LE','LD','VOL'].includes(player.position));
  const attack=avg((attackers.length?attackers:outfield).map(player=>playerSectorRating(player,'attack')))*tactic.attack*mental.attack;
  const midfield=avg((mids.length?mids:outfield).map(player=>playerSectorRating(player,'midfield')))*tactic.midfield;
  const keeperValue=keeper.defense*.55+keeper.physical*.2+keeper.pass*.12+keeper.pace*.08+keeper.dribble*.05;
  const defense=(avg((defenders.length?defenders:outfield).map(player=>playerSectorRating(player,'defense')))*.82+keeperValue*.18)*tactic.defense*mental.defense;
  const condition=avg(team.starters.map(player=>player.condition));
  return {attack,midfield,defense,condition,tempo:tactic.tempo*mental.tempo,fatigue:tactic.fatigue};
}

function tacticEdge(ours,theirs){return COUNTERS[ours]===theirs?1.045:COUNTERS[theirs]===ours?.955:1}
function weightedPlayer(match,players,attribute){
  const weights=players.map(player=>Math.max(1,finite(player[attribute],player.overall))),total=weights.reduce((a,b)=>a+b,0);let cursor=takeRandom(match)*total;
  for(let index=0;index<players.length;index+=1){cursor-=weights[index];if(cursor<=0)return players[index]}return players.at(-1);
}
function addEvent(match,event){match.events.push({sequence:match.events.length+1,...event});if(event.playerId)match.playerRatings[event.playerId]=(match.playerRatings[event.playerId]??6)+finite(event.ratingDelta)}

export function createMatch(config){
  const safe=validateMatchConfig(config),rngState=hashSeed(`${safe.seed}:${safe.matchId}:${MATCH_RULES_VERSION}`);
  const ratings={};for(const player of [...safe.home.starters,...safe.away.starters,...safe.home.bench,...safe.away.bench])ratings[player.id]=6;
  return {rulesVersion:MATCH_RULES_VERSION,matchId:safe.matchId,seed:safe.seed,rngState,status:'pre_match',minute:0,home:safe.home,away:safe.away,score:{home:0,away:0},stats:{home:{shots:0,onTarget:0,possessionTicks:0,corners:0,fouls:0},away:{shots:0,onTarget:0,possessionTicks:0,corners:0,fouls:0}},mentalities:{home:'balance',away:'balance'},substitutions:{home:[],away:[]},events:[],playerRatings:ratings,auditHash:null};
}

function simulateMinute(match,minute){
  const homeProfile=teamProfile(match.home,match.mentalities.home),awayProfile=teamProfile(match.away,match.mentalities.away);
  const homeMid=homeProfile.midfield*tacticEdge(match.home.tactic,match.away.tactic),awayMid=awayProfile.midfield*tacticEdge(match.away.tactic,match.home.tactic);
  const homePossession=clamp(.5+(homeMid-awayMid)/220,.28,.72),side=takeRandom(match)<homePossession?'home':'away',other=side==='home'?'away':'home';
  match.stats[side].possessionTicks+=1;
  const profile=side==='home'?homeProfile:awayProfile,defending=side==='home'?awayProfile:homeProfile;
  const creation=clamp(.105+(profile.attack-defending.defense)/330,.045,.2)*profile.tempo;
  if(takeRandom(match)>=creation){
    if(takeRandom(match)<.016*(match[side].tactic==='Pressão'?1.45:1)){match.stats[side].fouls+=1;const offender=weightedPlayer(match,match[side].starters,'defense');addEvent(match,{minute,type:'foul',side,playerId:offender.id,text:`${offender.name} comete a falta.`})}
    return;
  }
  const attackers=match[side].starters.filter(player=>player.position!=='GOL'),shooter=weightedPlayer(match,attackers,'shot');match.stats[side].shots+=1;
  const quality=shooter.shot*.35+shooter.dribble*.2+shooter.pace*.12+profile.attack*.33;
  const resistance=defending.defense*.72+(match[other].starters.find(player=>player.position==='GOL')?.defense??60)*.28;
  const xg=clamp(.075+(quality-resistance)/420,.025,.34),roll=takeRandom(match);
  if(roll<xg){match.score[side]+=1;match.stats[side].onTarget+=1;addEvent(match,{minute,type:'goal',side,playerId:shooter.id,ratingDelta:.7,xg:Math.round(xg*100)/100,text:`Gol de ${shooter.name}!`});return}
  if(roll<xg+.31){match.stats[side].onTarget+=1;const keeper=match[other].starters.find(player=>player.position==='GOL');addEvent(match,{minute,type:'save',side:other,playerId:keeper.id,ratingDelta:.18,xg:Math.round(xg*100)/100,text:`${keeper.name} faz a defesa.`});return}
  if(roll<xg+.45){match.stats[side].corners+=1;addEvent(match,{minute,type:'blocked',side,playerId:shooter.id,ratingDelta:.04,text:`Finalização de ${shooter.name} é bloqueada.`});return}
  addEvent(match,{minute,type:'miss',side,playerId:shooter.id,ratingDelta:-.04,text:`${shooter.name} finaliza para fora.`});
}

function applyFatigue(team,minutes){const factor=TACTICS[team.tactic].fatigue;for(const player of team.starters){const positionFactor=player.position==='GOL'?.48:['PE','PD','LE','LD'].includes(player.position)?1.12:1;player.condition=clamp(Math.round((player.condition-minutes*.105*factor*positionFactor)*10)/10,0,100)}}
function playPeriod(input,start,end){const match=clone(input);for(let minute=start;minute<=end;minute+=1){match.minute=minute;simulateMinute(match,minute)}applyFatigue(match.home,end-start+1);applyFatigue(match.away,end-start+1);return match}

export function playFirstHalf(input){if(input.status!=='pre_match')throw new Error('first_half_already_played');let match=clone(input);addEvent(match,{minute:0,type:'kickoff',side:null,text:'A partida começou.'});match=playPeriod(match,1,45);match.status='halftime';match.minute=45;addEvent(match,{minute:45,type:'halftime',side:null,text:`Intervalo: ${match.score.home} a ${match.score.away}.`});return match}

export function applyHalftimeDecision(input,side,decision={}){
  if(input.status!=='halftime')throw new Error('not_halftime');if(!['home','away'].includes(side))throw new Error('invalid_side');
  const match=clone(input),mentality=decision.mentality??'balance';if(!MENTALITIES[mentality])throw new Error('invalid_mentality');match.mentalities[side]=mentality;
  if(decision.tactic!=null){if(!TACTICS[decision.tactic])throw new Error('invalid_tactic');match[side].tactic=decision.tactic}
  if(decision.substitution){
    if(match.substitutions[side].length>=3)throw new Error('substitution_limit');const outId=String(decision.substitution.outId),inId=String(decision.substitution.inId);
    const outIndex=match[side].starters.findIndex(player=>player.id===outId),inIndex=match[side].bench.findIndex(player=>player.id===inId);
    if(outIndex<0||inIndex<0)throw new Error('invalid_substitution');const incoming=match[side].bench[inIndex];if(incoming.condition<=0)throw new Error('substitute_unavailable');
    const outgoing=match[side].starters[outIndex];match[side].starters[outIndex]=incoming;match[side].bench[inIndex]=outgoing;match.substitutions[side].push({minute:46,outId,inId});addEvent(match,{minute:46,type:'substitution',side,playerId:inId,text:`${incoming.name} entra no lugar de ${outgoing.name}.`});
  }
  addEvent(match,{minute:46,type:'decision',side,text:`Plano para o segundo tempo: ${mentality}${decision.tactic?` · ${decision.tactic}`:''}.`});return match;
}

function finalize(input){const match=clone(input);match.status='completed';const possessionTotal=match.stats.home.possessionTicks+match.stats.away.possessionTicks;match.stats.home.possession=Math.round(match.stats.home.possessionTicks/Math.max(1,possessionTotal)*100);match.stats.away.possession=100-match.stats.home.possession;delete match.stats.home.possessionTicks;delete match.stats.away.possessionTicks;
  const allPlayers=[...match.home.starters,...match.away.starters];const man=allPlayers.map(player=>({player,score:match.playerRatings[player.id]??6})).sort((a,b)=>b.score-a.score||b.player.overall-a.player.overall)[0];match.manOfMatch={playerId:man.player.id,name:man.player.name,teamId:match.home.starters.some(player=>player.id===man.player.id)?match.home.id:match.away.id,rating:Math.round(man.score*10)/10};
  match.conditionChanges=Object.fromEntries([...match.home.starters,...match.home.bench,...match.away.starters,...match.away.bench].map(player=>[player.id,Math.round(player.condition*10)/10]));match.minute=90;addEvent(match,{minute:90,type:'fulltime',side:null,text:`Fim de jogo: ${match.score.home} a ${match.score.away}.`});const auditSource={...match,auditHash:null,rngState:0};match.auditHash=stableHash(auditSource);return match}

export function playSecondHalf(input){if(input.status!=='halftime')throw new Error('not_halftime');let match=playPeriod(input,46,90);const stoppage=1+Math.floor(takeRandom(match)*4);for(let extra=1;extra<=stoppage;extra+=1)simulateMinute(match,90+extra);return finalize(match)}

export function simulateMatch(config){let match=createMatch(config);match=playFirstHalf(match);match=applyHalftimeDecision(match,'home',config.homeDecision??{mentality:'balance'});match=applyHalftimeDecision(match,'away',config.awayDecision??{mentality:'balance'});return playSecondHalf(match)}

export function verifyReplay(result,config){const replay=simulateMatch(config);return {valid:replay.auditHash===result.auditHash,auditHash:replay.auditHash,expectedHash:result.auditHash}}

export function publicMatchResult(match){if(match.status!=='completed')throw new Error('match_not_completed');return {rulesVersion:match.rulesVersion,matchId:match.matchId,homeTeamId:match.home.id,awayTeamId:match.away.id,homeGoals:match.score.home,awayGoals:match.score.away,events:match.events,stats:match.stats,manOfMatch:match.manOfMatch,auditHash:match.auditHash};}
