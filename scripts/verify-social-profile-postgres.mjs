// Isolated Windows PostgreSQL test. No Supabase URL, credentials or real accounts.
// PG_TEST_RUNTIME: separate installation of pg and @embedded-postgres/windows-x64.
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
const directory=mkdtempSync(join(tmpdir(),'copa-social-db25-')),dataDirectory=join(directory,'data');
const migration=readFileSync(new URL('../supabase/25-perfil-social-concorrencia.sql',import.meta.url),'utf8');
const baseline=readFileSync(new URL('./fixtures/ensure-social-before25.sql',import.meta.url),'utf8');
const user=n=>`00000000-0000-0000-0000-${String(n).padStart(12,'0')}`;
const listener=createServer();await new Promise(resolve=>listener.listen(0,'127.0.0.1',resolve));
const port=listener.address().port;await new Promise(resolve=>listener.close(resolve));
const run=(name,args)=>{const r=spawnSync(join(binaries,name+'.exe'),args,{stdio:'ignore',windowsHide:true,timeout:30000});if(r.error||r.status!==0)throw Error(`${name}: ${r.error||r.status}; inspect ${directory}`);};
let started=false,groups=0;const clients=[];
async function connect(label,uid){const c=new Client({host:'127.0.0.1',port,database:'postgres',user:'postgres',application_name:label});await c.connect();clients.push(c);await c.query("set statement_timeout='8s'");if(uid)await c.query("select set_config('request.jwt.claim.sub',$1,false)",[uid]);return c;}
async function test(name,fn){await fn();groups++;console.log('PASS '+name);}
const call='select public.ensure_social_profile() as code';
const settled=p=>p.then(value=>({ok:true,value}),error=>({ok:false,error}));
try{
  run('initdb',['-D',dataDirectory,'-U','postgres','-A','trust','--no-locale','-E','UTF8']);
  started=true;run('pg_ctl',['-D',dataDirectory,'-l',join(directory,'postgres.log'),'-w','start','-o',`-h 127.0.0.1 -p ${port} -F`]);
  const db=await connect('social25-admin'),a=await connect('social25-a',user(1)),b=await connect('social25-b',user(1)),other=await connect('social25-other',user(2));
  await db.query(`create role anon;create role authenticated;create role service_role;
    create schema auth;create schema extensions;
    create function auth.uid() returns uuid language sql stable as $$select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;
    create table public.profiles(id uuid primary key);
    create table public.social_profiles(user_id uuid primary key references public.profiles(id) on delete cascade,
      friend_code text not null unique check(friend_code~'^[A-Z0-9]{3}-[A-Z0-9]{3}$'),
      allow_friend_requests boolean not null default true,allow_challenges boolean not null default true,
      created_at timestamptz not null default now(),updated_at timestamptz not null default now());
    create sequence public.test_random_calls;
    -- Test-only random-byte replacement permits deterministic collisions, NOT cryptographic testing.
    create function extensions.gen_random_bytes(n int) returns bytea language plpgsql volatile as $$
      declare i bigint:=nextval('public.test_random_calls');mode text:=current_setting('test.code_mode',true);
      begin
        if mode='always' or (mode='once' and i<=2) then return decode('abcdef','hex');end if;
        return decode(substr(md5(random()::text),1,n*2),'hex');
      end$$;
    insert into public.profiles values('${user(1)}'),('${user(2)}');
  `);
  await db.query(baseline);await db.query('revoke all on function public.ensure_social_profile() from public,anon;grant execute on function public.ensure_social_profile() to authenticated;');
  const meta=async()=>(await db.query("select oid,proowner,proacl::text from pg_proc where oid='public.ensure_social_profile()'::regprocedure")).rows;
  const before=await meta();
  const reset=async()=>{await db.query('delete from public.social_profiles;alter sequence public.test_random_calls restart with 1');await a.query("set test.code_mode='normal'");};
  const count=async()=>Number((await db.query('select count(*) as n from public.social_profiles')).rows[0].n);
  const rows=async()=>(await db.query('select * from public.social_profiles order by user_id')).rows;
  const waitLocks=async n=>{
    const deadline=Date.now()+4000;
    while(Date.now()<deadline){
      const result=await db.query("select count(*) as n from pg_stat_activity where application_name in ('social25-a','social25-b') and wait_event_type='Lock'");
      if(Number(result.rows[0].n)===n)return;
      await new Promise(resolve=>setTimeout(resolve,20));
    }throw Error('Concurrent callers failed to reach the PostgreSQL lock barrier');
  };
  const race=async(clientsToCall,rollback=false)=>{
    await db.query('begin');await db.query("insert into public.social_profiles(user_id,friend_code,allow_friend_requests,allow_challenges) values($1,'ABC-DEF',false,false)",[user(1)]);
    const pending=clientsToCall.map(c=>settled(c.query(call)));
    try{await waitLocks(clientsToCall.length);await db.query(rollback?'rollback':'commit');}
    catch(error){await db.query('rollback');await Promise.all(pending);throw error;}
    return Promise.all(pending);
  };
  await test('old function loops until timeout after a concurrent profile commits',async()=>{
    await reset();await a.query("set statement_timeout='1500ms'");const result=(await race([a]))[0];
    assert.equal(result.ok,false);assert.equal(result.error.code,'57014');assert.equal(await count(),1);await a.query("set statement_timeout='8s'");
  });
  await test('migration applies twice and preserves function identity, owner and ACL',async()=>{
    await db.query(migration);await db.query(migration);assert.deepEqual(await meta(),before);
  });
  await test('two blocked callers reread the committed code and preserve preferences',async()=>{
    await reset();const result=await race([a,b]);assert.ok(result.every(r=>r.ok));assert.ok(result.every(r=>r.value.rows[0].code==='ABC-DEF'));
    assert.equal(await count(),1);const row=(await rows())[0];assert.equal(row.allow_friend_requests,false);assert.equal(row.allow_challenges,false);
  });
  await test('concurrent writer rollback allows a single creation',async()=>{
    await reset();const result=await race([a,b],true);assert.ok(result.every(r=>r.ok));assert.equal(result[0].value.rows[0].code,result[1].value.rows[0].code);assert.equal(await count(),1);
  });
  await test('20 independent sessions return the same code for one new user',async()=>{
    await reset();const burst=await Promise.all(Array.from({length:20},(_,i)=>connect('social25-burst-'+i,user(1))));
    const result=await Promise.all(burst.map(c=>c.query(call)));const codes=result.map(r=>r.rows[0].code);
    assert.equal(new Set(codes).size,1);assert.match(codes[0],/^[A-F0-9]{3}-[A-F0-9]{3}$/);assert.equal(await count(),1);
  });
  await test('existing profile is returned without updating code, preferences or timestamps',async()=>{
    const saved=await rows();await a.query("set test.code_mode='always'");assert.equal((await a.query(call)).rows[0].code,saved[0].friend_code);assert.deepEqual(await rows(),saved);
  });
  await test('friend-code collision retries and never returns another users code',async()=>{
    await reset();await db.query("insert into public.social_profiles(user_id,friend_code) values($1,'ABC-ABC')",[user(2)]);await a.query("set test.code_mode='once'");
    const code=(await a.query(call)).rows[0].code;assert.notEqual(code,'ABC-ABC');assert.equal(await count(),2);
    assert.ok(Number((await db.query('select last_value from public.test_random_calls')).rows[0].last_value)>=4);
  });
  await test('permanent collisions stop after exactly 16 attempts without partial insertion',async()=>{
    await reset();await db.query("insert into public.social_profiles(user_id,friend_code) values($1,'ABC-ABC')",[user(2)]);await a.query("set test.code_mode='always'");
    await assert.rejects(()=>a.query(call),/friend_code_generation_failed/);assert.equal(await count(),1);
    assert.equal(Number((await db.query('select last_value from public.test_random_calls')).rows[0].last_value),32);
  });
  await test('different users receive their own profiles',async()=>{
    await reset();const result=await Promise.all([a.query(call),other.query(call)]);assert.equal(await count(),2);assert.notEqual(result[0].rows[0].code,result[1].rows[0].code);
  });
  await test('missing login, missing parent and anon are rejected; authenticated still works',async()=>{
    await reset();await assert.rejects(()=>db.query(call),/not_authenticated/);
    const missing=await connect('social25-missing',user(99));await assert.rejects(()=>missing.query(call),e=>e.code==='23503');
    await a.query('set role anon');await assert.rejects(()=>a.query(call),/permission denied for function ensure_social_profile/);await a.query('reset role');assert.equal(await count(),0);
    await a.query('set role authenticated');await a.query(call);await a.query('reset role');assert.equal(await count(),1);
  });
  await test('transaction rollback and unexpected insert errors leave no profile',async()=>{
    await reset();await a.query('begin');await a.query(call);await a.query('rollback');assert.equal(await count(),0);
    await db.query("create function public.test_fail_insert() returns trigger language plpgsql as $$begin raise exception 'test_insert_failure';end$$;create trigger test_fail before insert on public.social_profiles for each row execute function public.test_fail_insert()");
    await assert.rejects(()=>a.query(call),/test_insert_failure/);assert.equal(await count(),0);await db.query('drop trigger test_fail on public.social_profiles');
  });
  await test('different deployed definition aborts migration without overwriting',async()=>{
    await db.query("create or replace function public.ensure_social_profile() returns text language plpgsql security definer set search_path=public as $$begin return 'different_version';end$$");
    await assert.rejects(()=>db.query(migration),/definition_changed/);await db.query('rollback');
    assert.match((await db.query("select prosrc from pg_proc where oid='public.ensure_social_profile()'::regprocedure")).rows[0].prosrc,/different_version/);
  });
  console.log(`social-profile-postgres: ${groups} groups passed; no production access`);
}finally{
  await Promise.all(clients.map(c=>c.end()));
  if(started)run('pg_ctl',['-D',dataDirectory,'-w','stop','-m','fast']);
  console.log('Stopped test server. Synthetic data retained at '+directory);
}
