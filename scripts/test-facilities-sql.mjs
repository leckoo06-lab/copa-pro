import assert from 'node:assert/strict';import{readFileSync}from'node:fs';const sql=readFileSync(new URL('../supabase/12-estadio-instalacoes.sql',import.meta.url),'utf8');let groups=0;const test=(n,f)=>{f();groups++};
test('quatro instalacoes e cinco niveis',()=>{for(const id of ['training_center','scouting_office','medical_department','stadium'])assert.match(sql,new RegExp(`\\('${id}',5`))});
test('custo tempo e beneficio no servidor',()=>{assert.match(sql,/coin_cost integer not null/);assert.match(sql,/build_seconds integer not null/);assert.match(sql,/benefit jsonb not null/)});
test('sem bonus competitivo do estadio',()=>assert.match(sql,/"competitive_bonus":0/));
test('uma obra ativa por clube',()=>assert.match(sql,/one_active_facility_upgrade_per_club/));
test('saldo debitado por funcao interna',()=>assert.match(sql,/apply_wallet_entry\(p_club_id,p_request_id,'facility_upgrade',-v_def\.coin_cost/));
test('cancelamento so em cinco minutos',()=>{assert.match(sql,/interval '5 minutes'/);assert.match(sql,/cancel_window_closed/)});
test('coleta usa relogio do servidor',()=>assert.match(sql,/if now\(\)<v_job\.completes_at/));
test('coleta protege conflito de nivel',()=>assert.match(sql,/facility_level_conflict/));
test('renda exige partida finalizada',()=>assert.match(sql,/status='completed'/));
test('derrota ainda ganha torcedores',()=>assert.match(sql,/when 'draw' then 18 else 8 end/));
test('recompensa de estadio e idempotente',()=>assert.match(sql,/primary key\(club_id,request_id\)/));
test('RLS e escrita direta negada',()=>{assert.ok((sql.match(/enable row level security/gi)??[]).length>=5);assert.match(sql,/revoke insert,update,delete/)});
console.log(`facilities-sql: ${groups} protecoes estruturais validadas com sucesso`);

