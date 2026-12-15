// Real isolated PostgreSQL verification. No production connection or credentials.
import assert from 'node:assert/strict';
import {readFileSync,mkdtempSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {createRequire} from 'node:module';
import {spawnSync} from 'node:child_process';
import {createServer} from 'node:net';
const require=createRequire(import.meta.url),runtime=process.env.PG_TEST_RUNTIME;
if(process.platform!=='win32'||!runtime)throw Error('Set PG_TEST_RUNTIME to isolated Windows PostgreSQL installation');
const {Client}=require(require.resolve('pg',{paths:[runtime]}));
const binaries=join(runtime,'node_modules/@embedded-postgres/windows-x64/native/bin');
const directory=mkdtempSync(join(tmpdir(),'copa-leagues-db26-')),dataDirectory=join(directory,'data');
const migration=readFileSync(new URL('../supabase/26-base-ligas-npcs.sql',import.meta.url),'utf8');
const id=n=>`00000000-0000-0000-0000-${String(n).padStart(12,'0')}`;
const listener=createServer();await new Promise(resolve=>listener.listen(0,'127.0.0.1',resolve));
const port=listener.address().port;await new Promise(resolve=>listener.close(resolve));
const run=(name,args)=>{const r=spawnSync(join(binaries,name+'.exe'),args,{stdio:'ignore',windowsHide:true,timeout:30000});if(r.error||r.status!==0)throw Error(`${name} failed; inspect ${directory}`)};
let started=false,groups=0;const clients=[];
async function connect(){const c=new Client({host:'127.0.0.1',port,database:'postgres',user:'postgres'});await c.connect();clients.push(c);await c.query("set statement_timeout='12s'");return c}
async function test(name,fn){await fn();groups++;console.log('PASS '+name)}
const enroll=(db,n)=>db.query('select * from league_v2.enroll_club($1)',[id(n)]).then(r=>r.rows[0]);
try{
  run('initdb',['-D',dataDirectory,'-U','postgres','-A','trust','--no-locale','-E','UTF8']);
  started=true;run('pg_ctl',['-D',dataDirectory,'-l',join(directory,'postgres.log'),'-w','start','-o',`-h 127.0.0.1 -p ${port} -F`]);
  const db=await connect();
  await db.query(`create role anon;create role authenticated;create role service_role;
    create table public.clubs(id uuid primary key,name text not null);
    create table public.season_matches(id int primary key,status text,home_goals int,away_goals int);
    insert into public.season_matches values(1,'completed',2,2);
    create table public.profiles(id uuid primary key);
    insert into public.profiles values('${id(1)}');`);
  for(let n=1;n<=50;n++)await db.query('insert into public.clubs values($1,$2)',[id(n),'Club '+n]);
  const legacy=(await db.query('select * from public.season_matches')).rows;
  await test('migration is additive and can be reapplied',async()=>{await db.query(migration);await db.query(migration);assert.equal((await db.query('select count(*)::int n from league_v2.groups')).rows[0].n,0)});
  let first;
  await test('first person creates a full league, without fake profiles',async()=>{
    first=await enroll(db,1);
    assert.equal((await db.query('select count(*)::int n from league_v2.seats where group_id=$1',[first.group_id])).rows[0].n,10);
    assert.equal((await db.query("select count(*)::int n from league_v2.seats where kind='npc'")).rows[0].n,9);
    assert.equal((await db.query('select count(*)::int n from public.profiles')).rows[0].n,1);
  });
  await test('45 unique pairs and exactly one game per seat per round',async()=>{
    const matches=(await db.query('select * from league_v2.matches where group_id=$1',[first.group_id])).rows;
    assert.equal(matches.length,45);const pairs=new Set(matches.map(m=>[m.home_slot,m.away_slot].sort((a,b)=>a-b).join(':')));assert.equal(pairs.size,45);
    for(let round=1;round<=9;round++){const roundMatches=matches.filter(m=>m.round_no===round);assert.equal(roundMatches.length,5);assert.equal(new Set(roundMatches.flatMap(m=>[m.home_slot,m.away_slot])).size,10)}
  });
  await test('20 concurrent requests for one club yield one seat',async()=>{
    const burst=await Promise.all(Array.from({length:20},()=>connect()));const entries=await Promise.all(burst.map(c=>enroll(c,2)));
    assert.equal(new Set(entries.map(e=>e.group_id+':'+e.slot)).size,1);assert.equal(entries[0].group_id,first.group_id);
    assert.equal((await db.query('select count(*)::int n from league_v2.memberships where club_id=$1',[id(2)])).rows[0].n,1);
  });
  await test('replacement invalidates a queued NPC preparation',async()=>{
    const match=(await db.query('select * from league_v2.matches where group_id=$1 and (home_slot=2 or away_slot=2) order by round_no limit 1',[first.group_id])).rows[0];
    await assert.rejects(()=>db.query('select league_v2.prepare_match($1,1,1)',[match.id]),/participant_changed/);
    const revisions=(await db.query('select slot,revision from league_v2.seats where group_id=$1',[first.group_id])).rows;
    const hr=revisions.find(s=>s.slot===match.home_slot).revision,ar=revisions.find(s=>s.slot===match.away_slot).revision;
    await db.query('select league_v2.prepare_match($1,$2,$3)',[match.id,hr,ar]);
    const before=(await db.query('select * from league_v2.matches where id=$1',[match.id])).rows;
    await db.query('select league_v2.prepare_match($1,$2,$3)',[match.id,hr,ar]);
    assert.deepEqual((await db.query('select * from league_v2.matches where id=$1',[match.id])).rows,before);
  });
  await test('prepared NPCs are not replaced; overflow creates full new groups',async()=>{
    const protectedSeats=(await db.query("select distinct s.slot from league_v2.seats s join league_v2.matches m on m.group_id=s.group_id and s.slot in (m.home_slot,m.away_slot) where s.group_id=$1 and s.kind='npc' and m.status='prepared'",[first.group_id])).rows.map(r=>r.slot);
    assert.ok(protectedSeats.length);
    const burst=await Promise.all(Array.from({length:15},()=>connect()));await Promise.all(burst.map((c,i)=>enroll(c,i+3)));
    for(const slot of protectedSeats)assert.equal((await db.query('select kind from league_v2.seats where group_id=$1 and slot=$2',[first.group_id,slot])).rows[0].kind,'npc');
    const counts=(await db.query('select group_id,count(*)::int n from league_v2.seats group by group_id')).rows;assert.ok(counts.length>=2);assert.ok(counts.every(r=>r.n===10));
    assert.equal((await db.query('select count(distinct club_id)::int n from league_v2.memberships')).rows[0].n,17);
  });
  await test('transaction rollback leaves no partial membership',async()=>{
    const before=(await db.query('select * from league_v2.seats order by group_id,slot')).rows;
    await db.query('begin');await enroll(db,40);await db.query('rollback');
    assert.deepEqual((await db.query('select * from league_v2.seats order by group_id,slot')).rows,before);
    await assert.rejects(()=>enroll(db,999),/club_missing/);
  });
  await test('client roles cannot enroll, prepare, read or write internal tables',async()=>{
    for(const role of ['anon','authenticated']){const c=await connect();await c.query('set role '+role);await assert.rejects(()=>enroll(c,1),/permission denied/);await assert.rejects(()=>c.query('select * from league_v2.seats'),/permission denied/);}
    const server=await connect();await server.query('set role service_role');assert.equal((await enroll(server,1)).group_id,first.group_id);await assert.rejects(()=>server.query("update league_v2.seats set kind='npc'"),/permission denied/);
  });
  await test('higher category NPCs have higher fixed strength and legacy is unchanged',async()=>{
    const gid=(await db.query('select league_v2.create_group(4::smallint) id')).rows[0].id;
    const min=(await db.query('select min(npc_strength)::int n from league_v2.seats where group_id=$1',[gid])).rows[0].n;assert.ok(min>=80);
    assert.deepEqual((await db.query('select * from public.season_matches')).rows,legacy);assert.equal((await db.query('select count(*)::int n from public.clubs')).rows[0].n,50);
  });
  console.log(`NPC leagues: ${groups} real PostgreSQL groups passed. Temporary database: ${directory}`);
}finally{await Promise.all(clients.map(c=>c.end().catch(()=>{})));if(started)run('pg_ctl',['-D',dataDirectory,'-w','stop','-m','fast'])}
