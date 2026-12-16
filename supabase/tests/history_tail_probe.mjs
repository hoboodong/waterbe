// Run only in an empty in-memory PostgreSQL (tested with @electric-sql/pglite 0.3.14).
// node supabase/tests/history_tail_probe.mjs [path to PGlite dist/index.js]
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {pathToFileURL} from 'node:url';
const {PGlite} = await import(process.argv[2] ? pathToFileURL(process.argv[2]).href : '@electric-sql/pglite');
const db = new PGlite();
const migration = name => readFileSync(new URL('../migrations/'+name+'.sql',import.meta.url),'utf8').replaceAll('\r','');
const baseline = readFileSync(new URL('./fixtures/history_pre_io.sql.txt',import.meta.url),'utf8').replaceAll('\r','');
const patch = migration('20261216075000_waterbe_history_tail_probe');
const status = async () => (await db.query('select waterbe_ops.copy_status() as result')).rows[0].result;
const cost = async () => {
  const sql = (await db.query("select prosrc from pg_proc where oid='waterbe_ops.copy_status()'::regprocedure")).rows[0].prosrc;
  const plan = (await db.query('explain(analyze, buffers,format json) '+sql)).rows[0]['QUERY PLAN'][0].Plan;
  const relation = p => p['Relation Name']==='waterbe_operation_history' ? p : p.Plans?.map(relation).find(Boolean);
  const node = relation(plan);
  return {pages:node['Shared Hit Blocks']+node['Shared Read Blocks'],kind:node['Node Type'],rows:node['Actual Rows']+(node['Rows Removed by Filter']??0)};
};
const definitions = async () => (await db.query("select proname,proacl,prosrc from pg_proc where pronamespace='waterbe_ops'::regnamespace order by 1")).rows;
try {
  // PGlite defaults to enable_seqscan=off; exercise the normal Postgres planner.
  await db.exec(`
    set enable_seqscan=on;
    create schema waterbe_ops; create schema caspi_link; create schema net;
    create role anon; create role authenticated; create role service_role;
    create table waterbe_ops.control(id boolean primary key,live boolean,backup_enabled boolean,backup_checked timestamptz,first_seq bigint,last_check timestamptz,alarm text,started_at timestamptz);
    create table waterbe_ops.packs(id bigint generated always as identity primary key,stream text,parent text,start_seq bigint,last_seq bigint,state text default 'queued',digest text,queued_at timestamptz default now(),done_at timestamptz,request_id bigint,token uuid,ticket uuid);
    create table waterbe_ops.sales_checkpoint(src text,file_id text,version timestamptz,primary key(src,file_id));
    create table waterbe_ops.runs(state text,finished_at timestamptz);
    create table waterbe_ops.outbox(id int,event jsonb,fault boolean,published_at timestamptz,created_at timestamptz);
    create table waterbe_ops.coverage(name text,kind text,checked_at timestamptz,success_at timestamptz,status text,issues int);
    create table net._http_response(id bigint,status_code int);
    create function net.http_post(url text,headers jsonb,body jsonb,timeout_milliseconds integer) returns bigint language sql as 'select 42::bigint';
    create table public.test_status(report jsonb);
    create function waterbe_ops.capture() returns trigger language plpgsql as 'begin return null; end';
    create function public.set_waterbe_history_status(jsonb) returns void language sql as 'insert into public.test_status values($1)';
    create table public.namseon_sales_sources(file_id text,imported_at timestamptz);
    create table public.daeyoung_sales_sources(file_id text,imported_at timestamptz);
    create table public.waterbe_operation_history(sequence bigint primary key,received_at timestamptz,body text);
    insert into public.waterbe_operation_history select x,now()-interval '2 days',repeat('x',460) from generate_series(1,60000) x;
    insert into public.waterbe_operation_history select x,now(),repeat('y',460) from generate_series(60001,60008) x;
    analyze public.waterbe_operation_history;
    insert into waterbe_ops.control values(true,true,true,now(),30000,now(),'ok',now());
    insert into waterbe_ops.packs(stream,last_seq,state,done_at) values ('baseline',30000,'done',now()),('history',60000,'done',now()-interval '2 hours');
    update waterbe_ops.packs set queued_at=done_at-interval '1 minute';
  `);
  await db.exec(baseline);
  const before = await definitions();
  assert.equal(await status(),'verified');
  const initial = await cost();
  await db.exec('begin;'+patch+'rollback;');
  assert.deepEqual(await definitions(), before);
  await db.exec(patch);
  const after = await definitions();
  assert.deepEqual(after.map(f=>f.proacl),before.map(f=>f.proacl));
  assert.equal(await status(),'verified');
  const final = await cost();
  console.log({initial,final});
  assert.equal(final.rows,8);
  assert.ok(final.pages<25);
  for(const name of ['health','history_tick']){
    const fn=after.find(f=>f.proname===name).prosrc;
    assert.ok(fn.indexOf('waterbe_ops.copy_status()')<fn.indexOf('for update'));
  }
  await db.exec('select waterbe_ops.history_tick(); select waterbe_ops.health(); select waterbe_ops.pack_start()');
  assert.equal((await db.query("select report->>'backup' as marker from public.test_status")).rows[0].marker,'verified');
  assert.equal((await db.query("select count(*)::int n from waterbe_ops.packs")).rows[0].n,2);
  for (const [sql,expected] of [
    ["update waterbe_ops.control set backup_enabled=false",'unavailable'],
    ["update waterbe_ops.control set backup_checked=now()-interval '6 minutes'",'unavailable'],
    ["update waterbe_ops.packs set last_seq=29999 where stream='baseline'",'copying'],
    ["insert into public.daeyoung_sales_sources values('missing',now())",'copying'],
    ["insert into public.namseon_sales_sources values('missing',now())",'copying'],
    ["insert into waterbe_ops.packs(stream,state,queued_at) values('history','failed',now()-interval '90 minutes')",'unavailable'],
    ["insert into public.waterbe_operation_history values(60010,now()-interval '69 minutes','')",'verified'],
    ["insert into public.waterbe_operation_history values(60010,now()-interval '71 minutes','')",'copying'],
  ]) {
    await db.exec('begin;'+sql);
    assert.equal(await status(),expected,sql);
    await db.exec('rollback');
  }
  await db.exec("insert into public.waterbe_operation_history values(60010,now()-interval '5 minutes',''); select waterbe_ops.pack_start(); select waterbe_ops.pack_start()");
  assert.deepEqual((await db.query("select stream,start_seq::int,request_id::int from waterbe_ops.packs where state='queued'")).rows,[{stream:'history',start_seq:60000,request_id:42}]);
  await assert.rejects(db.exec(patch),/unexpected history predicate/);
  assert.deepEqual(await definitions(),after);
  const shortLock=migration('20261216082500_waterbe_history_short_lock');
  await db.exec(shortLock);
  await db.exec(`
    create table public.test_delivered(id text);
    create function public.append_waterbe_history(e jsonb) returns void language plpgsql as $$
    begin
      if e->>'id'='fail' then raise exception 'bad fixture'; end if;
      if e->>'id'='mode' then update waterbe_ops.control set live=false; end if;
      insert into public.test_delivered values(e->>'id');
    end $$;
    insert into waterbe_ops.outbox values (1,'{"id":"ok"}',false,null,now()),(2,'{"id":"fail"}',false,null,now());
    select waterbe_ops.history_tick();
    select waterbe_ops.history_tick();
  `);
  assert.deepEqual((await db.query('select * from public.test_delivered')).rows,[{id:'ok'}]);
  assert.deepEqual((await db.query('select fault,published_at is not null as ack from waterbe_ops.outbox order by id')).rows,[{fault:false,ack:true},{fault:true,ack:false}]);
  await db.exec(`update waterbe_ops.control set live=false;
    insert into waterbe_ops.outbox values (3,'{"id":"mode"}',false,null,now());
    select waterbe_ops.history_tick(); update waterbe_ops.control set live=true`);
  await assert.rejects(db.exec('select waterbe_ops.history_tick()'),/history mode changed/);
  assert.deepEqual((await db.query('select * from public.test_delivered')).rows,[{id:'ok'}]);
  assert.equal((await db.query('select published_at from waterbe_ops.outbox where id=3')).rows[0].published_at,null);
  await assert.rejects(db.exec(shortLock),/unexpected history worker revision/);
  const revertWorker=readFileSync(new URL('../rollback/waterbe_history_short_lock.sql',import.meta.url),'utf8');
  await db.exec(revertWorker);
  assert.deepEqual(await definitions(),after);
  const rollback = readFileSync(new URL('../rollback/waterbe_history_tail_probe.sql', import.meta.url),'utf8');
  await db.exec(rollback);
  assert.deepEqual(await definitions(),before);
  await assert.rejects(db.exec(rollback),/unexpected history predicate/);
  console.log('OK: tail plan, status, locks, age, cursor, duplicate dispatch, ACLs, rollback, revision guard');
} catch(e) {
  console.error(e.message,e.where??'',e.internalQuery?.slice(0,250)??'');process.exitCode=1;
} finally { await db.close(); }
