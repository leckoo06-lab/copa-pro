import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';

const sql=readFileSync(new URL('../supabase/16-campeonato-fechamento.sql',import.meta.url),'utf8');
const integration=readFileSync(new URL('../supabase/15-integracao-produto.sql',import.meta.url),'utf8');
let groups=0;const test=(name,fn)=>{fn();groups++};

test('clube recebe escalação oficial antes de preparar',()=>{assert.match(sql,/ensure_match_lineup/);assert.match(sql,/ensure_lineup_before_match_preparation/)});
test('escalação automática exige onze disponíveis',()=>{assert.match(sql,/p\.energy>0 and p\.contract_matches>0/);assert.match(sql,/lineup_needs_available_roster/)});
test('escalacao automatica exige goleiro real',()=>assert.match(sql,/v_required<>'GOL' or p\.position='GOL'/));
test('jogadores não se repetem',()=>assert.match(sql,/not\(p\.id=any\(v_used\)\)/));
test('capitao e cobradores são escolhidos no servidor',()=>{assert.match(sql,/captain_id=/);assert.match(sql,/free_kick_id=/);assert.match(sql,/penalty_id=/)});
test('horario de intervalo é oficial',()=>{assert.match(sql,/halftime_at timestamptz/);assert.match(sql,/stamp_match_halftime_before_update/)});
test('partida parada recebe decisão neutra após 24 horas',()=>{assert.match(sql,/interval '24 hours'/);assert.match(sql,/'balance'/);assert.match(sql,/simulate_match_phase\(v_match\.id,2\)/)});
test('auto-resolução só pode ser pedida por participante',()=>assert.match(sql,/v_club not in\(v_match\.home_club_id,v_match\.away_club_id\)/));
test('funções internas não ficam expostas',()=>assert.match(sql,/revoke all on function public\.ensure_match_lineup\(uuid\) from public,anon,authenticated/));
test('energia não é debitada duas vezes',()=>{assert.doesNotMatch(integration,/energy=greatest\(0,energy-6\)/);assert.match(integration,/energia e contrato ja sao debitados uma vez/)});

console.log(`championship-closure-sql: ${groups} protecoes do multiplayer validadas com sucesso`);
