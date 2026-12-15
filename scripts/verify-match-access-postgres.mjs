// Run with PGLITE_TEST_RUNTIME pointing to a separate npm installation of
// @electric-sql/pglite. No production connection, credentials, or user data.
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createRequire} from 'node:module';
import {pathToFileURL} from 'node:url';
const require=createRequire(import.meta.url);
if(!process.env.PGLITE_TEST_RUNTIME)throw Error('Set PGLITE_TEST_RUNTIME to an isolated PGlite installation');
const {PGlite}=await import(pathToFileURL(require.resolve('@electric-sql/pglite',{paths:[process.env.PGLITE_TEST_RUNTIME]})).href);
const db=new PGlite();
const baseline=JSON.parse(readFileSync(new URL('./fixtures/match-access-before23.json',import.meta.url),'utf8'));
const migration=readFileSync(new URL('../supabase/23-partidas-autorizacao.sql',import.meta.url),'utf8');
const uuid=n=>`00000000-0000-0000-0000-${String(n).padStart(12,'0')}`;
let groups=0;
async function test(name,fn){await fn();groups++;console.log('PASS '+name);}
const one=async sql=>(await db.query(sql)).rows[0];
const asUser=async n=>{await db.query("select set_config('request.jwt.claim.sub',$1,false)",[n?uuid(n):'']);};
const calls=id=>[
 `select public.ready_for_season_match('${id}','Equilibrada','good_luck')`,
 `select public.send_season_match_message('${id}','well_played')`,
 `select public.submit_halftime_decision('${id}','${uuid(900)}','balance','Equilibrada')`,
 `select public.resolve_expired_halftime('${id}')`
];
try{
  await db.exec(`
    create role anon; create role authenticated; create role service_role;
    create schema auth;
    create function auth.uid() returns uuid language sql stable as $$select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;
    create table public.clubs(id uuid primary key,owner_id uuid unique,level integer);
    create table public.tactics(id text primary key,unlock_level integer,active boolean);
    create table public.season_matches(id uuid primary key,home_club_id uuid,away_club_id uuid,
      status text,home_ready boolean default false,away_ready boolean default false,
      home_message text,away_message text,halftime_at timestamptz,home_tactic text,away_tactic text,
      halftime_auto_resolved boolean default false);
    create table public.season_match_preparations(match_id uuid,club_id uuid not null,tactic text,message text,prepared_at timestamptz,primary key(match_id,club_id));
    create table public.match_simulations(match_id uuid primary key,home_lineup_id uuid,away_lineup_id uuid);
    create table public.lineup_slots(lineup_id uuid,player_id uuid);
    create table public.owned_players(id uuid primary key,club_id uuid,energy integer,contract_matches integer);
    create table public.match_halftime_decisions(match_id uuid,club_id uuid not null,request_id uuid,mentality text,tactic text,
      outgoing_player_id uuid,incoming_player_id uuid,submitted_at timestamptz,primary key(match_id,club_id));
    create table public.match_events(match_id uuid,sequence integer,minute integer,event_type text,side text,payload jsonb,primary key(match_id,sequence));
    create table public.test_simulations(match_id uuid,phase integer);
    create function public.simulate_match_phase(p_id uuid,p_phase integer) returns public.season_matches language plpgsql as $$
      declare m public.season_matches; begin
      insert into public.test_simulations values(p_id,p_phase);
      update public.season_matches set status=case when p_phase=1 then 'halftime' else 'completed' end where id=p_id returning * into m;
      return m;end $$;
    insert into public.clubs values('${uuid(11)}','${uuid(1)}',10),('${uuid(12)}','${uuid(2)}',10),('${uuid(13)}','${uuid(3)}',10);
    insert into public.tactics values('Equilibrada',1,true);
    insert into public.season_matches(id,home_club_id,away_club_id,status,halftime_at)
    values('${uuid(100)}','${uuid(11)}','${uuid(12)}','halftime',now()-interval '25 hours');
    insert into public.match_simulations values('${uuid(100)}','${uuid(201)}','${uuid(202)}');
  `);
  for(const fn of baseline){await db.exec(fn.definition+';');await db.exec(`revoke all on function ${fn.signature} from public,anon;grant execute on function ${fn.signature} to authenticated,service_role;`);}
  const permissions=()=>db.query("select oid,proowner,proacl::text from pg_proc where oid in ('public.ready_for_season_match(uuid,text,text)'::regprocedure,'public.send_season_match_message(uuid,text)'::regprocedure,'public.submit_halftime_decision(uuid,uuid,text,text,uuid,uuid)'::regprocedure,'public.resolve_expired_halftime(uuid)'::regprocedure) order by oid");
  const before=(await permissions()).rows;
  await test('baseline reproduces no-club message mutation in isolated database',async()=>{
    await asUser(4);await db.query(calls(uuid(100))[1]);
    assert.equal((await one('select away_message from public.season_matches')).away_message,'well_played');
    await db.exec('update public.season_matches set away_message=null');
  });
  await test('migration applies and can be repeated',async()=>{await db.exec(migration);await db.exec(migration);});
  await test('function OIDs, owners and permissions unchanged',async()=>assert.deepEqual((await permissions()).rows,before));
  const snapshot=async()=>JSON.stringify((await db.query(`select row_to_json(m) as row from public.season_matches m order by id`)).rows);
  await test('no login / no club / outsider rejected by all four functions without match mutation',async()=>{
    const saved=await snapshot();
    for(const [user,error] of [[null,/not_authenticated/],[4,/club_missing/],[3,/match_not_found/]]){
      await asUser(user);for(const sql of calls(uuid(100)))await assert.rejects(()=>db.query(sql),error);
    }
    assert.equal(await snapshot(),saved);
    for(const table of ['test_simulations','match_halftime_decisions','match_events','season_match_preparations'])assert.equal((await one(`select count(*)::int as n from public.${table}`)).n,0);
  });
  await test('nonexistent matches rejected by all four functions',async()=>{await asUser(1);for(const sql of calls(uuid(999)))await assert.rejects(()=>db.query(sql),/match_not_found/);});
  await test('outsider denied even when an opponent field is NULL',async()=>{
    await db.exec(`update public.season_matches set away_club_id=null where id='${uuid(100)}'`);await asUser(3);
    for(const sql of calls(uuid(100)))await assert.rejects(()=>db.query(sql),/match_not_found/);
    await db.exec(`update public.season_matches set away_club_id='${uuid(12)}' where id='${uuid(100)}'`);
  });
  await test('both legitimate participants can send only their own message',async()=>{
    await asUser(1);await db.query(calls(uuid(100))[1]);assert.equal((await one('select home_message from public.season_matches')).home_message,'well_played');
    assert.equal((await one('select away_message from public.season_matches')).away_message,null);
    await asUser(2);await db.query(calls(uuid(100))[1]);assert.equal((await one('select away_message from public.season_matches')).away_message,'well_played');
  });
  await test('both participants prepare and simulation starts only after both',async()=>{
    await db.exec("update public.season_matches set status='scheduled'");
    await asUser(1);await db.query(calls(uuid(100))[0]);assert.equal((await one('select count(*)::int as n from public.test_simulations')).n,0);
    await asUser(2);await db.query(calls(uuid(100))[0]);assert.equal((await one('select phase from public.test_simulations')).phase,1);
  });
  await test('legitimate halftime decisions stored, second phase waits for both',async()=>{
    await asUser(1);await db.query(calls(uuid(100))[2]);assert.equal((await one('select count(*)::int as n from public.test_simulations where phase=2')).n,0);
    await asUser(2);await db.query(calls(uuid(100))[2]);assert.equal((await one('select count(*)::int as n from public.test_simulations where phase=2')).n,1);
  });
  await test('no-club cannot read a completed match via early return',async()=>{await asUser(4);for(const sql of calls(uuid(100)))await assert.rejects(()=>db.query(sql),/club_missing/);});
  await test('auto-resolution honors 24 hours and remains participant-only',async()=>{
    await db.exec("truncate public.test_simulations,public.match_halftime_decisions;update public.season_matches set status='halftime',halftime_at=now(),halftime_auto_resolved=false");
    await asUser(1);await db.query(calls(uuid(100))[3]);assert.equal((await one('select count(*)::int as n from public.test_simulations')).n,0);
    await db.exec("update public.season_matches set halftime_at=now()-interval '25 hours'");
    await asUser(2);await db.query(calls(uuid(100))[3]);assert.equal((await one('select halftime_auto_resolved from public.season_matches')).halftime_auto_resolved,true);
    assert.equal((await one('select count(*)::int as n from public.match_halftime_decisions')).n,2);
  });
  await test('unexpected function change aborts migration instead of overwriting',async()=>{
    await db.exec("create or replace function public.send_season_match_message(p_match_id uuid,p_message text) returns public.season_matches language plpgsql security definer set search_path=public as $$begin raise exception 'different_version';end$$;");
    await assert.rejects(()=>db.exec(migration),/definition_changed/);await db.exec('rollback');
    assert.match((await one("select prosrc from pg_proc where oid='public.send_season_match_message(uuid,text)'::regprocedure")).prosrc,/different_version/);
  });
  console.log(`match-access-postgres: ${groups} grupos aprovados em PostgreSQL isolado; sem acesso a producao`);
}finally{await db.close();}
