import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {pathToFileURL} from 'node:url';
const {PGlite} = await import(process.argv[2] ? pathToFileURL(process.argv[2]).href : '@electric-sql/pglite');
const db=new PGlite();
try{
await db.exec(`
create role anon; create role authenticated; create role service_role;create role supabase_read_only_user;
create schema caspi_link; create schema waterbe_ops;create schema waterbe_mcp;
create table caspi_link.devices(store_id text,mode text,last_seen timestamptz);
create table caspi_link.service_state(store_id text,mode text,seen_at timestamptz,last_sync timestamptz,last_collection timestamptz,last_full timestamptz);
create table caspi_link.watch(store_id text,alarm text);
create table caspi_link.archives(digest text,recorded_at timestamptz);
create table caspi_link.mirror(digest text,file_id text,bundle_hash text);
create table waterbe_ops.control(live boolean,last_check timestamptz,monitored_at timestamptz,alarm text,backup_enabled boolean,backup_checked timestamptz);
create table waterbe_ops.outbox(published_at timestamptz,created_at timestamptz,fault boolean);
create table waterbe_ops.runs(state text,finished_at timestamptz);
insert into waterbe_ops.control values(true,now(),now(),'ok',true,now());
insert into waterbe_ops.runs values('complete',now());
insert into caspi_link.devices select s,'live',now() from unnest(array['mapo','mia','wangsimni','mooner','wolgye']) s;
insert into caspi_link.service_state select store_id,'live',now(),now(),now(),now() from caspi_link.devices;
insert into caspi_link.watch select store_id,'ok' from caspi_link.devices;
create function waterbe_mcp.backup_status() returns jsonb language sql as $$
 select jsonb_build_object('streams',(select jsonb_agg(jsonb_build_object('gaps',0)) from generate_series(1,4)),
 'archives',(select jsonb_agg(jsonb_build_object('gaps',0)) from generate_series(1,5)),'unmirrored_sales_sources',0) $$;
`);
await db.exec(readFileSync(new URL('../migrations/20261217235415_waterbe_guard.sql', import.meta.url),'utf8'));
const scalar=async sql=>Object.values((await db.query(sql)).rows[0])[0];
const attest=(project,num,fp='a')=>scalar(`select waterbe_guard.report('${project}',repeat('a',40),repeat('${fp}',64),${num},1,true)`);
assert.equal(await attest('waterbe',1),false);
assert.equal(await attest('cascl5200',1),false);
assert.equal(await attest('seacode_new',1),true);
await db.exec("insert into waterbe_guard.drills(passed,finished) values(true,now());select waterbe_guard.tick()");
const events=()=>scalar('select count(*) from waterbe_guard.dot_feed');
assert.equal(await events(),0);
await db.exec("update caspi_link.devices set last_seen=null where store_id='mapo';select waterbe_guard.tick();select waterbe_guard.tick()");
assert.equal(await events(),1);
await db.exec("update caspi_link.devices set last_seen=now();select waterbe_guard.tick()");
assert.equal(await events(),2);
assert.equal(await attest('waterbe',2,'b'),false);
assert.equal(await attest('waterbe',1),false);
assert.equal(await attest('waterbe',3),true);
assert.equal(await events(),4);
await db.exec('set role supabase_read_only_user;select * from waterbe_guard.dot_status;select * from waterbe_guard.dot_feed');
await assert.rejects(db.query('select waterbe_guard.tick()'));
await db.exec('reset role;set role anon');
await assert.rejects(db.query('select * from waterbe_guard.dot_feed'));
console.log('guard transitions, stale replay and permissions passed');
}finally{await db.close()}
