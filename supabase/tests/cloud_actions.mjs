// In-memory Postgres. Stubs record calls and never connect to a store.
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {pathToFileURL} from 'node:url';
const {PGlite} = await import(process.argv[2] ? pathToFileURL(process.argv[2]).href : '@electric-sql/pglite');
const db = new PGlite();
const migration = readFileSync(new URL('../migrations/20261217152316_waterbe_mcp_approved_actions.sql',import.meta.url),'utf8');
try {
  await db.exec(`
    create role anon; create role authenticated; create role service_role;
    create schema waterbe_mcp; create schema caspi_link;
    create table waterbe_mcp.clients(token_hash text primary key,revoked_at timestamptz,expires_at timestamptz);
    insert into waterbe_mcp.clients values('operator',null,now()+interval '1 hour');
    create table caspi_link.devices(store_id text,pi text,mode text,last_seen timestamptz);
    create table caspi_link.service_state(store_id text,mode text,seen_at timestamptz);
    insert into caspi_link.devices values('mapo','mapo2','live',now());
    insert into caspi_link.service_state values('mapo','live',now());
    create table scale_product_change_requests(id uuid,requested_at timestamptz,expected jsonb,requested jsonb);
    create table scale_text_change_requests(id uuid,requested_at timestamptz,expected text,requested text);
    create table scale_sync_store_status(app_store_id text,content_sha256 text,last_full_verified_at timestamptz,last_error_code text);
    insert into scale_sync_store_status values('mapo',repeat('b',64),now(),null);
    create table scale_product_snapshots_mapo(department_number int,plu_number int,fields jsonb);
    insert into scale_product_snapshots_mapo values(1,7,'[{"semantic_key":"normal_price","presence":"value","value":2000}]');
    create table scale_text_snapshots(store_id text,text_type text,text_number int,presence text,content text);
    insert into scale_text_snapshots values('mapo','advertising',1,'value','old');
    create table scale_refresh_requests(requested_at timestamptz);
    create table scale_text_refresh_requests(id uuid,requested_at timestamptz);
    create table evidence(body jsonb);
    create function append_waterbe_history(jsonb) returns void language sql as 'insert into public.evidence values ($1)';
    create function request_scale_product_change(text,integer,integer,jsonb,jsonb,uuid,text) returns scale_product_change_requests language sql
      as 'insert into public.scale_product_change_requests values ($6,now(),$4,$5) returning *';
    create function request_scale_text_change_idempotent(uuid,text,text,integer,text,text,text,text) returns scale_text_change_requests language sql
      as 'insert into public.scale_text_change_requests values ($1,now(),$7,$8) returning *';
    create function request_scale_refresh(text) returns scale_refresh_requests language sql
      as 'insert into public.scale_refresh_requests values (now()) returning *';
    create function request_scale_text_refresh(text,text) returns scale_text_refresh_requests language sql
      as 'insert into public.scale_text_refresh_requests values (gen_random_uuid(),now()) returning *';
  `);
  await db.exec(migration);
  const one=async(q,p=[])=>(await db.query(q,p)).rows[0];
  const fp='1'.repeat(64);
  for(const [op,args] of [
    ['scale.product.change',{department:1,plu:7,expected_price:2000,price:2500,base_content_sha256:'b'.repeat(64)}],
    ['scale.text.change',{text_type:'advertising',text_number:1,expected_presence:'value',expected_content:'old',content:'new'}],
    ['scale.products.refresh',{}],['scale.texts.refresh',{text_type:'advertising'}],
  ]){
    const id=crypto.randomUUID();
    const call=async(hash=fp,client='operator',params=args)=>(await one('select waterbe_mcp.dispatch($1,$2,$3,$4,$5) as state',[id,client,hash,op,JSON.stringify({store:'mapo',...params})])).state;
    assert.equal(await call(),'approval_required');
    await db.query("insert into waterbe_mcp.permits(operation_id,client_hash,action,store_id,fingerprint) values ($1,'operator',$2,'mapo',$3)",[id,op,fp]);
    assert.equal(await call('0'.repeat(64)),'approval_required');
    assert.equal(await call(fp,'other'),'approval_required');
    if(op.endsWith('.change'))assert.equal(await call(fp,'operator',{...args,expected_price:999,expected_content:'stale'}),'baseline_mismatch');
    assert.equal(await call(),'submitted');
    assert.equal(await call(),'already_submitted');
  }
  assert.equal((await one('select count(*)::int n from evidence')).n,4);
  assert.deepEqual(await one('select expected,requested from scale_product_change_requests'),{expected:{normal_price:2000},requested:{normal_price:2500}});
  assert.deepEqual(await one('select expected,requested from scale_text_change_requests'),{expected:'old',requested:'new'});
  console.log('price, text, both refreshes, approval, stale data, idempotency passed');
} finally {await db.close()}
