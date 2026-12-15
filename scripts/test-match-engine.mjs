import assert from 'node:assert/strict';
import { applyHalftimeDecision, createMatch, playFirstHalf, playSecondHalf, publicMatchResult, simulateMatch, validateMatchConfig, verifyReplay } from '../src/domain/match-engine.mjs';

const positions=['GOL','ZAG','ZAG','LE','LD','VOL','MC','MC','PE','PD','ATA'];
const team=(id,name,overall,tactic='Equilibrada')=>({id,name,formation:'4-3-3',tactic,starters:positions.map((position,index)=>({id:`${id}-${index}`,name:`${name} ${index+1}`,position,overall,pace:overall,shot:position==='ATA'?overall+5:overall-2,pass:overall,dribble:overall,defense:['GOL','ZAG','LE','LD','VOL'].includes(position)?overall+4:overall-5,physical:overall,condition:90,morale:80})),bench:[{id:`${id}-b1`,name:`Reserva ${name}`,position:'ATA',overall:overall-2,pace:overall,shot:overall,pass:overall,dribble:overall,defense:40,physical:overall,condition:100,morale:75}]});
const base={matchId:'m-1',seed:'seed-2026',home:team('home','Turbina',70),away:team('away','Feras',68)};
let groups=0;const test=(name,fn)=>{fn();groups+=1};

test('configuração exige semente, dois clubes e 11 atletas',()=>{assert.equal(validateMatchConfig(base).home.starters.length,11);assert.throws(()=>validateMatchConfig({...base,seed:''}),/seed_required/);assert.throws(()=>validateMatchConfig({...base,away:{...base.away,starters:base.away.starters.slice(1)}}),/away_lineup_needs_11/)});
test('mesma entrada produz replay idêntico',()=>{const first=simulateMatch(base),second=simulateMatch(base);assert.equal(first.auditHash,second.auditHash);assert.deepEqual(first.events,second.events)});
test('sementes distintas mudam a partida',()=>{assert.notEqual(simulateMatch(base).auditHash,simulateMatch({...base,seed:'outra'}).auditHash)});
test('partida passa por estados controlados',()=>{let match=createMatch(base);assert.equal(match.status,'pre_match');match=playFirstHalf(match);assert.equal(match.status,'halftime');match=applyHalftimeDecision(match,'home',{mentality:'attack'});match=applyHalftimeDecision(match,'away',{mentality:'defend'});match=playSecondHalf(match);assert.equal(match.status,'completed')});
test('decisão só é aceita no intervalo',()=>{assert.throws(()=>applyHalftimeDecision(createMatch(base),'home',{mentality:'attack'}),/not_halftime/)});
test('substituição troca banco e titular',()=>{let match=playFirstHalf(createMatch(base));const out=match.home.starters.at(-1).id,incoming=match.home.bench[0].id;match=applyHalftimeDecision(match,'home',{mentality:'balance',substitution:{outId:out,inId:incoming}});assert.ok(match.home.starters.some(player=>player.id===incoming));assert.equal(match.substitutions.home.length,1)});
test('fadiga reduz condição dos atletas',()=>{const match=simulateMatch(base);assert.ok(match.conditionChanges['home-1']<90)});
test('placar e estatísticas permanecem em limites plausíveis',()=>{for(let i=0;i<80;i+=1){const result=simulateMatch({...base,matchId:`m-${i}`,seed:`s-${i}`});assert.ok(result.score.home>=0&&result.score.home<=15);assert.ok(result.score.away>=0&&result.score.away<=15);assert.equal(result.stats.home.possession+result.stats.away.possession,100)}});
test('time forte tem vantagem sem vitória garantida',()=>{let strongPoints=0,strongLosses=0;for(let i=0;i<120;i+=1){const result=simulateMatch({...base,matchId:`balance-${i}`,seed:`balance-${i}`,home:team('home','Forte',78),away:team('away','Fraco',62)});if(result.score.home>result.score.away)strongPoints+=3;else if(result.score.home===result.score.away)strongPoints+=1;else strongLosses+=1}assert.ok(strongPoints>190);assert.ok(strongLosses>0)});
test('verificação detecta resultado adulterado',()=>{const result=simulateMatch(base);assert.equal(verifyReplay(result,base).valid,true);const tampered={...result,auditHash:'00000000'};assert.equal(verifyReplay(tampered,base).valid,false)});
test('resultado público não expõe semente nem estado aleatório',()=>{const output=publicMatchResult(simulateMatch(base));assert.equal('seed' in output,false);assert.equal('rngState' in output,false);assert.ok(output.events.length>2)});
test('craque da partida pertence a um dos clubes',()=>{const result=simulateMatch(base);assert.ok(['home','away'].includes(result.manOfMatch.teamId));assert.ok(result.manOfMatch.rating>=5)});

console.log(`match-engine: ${groups} grupos de regras validados com sucesso`);
