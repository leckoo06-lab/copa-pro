// Windows-only isolated PostgreSQL test. No remote URL, credentials or production data.
// PG_TEST_RUNTIME must contain pg and @embedded-postgres/windows-x64, installed separately.
import assert from 'node:assert/strict';
import {readFileSync,mkdtempSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {createRequire} from 'node:module';
import {spawnSync} from 'node:child_process';
import {createServer} from 'node:net';
const require=createRequire(import.meta.url);
const runtime=process.env.PG_TEST_RUNTIME;
if(process.platform!=='win32'||!runtime)throw Error('Set PG_TEST_RUNTIME to an isolated Windows PostgreSQL installation');
const {Client}=require(require.resolve('pg',{paths:[runtime]}));
const binaries=join(runtime,'node_modules/@embedded-postgres/windows-x64/native/bin');
const directory=mkdtempSync(join(tmpdir(),'copa-mission-db24-'));
const dataDirectory=join(directory,'data');
const migration=readFileSync(new URL('../supabase/24-missoes-coleta-atomica.sql',import.meta.url),'utf8');
const baseline=readFileSync(new URL('./fixtures/collect-mission-before24.sql',import.meta.url),'utf8');
const user1='00000000-0000-0000-0000-000000000001',user2='00000000-0000-0000-0000-000000000002';
const listener=createServer();await new Promise(resolve=>listener.listen(0,'127.0.0.1',resolve));
const port=listener.address().port;await new Promise(resolve=>listener.close(resolve));
const run=(name,args)=>{const r=spawnSync(join(binaries,name+'.exe'),args,{stdio:'ignore',windowsHide:true,timeout:30000});if(r.error||r.status!==0)throw Error(`${name}: ${r.error||r.status}; inspect ${directory}`);};
let started=false,groups=0;const clients=[];
async function connect(label,user){const c=new Client({host:'127.0.0.1',port,database:'postgres',user:'postgres',application_name:label});await c.connect();clients.push(c);await c.query("set statement_timeout='10s'");if(user)await c.query("select set_config('request.jwt.claim.sub',$1,false)",[user]);return c;}
async function test(name,fn){await fn();groups++;console.log('PASS '+name);}
const collect='select * from public.collect_mission()';
try{
  run('initdb',['-D',dataDirectory,'-U','postgres','-A','trust','--no-locale','-E','UTF8']);
  started=true;run('pg_ctl',['-D',dataDirectory,'-l',join(directory,'postgres.log'),'-w','start','-o',`-h 127.0.0.1 -p ${port} -F`]);
  const db=await connect('mission24-admin'),a=await connect('mission24-a',user1),b=await connect('mission24-b',user1),other=await connect('mission24-other',user2);
  await db.query(`create role anon;create role authenticated;create role service_role;
    create schema auth;
    create function auth.uid() returns uuid language sql stable as $$select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;
    create table public.profiles(id uuid primary key,xp int not null default 0,level int not null default 1,coins int not null default 100,points int not null default 0);
    create table public.mission_defs(key text primary key,xp int not null,coins int not null,points int not null);
    create table public.active_missions(profile_id uuid primary key references public.profiles,mission_key text not null references public.mission_defs,ends_at timestamptz not null);
    create function public.level_for_xp(p_xp int) returns int language sql immutable as $$select greatest(1,floor(sqrt(greatest(p_xp,0)::numeric/50))::int+1)$$;
    insert into public.profiles(id) values('${user1}'),('${user2}');
    insert into public.mission_defs values('treino',20,30,10);
  `);
  await db.query(baseline);
  await db.query('revoke all on function public.collect_mission() from public,anon;grant execute on function public.collect_mission() to authenticated,service_role;');
  const meta=async()=> (await db.query("select oid,proowner,proacl::text from pg_proc where oid='public.collect_mission()'::regprocedure")).rows;
  const before=await meta();
  const reset=async()=>{await db.query("delete from public.active_missions;update public.profiles set xp=0,level=1,coins=100,points=0");await db.query("insert into public.active_missions values($1,'treino',now()-interval '1 minute')",[user1]);};
  const profile=async()=> (await db.query('select xp,level,coins,points from public.profiles where id=$1',[user1])).rows[0];
  const count=async()=>Number((await db.query('select count(*) as n from public.active_missions')).rows[0].n);
  const settled=p=>p.then(value=>({ok:true,value}),error=>({ok:false,error}));
  const locks=async()=>{
    const deadline=Date.now()+6000;
    while(Date.now()<deadline){
      const n=Number((await db.query("select count(*) as n from pg_stat_activity where application_name in ('mission24-a','mission24-b') and wait_event_type='Lock'")).rows[0].n);
      if(n===2)return;
      await new Promise(resolve=>setTimeout(resolve,30));
    }
    throw Error('Both concurrent clients did not reach the lock barrier');
  };
  // Hold the profile row so both calls definitely overlap; observe actual PostgreSQL locks.
  const race=async({extraXp=0,rollback=false}={})=>{
    await db.query('begin');await db.query('select id from public.profiles where id=$1 for update',[user1]);
    const pending=[settled(a.query(collect)),settled(b.query(collect))];
    try{await locks();if(extraXp)await db.query('update public.profiles set xp=xp+$1 where id=$2',[extraXp,user1]);await db.query(rollback?'rollback':'commit');}
    catch(error){await db.query('rollback');await Promise.all(pending);throw error;}
    return Promise.all(pending);
  };
  await test('old function reproduces double coins and points with two overlapping sessions',async()=>{
    await reset();const results=await race();assert.equal(results.filter(r=>r.ok).length,2);
    assert.equal((await profile()).coins,160);assert.equal((await profile()).points,20);
  });
  await test('migration applies, reapplies and preserves OID/owner/ACL',async()=>{
    await db.query(migration);await db.query(migration);assert.deepEqual(await meta(),before);
  });
  await test('two simultaneous calls award only once; concurrent XP increment is preserved',async()=>{
    await reset();const results=await race({extraXp:50});assert.equal(results.filter(r=>r.ok).length,1);
    assert.match(results.find(r=>!r.ok).error.message,/sem missao ativa/);
    assert.deepEqual(await profile(),{xp:70,level:2,coins:130,points:10});assert.equal(await count(),0);
  });
  await test('20 same-account requests award once, including retries',async()=>{
    await reset();const burst=await Promise.all(Array.from({length:20},(_,i)=>connect('mission24-burst-'+i,user1)));
    const results=await Promise.all(burst.map(c=>settled(c.query(collect))));
    assert.equal(results.filter(r=>r.ok).length,1);for(const r of results.filter(r=>!r.ok))assert.match(r.error.message,/sem missao ativa/);
    assert.deepEqual(await profile(),{xp:20,level:1,coins:130,points:10});assert.equal(await count(),0);
  });
  await test('not logged in, other user and unfinished mission cannot collect',async()=>{
    await reset();await assert.rejects(()=>db.query(collect),/not authenticated/);
    await assert.rejects(()=>other.query(collect),/sem missao ativa/);
    await db.query("update public.active_missions set ends_at=now()+interval '1 hour'");
    await assert.rejects(()=>a.query(collect),/missao ainda nao terminou/);
    assert.deepEqual(await profile(),{xp:0,level:1,coins:100,points:0});assert.equal(await count(),1);
  });
  await test('independent users can both collect their own mission',async()=>{
    await reset();await db.query("insert into public.active_missions values($1,'treino',now()-interval '1 minute')",[user2]);
    await Promise.all([a.query(collect),other.query(collect)]);
    assert.equal(await count(),0);const rows=(await db.query('select coins from public.profiles')).rows;assert.ok(rows.every(r=>r.coins===130));
  });
  await test('transaction rollback restores mission and reward; retry succeeds once',async()=>{
    await reset();await a.query('begin');await a.query(collect);await a.query('rollback');
    assert.equal(await count(),1);assert.equal((await profile()).coins,100);
    await a.query(collect);await assert.rejects(()=>b.query(collect),/sem missao ativa/);assert.equal((await profile()).coins,130);
  });
  await test('failure deleting mission rolls back the prior reward update',async()=>{
    await reset();await db.query("create function public.test_fail_delete() returns trigger language plpgsql as $$begin raise exception 'test_delete_failure';end$$;create trigger test_fail before delete on public.active_missions for each row execute function public.test_fail_delete()");
    await assert.rejects(()=>a.query(collect),/test_delete_failure/);
    assert.equal((await profile()).coins,100);assert.equal(await count(),1);
    await db.query('drop trigger test_fail on public.active_missions');await a.query(collect);assert.equal((await profile()).coins,130);
  });
  await test('anon stays denied and authenticated keeps legitimate execution',async()=>{
    await reset();await a.query('set role anon');await assert.rejects(()=>a.query(collect),/permission denied for function collect_mission/);await a.query('reset role');
    await a.query('set role authenticated');await a.query(collect);await a.query('reset role');assert.equal((await profile()).coins,130);
  });
  await test('unexpected definition aborts without overwriting it',async()=>{
    await db.query("create or replace function public.collect_mission() returns public.profiles language plpgsql security definer set search_path=public as $$begin raise exception 'different_version';end$$");
    await assert.rejects(()=>db.query(migration),/definition_changed/);await db.query('rollback');
    assert.match((await db.query("select prosrc from pg_proc where oid='public.collect_mission()'::regprocedure")).rows[0].prosrc,/different_version/);
  });
  console.log(`mission-collection-postgres: ${groups} groups passed; isolated native PostgreSQL, no production access`);
}finally{
  await Promise.all(clients.map(c=>c.end()));
  if(started)run('pg_ctl',['-D',dataDirectory,'-w','stop','-m','fast']);
  console.log('Stopped test server. Synthetic test data retained at '+directory);
}
