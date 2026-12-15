import assert from 'node:assert/strict';
import {readFileSync,mkdtempSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {createRequire} from 'node:module';
import {spawnSync} from 'node:child_process';
import {createServer} from 'node:net';
const require=createRequire(import.meta.url),runtime=process.env.PG_TEST_RUNTIME;
if(process.platform!=='win32'||!runtime)throw Error('Set PG_TEST_RUNTIME');
const {Client}=require(require.resolve('pg',{paths:[runtime]}));
const bin=join(runtime,'node_modules/@embedded-postgres/windows-x64/native/bin'),dir=mkdtempSync(join(tmpdir(),'copa-npc27-')),data=join(dir,'data');
const listener=createServer();await new Promise(r=>listener.listen(0,'127.0.0.1',r));const port=listener.address().port;await new Promise(r=>listener.close(r));
const run=(exe,args)=>{const result=spawnSync(join(bin,exe+'.exe'),args,{stdio:'ignore',windowsHide:true,timeout:30000});if(result.error||result.status)throw Error(exe+' failed: '+dir)};
const clients=[];let started=false,count=0;
const id=n=>`00000000-0000-0000-0000-${String(n).padStart(12,'0')}`;
async function connect(user){const c=new Client({host:'127.0.0.1',port,user:'postgres',database:'postgres'});await c.connect();clients.push(c);await c.query("set statement_timeout='15s'");if(user){await c.query("select set_config('request.jwt.claim.sub',$1,false)",[id(user)]);await c.query('set role authenticated')}return c}
const rpc=(db,name,args=[],types='')=>db.query(`select public.${name}(${args.map((_,i)=>'$'+(i+1)+(types.split(',')[i]||'')).join(',')}) as result`,args).then(r=>r.rows[0].result);
async function test(name,fn){await fn();count++;console.log('PASS '+name)}
try{
  run('initdb',['-D',data,'-U','postgres','-A','trust','--no-locale','-E','UTF8']);started=true;run('pg_ctl',['-D',data,'-l',join(dir,'postgres.log'),'-w','start','-o',`-h 127.0.0.1 -p ${port} -F`]);
  const db=await connect();await db.query(`create role anon;create role authenticated;create role service_role;create schema auth;
    create function auth.uid() returns uuid language sql stable as $$select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;
    create table public.clubs(id uuid primary key,owner_id uuid unique,name text not null);
    create table public.owned_players(id serial primary key,club_id uuid references public.clubs(id),is_starter boolean,overall integer);
    create table public.season_matches(id int primary key,status text);insert into public.season_matches values(1,'completed');`);
  for(let n=1;n<=3;n++){await db.query('insert into public.clubs values($1,$1,$2)',[id(n),'Club '+n]);await db.query('insert into public.owned_players(club_id,is_starter,overall) select $1,true,64 from generate_series(1,11)',[id(n)])}
  await db.query(readFileSync(new URL('../supabase/26-base-ligas-npcs.sql',import.meta.url),'utf8'));
  const migration=readFileSync(new URL('../supabase/27-ligas-piloto-partidas.sql',import.meta.url),'utf8');await db.query(migration);await db.query(migration);
  const a=await connect(1),b=await connect(2),other=await connect(3);
  await test('pilot is disabled by default and cannot be self-enabled',async()=>{assert.equal((await rpc(a,'get_my_npc_league')).enabled,false);await assert.rejects(()=>rpc(a,'join_my_npc_league'),/pilot_disabled/);await assert.rejects(()=>a.query('insert into league_v2.pilot_clubs values($1,true)',[id(1)]),/permission denied/)});
  await db.query('insert into league_v2.pilot_clubs values($1,true),($2,true),($3,true)',[id(1),id(2),id(3)]);
  const group=(await rpc(a,'join_my_npc_league')).group_id;await rpc(b,'join_my_npc_league');
  let snapshot=await rpc(a,'get_my_npc_league'),match=snapshot.matches.find(m=>m.round_no===1);
  const submit=(c,m,phase,tactic='balance')=>rpc(c,'submit_npc_league_decision',[m,phase,tactic],'::uuid,::smallint,::text');
  await test('snapshot has ten seats, nine own fixtures and no rival tactics',async()=>{assert.equal(snapshot.table.length,10);assert.equal(snapshot.matches.length,9);assert.ok(!JSON.stringify(snapshot).includes('tactic'));assert.equal(snapshot.table.filter(s=>s.kind==='human').length,2)});
  await test('outsider cannot submit another clubs match',async()=>{await assert.rejects(()=>submit(other,match.id,1),/match_not_found/);await assert.rejects(()=>submit(b,match.id,1),/match_not_found/)});
  await test('future fixtures and invalid phases are rejected',async()=>{await assert.rejects(()=>submit(a,snapshot.matches.find(m=>m.round_no===2).id,1),/match_not_due/);await assert.rejects(()=>submit(a,match.id,2),/invalid_phase/);await assert.rejects(()=>submit(a,match.id,1,'cheat'),/invalid_decision/)});
  await test('human preparation makes NPC respond and reaches halftime once under concurrency',async()=>{
    const burst=await Promise.all(Array.from({length:12},()=>connect(1)));await Promise.all(burst.map(c=>submit(c,match.id,1)));
    const current=(await rpc(a,'get_my_npc_league')).matches.find(m=>m.id===match.id);assert.equal(current.status,'halftime');assert.equal(current.my_first_sent,true);
    assert.equal((await db.query('select count(*)::int n from league_v2.phases where match_id=$1',[match.id])).rows[0].n,1);
    await assert.rejects(()=>submit(a,match.id,1,'attack'),/decision_locked/);
  });
  await test('second half completes exactly once and table derives from final score',async()=>{
    await submit(a,match.id,2,'attack');const before=(await db.query('select * from league_v2.matches where id=$1',[match.id])).rows[0];await submit(a,match.id,2,'attack');assert.deepEqual((await db.query('select * from league_v2.matches where id=$1',[match.id])).rows[0],before);assert.equal(before.status,'completed');
    const current=await rpc(a,'get_my_npc_league'),row=current.table.find(s=>s.slot===current.my_slot);assert.equal(row.played,1);assert.ok([0,1,3].includes(row.points));assert.equal(current.matches.find(m=>m.id===match.id).events.length,2);
  });
  await test('refresh resolves only due NPC fixtures without replaying completed games',async()=>{
    await rpc(a,'refresh_my_npc_league');const before=(await db.query('select * from league_v2.phases order by match_id,phase')).rows;await rpc(a,'refresh_my_npc_league');assert.deepEqual((await db.query('select * from league_v2.phases order by match_id,phase')).rows,before);
    assert.equal((await db.query("select count(*)::int n from league_v2.matches where group_id=$1 and round_no>1 and status<>'scheduled'",[group])).rows[0].n,0);
    assert.ok((await db.query("select count(*)::int n from league_v2.matches where group_id=$1 and status='completed'",[group])).rows[0].n>=4);
  });
  await test('human rival waits; expired halftime fills missing choice after 24 hours',async()=>{
    const m=(await db.query('select * from league_v2.matches where group_id=$1 and least(home_slot,away_slot)=1 and greatest(home_slot,away_slot)=2',[group])).rows[0];await db.query("update league_v2.matches set scheduled_at=now()-interval '1 minute' where id=$1",[m.id]);
    await submit(a,m.id,1);assert.equal((await db.query('select status from league_v2.matches where id=$1',[m.id])).rows[0].status,'prepared');await submit(b,m.id,1);await submit(a,m.id,2);
    await rpc(a,'refresh_my_npc_league');assert.equal((await db.query('select status from league_v2.matches where id=$1',[m.id])).rows[0].status,'halftime');
    await db.query("update league_v2.matches set halftime_at=now()-interval '25 hours' where id=$1",[m.id]);await rpc(a,'refresh_my_npc_league');assert.equal((await db.query('select status from league_v2.matches where id=$1',[m.id])).rows[0].status,'completed');
  });
  await test('revoking pilot disables actions and legacy remains untouched',async()=>{await db.query('update league_v2.pilot_clubs set enabled=false where club_id=$1',[id(1)]);assert.equal((await rpc(a,'get_my_npc_league')).enabled,false);await assert.rejects(()=>rpc(a,'refresh_my_npc_league'),/pilot_disabled/);assert.deepEqual((await db.query('select * from public.season_matches')).rows,[{id:1,status:'completed'}])});
  console.log(`NPC match pilot: ${count} real PostgreSQL groups passed. ${dir}`);
}finally{await Promise.all(clients.map(c=>c.end().catch(()=>{})));if(started)run('pg_ctl',['-D',data,'-w','stop','-m','fast'])}
