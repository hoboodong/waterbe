// Run with a definitions-only private SQL fixture as documented in SEACODE_SCALE_GUIDE.
// This process has no production database connection. All data are synthetic.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';
import { randomUUID } from 'node:crypto';
const { PGlite } = await import(process.argv[3] ? pathToFileURL(process.argv[3]).href : '@electric-sql/pglite');
const runtime = readFileSync(process.argv[2], 'utf8');
const change = readFileSync(new URL('../migrations/20261218032946_waterbe_caspi_worker_parity.sql', import.meta.url), 'utf8');
const db = new PGlite();
try {

  await db.exec(readFileSync(new URL('./fixtures/caspi_parity.sql.txt',import.meta.url),'utf8'));
  await db.exec(runtime);
  await db.exec(`
    create trigger request_lifecycle after insert or update on scale_product_change_requests
      for each row execute function record_scale_product_change_lifecycle_progress();
    create trigger text_lifecycle after insert or update on scale_text_change_requests
      for each row execute function record_scale_text_change_lifecycle_progress();
    grant usage on schema caspi_link to service_role;
    grant execute on function caspi_link.service_rpc(text,text,text,jsonb) to service_role;
  `);
  const sites = (await db.query('select store_id,pi,key_hash from caspi_link.devices order by store_id')).rows;
  let site = sites.find(x => x.store_id==='mia');
  const run = (sql, ...args) => db.query(sql,args);
  const single = async (sql,args) => (await db.query(sql,args)).rows[0];
  const fields = [
    ['03','classification','07'],['0B','product_code','0123'],['06','normal_price',1200],
    ['0A','product_name_1','가'],['1E','product_name_2','나'],['1F','product_name_3','다'],
    ['04','plu_type',2],['0D','tare',1],['0F','quantity_unit_number',2],
    ['10','valid_days',4],['19','ingredients_number',5],['4F','processing_time_display',1],
    ['5A','advertising_number',3],['5C','product_name_4','라'],['5D','product_name_5','마']
  ];
  const observed = (key,value) => key.startsWith('product_name_') ? value : Number(value);
  async function prepare(mode, subset = fields.slice(0,6)) {
    const op = randomUUID();
    const requested = Object.fromEntries(subset.map(([,k,v]) => [k,v]));
    const expected = Object.fromEntries(subset.map(([,k]) => [k,k.startsWith('product_name_')?'전':1]));
    const changes = subset.map(([,field,v]) => ({field,expected:expected[field],value:observed(field,v)}));

    await run("insert into scale_product_change_requests(id,client_request_id,store_id,status,department_number,plu_number,requested_fields,expected_fields) values ($1,$1,$2,'pending',1,9,$3,$4)",op,site.store_id,requested,expected);
    const task=await exchange('claim',{});
    assert.equal(task.op,op);
    assert.equal((await exchange('start',{op})).execute,true);
    assert.equal((await exchange('start',{op})).execute,false);
    const ids = {operation_id:op, store_id:site.pi,origin:'central_remote',command:'write_plu'};
    const target = {department:1,plu:9,record_sequence:1};
    const read = [{field:'02',little_endian:9},...fields.map(([field,k,v]) =>
      ({field,[k.startsWith('product_name_')?'text':'little_endian']:observed(k,v)}))];
    return {op, wire:{...ids,...target,changes},receipt:{...ids,type:'response',protocol_version:1,
      status:'succeeded',device_id:'fixture',completed_at:new Date().toISOString(),receipt_hash:'a'.repeat(64),
      read_back_verified:true,untouched_fields_unchanged:true,result:{...target,mode,
        ...(mode==='applied'?{ack:'W02:O01'}:{}),verified_readback:{bcc_valid:true,fields:read}}}};
  }

  const exchange = async (action,body) => (await single(
    "select caspi_link.exchange($1,$2,$3,$4) as response",[site.key_hash,site.pi,action,body])).response;
  const finish = async body => ({response:await exchange('finish',body)});
  const service = async (action,body) => (await single(
    "select caspi_link.service_rpc($1,$2,$3,$4) as response",[site.key_hash,site.pi,action,body])).response;
  const polling = async () => (await single("select caspi_link.service_poll(repeat('a',64),$1,repeat('a',16)) as response",[site.pi])).response;
  const request = body => single('select * from scale_product_change_requests where id=$1',[body.op]);
  const before = await prepare('applied');
  await finish(before);
  assert.equal((await request(before)).readback_matched,null);
  await db.exec('begin;'+change+'commit;');
  await assert.rejects(db.exec(change), /already exists/);
  await db.exec(readFileSync(new URL('../migrations/20261218033513_waterbe_caspi_text_lane_status.sql', import.meta.url), 'utf8'));
  const partial = readFileSync(new URL('../migrations/20261218082000_waterbe_ingredient_partial_read.sql', import.meta.url), 'utf8');
  await db.exec(partial);
  await assert.rejects(db.exec(partial), /unexpected_caspi_finish_read_definition/);
  for (const subset of [fields.slice(0,6),fields,fields.slice(2,3)]) {
    for (const mode of ['applied','unchanged']) {
      const b = await prepare(mode,subset);
      assert.equal((await finish(b)).response.result,'succeeded');
      const r = await request(b);
      assert.equal(r.readback_matched,true);
      assert.deepEqual(r.result_fields,Object.fromEntries(b.wire.changes.map(c=>[c.field,c.value])));
      await finish(b);
      assert.deepEqual(await request(b),r);
    }
  }
  for (const corrupt of [
    r=>r.result.verified_readback.bcc_valid=false, r=>r.result.ack=null,
    r=>r.untouched_fields_unchanged=false, r=>r.read_back_verified=false,
    r=>r.result.verified_readback.fields[0].little_endian=10,
    r=>r.result.verified_readback.fields[3].little_endian=99,
    r=>r.result.verified_readback.fields.splice(2,1),
    r=>r.result.verified_readback.fields.push({field:'06',little_endian:1200})
  ]) {
    await db.exec("begin");
    const b = await prepare('applied');
    await db.exec("savepoint corrupt");
    corrupt(b.receipt);
    await assert.rejects(finish(b), /unverified_caspi_write|invalid_caspi_readback_fields|caspi_readback_mismatch/);
    await db.exec('rollback to savepoint corrupt');
    assert.equal((await request(b)).status,'processing');
    await db.exec('rollback');
  }
  const failed = await prepare('applied');
  await finish({op:failed.op,failure:'target_unavailable'});
  assert.equal((await request(failed)).status,'failed');
  assert.equal((await request(failed)).readback_matched,null);
  // A lost acknowledgement can never authorize a second write.
  const uncertain = await prepare('applied');
  await finish({op:uncertain.op,failure:'evidence_invalid'});
  assert.equal((await request(uncertain)).failure_code,'outcome_unknown');
  assert.equal((await exchange('start',{op:uncertain.op})).closed,true);
  assert.equal((await single("select count(*) n from scale_product_change_progress where request_id=$1 and stage='verification_needed'",[uncertain.op])).n,1);
  await db.exec("set fixture.role='authenticated'");
  assert.equal((await exchange('claim',{})).error,'denied');
  await db.exec("set fixture.role='service_role'");
  assert.equal((await single("select has_function_privilege('authenticated','caspi_link.publish_health()','EXECUTE') ok")).ok,false);
  const ctrl=()=>single('select * from scale_controller_status');
  assert.equal((await ctrl()).state,'online');
  const initial=(await ctrl()).instance_id;
  await db.exec("update caspi_link.devices set last_seen=now()-interval '2 minutes' where store_id='mapo'; select caspi_link.publish_health()");
  assert.equal((await ctrl()).state,'degraded');
  assert.equal((await ctrl()).store_ids.includes('mapo'),false);
  await db.exec("update caspi_link.devices set last_seen=now(); select caspi_link.publish_health()");
  assert.equal((await ctrl()).instance_id,initial);
  assert.equal((await ctrl()).store_ids.length,5);
  assert.equal((await single("select caspi_link.full_due('none',now()-interval '28 min',now()-interval '28 min') due")).due,true);
  assert.equal((await single("select caspi_link.full_due('none',now()-interval '26 min',now()-interval '26 min') due")).due,false);

  async function runText(text_type,mode,wrongNumber=false) {
    const op=randomUUID(), text_number=1, requested_content='시험';
    const args={text_type,text_number,operation:'upsert',expected_presence:'value',expected_content:mode==='unchanged'?requested_content:'이전',requested_content};
    await run("insert into scale_text_change_requests(id,store_id,status,text_type,text_number,operation,expected_presence,expected_content,requested_content) values($1,$2,'pending',$3,1,'upsert','value',$4,$5)",op,site.store_id,text_type,args.expected_content,requested_content);
    const task=await exchange('claim',{});
    assert.equal(task.op,op);
    assert.equal((await exchange('start',{op})).execute,true);
    const ids={operation_id:op,store_id:site.pi,origin:'central_remote',command:'write_text'};
    const after={text_type,text_number,response_number:wrongNumber?59:text_number,text:requested_content,presence:'value',bcc_valid:true,bcc:42,payload_sha256:'c'.repeat(64)};
    const receipt={...ids,type:'response',protocol_version:1,status:'succeeded',device_id:'fixture',
      completed_at:new Date().toISOString(),receipt_hash:'b'.repeat(64),read_back_verified:true,
      result:{mode,text_type,text_number,read_back_verified:true,after,before:mode==='unchanged'?after:{...after,text:'이전'},
        acknowledgements:mode==='unchanged'?[]:['OK']}};
    const outcome=await exchange('finish',{op,wire:{...ids,...args},receipt});
    if(wrongNumber) {
      assert.equal(outcome.result,'failed');
      assert.equal((await single('select reason from caspi_link.jobs where op=$1',[op])).reason,'outcome_unknown');
      return;
    }
    assert.equal(outcome.result,'succeeded');
    const r=await single('select * from scale_text_change_requests where id=$1',[op]);
    assert.equal(r.actual_content,requested_content);
    assert.equal(r.verification_evidence.ack_verified,mode==='applied');
    assert.equal(r.verification_evidence.no_write_needed,mode==='unchanged');
    const progress=await single("select array_agg(stage) stages from scale_text_change_progress where request_id=$1",[op]);
    assert.equal(progress.stages.includes('ack_received'),mode==='applied');
    assert(progress.stages.includes('readback_verified'));
  }
  async function readRetry(command) {
    const op=randomUUID();
    const data={operation_id:op,store_id:site.pi,origin:'central_remote',command};
    await run("insert into caspi_remote_read_requests(operation_id,store_id,caspi_store_id,command,request,status,attempt_count,next_attempt_at) values($1,$2,$3,$4,$5,'pending',0,now())",op,site.store_id,site.pi,command,data);
    const rr=()=>single('select * from caspi_remote_read_requests where operation_id=$1',[op]);
    for(let attempt=1;attempt<=3;attempt++) {
      const task=await service('claim',{lane:'read'});
      assert.equal(task.op,op);
      assert.deepEqual(task.data,data);
      if(attempt===3 && command!=='collect_aggregate'){
        const result=command==='reconcile_text'?{target_operation_id:op,outcome:'applied',quarantine_released:true,write_executed:false,read_back_verified:true}:{};
        const value={...data,result,status:'succeeded',protocol_version:1,type:'response',device_id:'fixture',completed_at:new Date().toISOString(),receipt_hash:'e'.repeat(64)};
        assert.equal((await service('finish',{op,value})).result,'succeeded');
        assert.equal((await rr()).status,'succeeded');
        break;
      }
      await service('finish',{op,failure:'transport'});
      assert.equal((await rr()).status,attempt<3?'pending':'failed');
      assert.equal((await rr()).attempt_count,attempt);
      assert.deepEqual(await service('claim',{lane:'read'}),{});
      await run("update caspi_remote_read_requests set next_attempt_at=now() where operation_id=$1",op);
    }
  }
  for(site of sites) {
    const s=site.store_id;
    const table='scale_product_snapshots_'+s;
    await db.exec("insert into "+table+"(plu_number,department_number,captured_at,snapshot_sha256) values(9,1,now()-interval '1 min',repeat('d',64))");
    for(const mode of ['applied','unchanged']) {
      const b=await prepare(mode);
      assert.equal((await finish(b)).response.result,'succeeded');
      assert.equal((await request(b)).readback_matched,true);
      const stages=(await single("select array_agg(stage) stages from scale_product_change_progress where request_id=$1",[b.op])).stages;
      for(const key of ['connecting','readback_verified','completed',mode==='applied'?'write_acknowledged':'no_write_needed'])assert(stages.includes(key));
      assert.equal(stages.includes('write_started'),mode==='applied');
    }
    assert.equal((await polling()).full,true);
    const job=await service('claim',{lane:'full'});
    assert.equal(job.kind,'scheduled');
    assert.deepEqual(await service('claim',{lane:'full'}),job);
    const captured_at=(await single('select clock_timestamp() stamp')).stamp.toISOString();
    const snapshotFields=fieldsForSnapshot();
    function fieldsForSnapshot() {
      return [['02','plu_number',9],...fields].slice(0,14).map(([field_id,semantic_key,value])=>({field_id,semantic_key,presence:'value',value}));
    }
    const row={plu_number:9,department_number:1,captured_at,fields:snapshotFields,additional_fields:[],
      snapshot_schema_version:1,snapshot_hash_algorithm:'sha256-canonical-json-v1',field_profile_id:'cl5200-observed-20260721',
      snapshot_sha256:'a'.repeat(64),source_backup_sha256:'b'.repeat(64),source_payload_sha256:'c'.repeat(64)};
    const value={pi:site.pi,rows:[row],sentinel:2,captured_at,content_hash:'f'.repeat(64),
      snapshot_hash:row.snapshot_sha256,backup_hash:row.source_backup_sha256};
    await db.exec('set role service_role');
    const result=await service('finish',{op:job.op,value});
    await db.exec('reset role');
    assert.equal(result.result,'succeeded',JSON.stringify(await single('select reason from caspi_link.read_tasks where op=$1',[job.op])));
    assert.equal((await single('select snapshot_sha256 from '+table)).snapshot_sha256,row.snapshot_sha256);
    assert.equal((await polling()).full,false);
    await run("insert into scale_refresh_requests(store_id,status) values($1,'pending')",s);
    const refresh=await service('claim',{lane:'full'});
    assert.equal(refresh.kind,'refresh');
    assert.equal((await service('finish',{op:refresh.op,failure:'transport'})).result,'failed');
    const sync=()=>single("select * from scale_sync_store_status where app_store_id=$1",[s]);
    assert.equal((await sync()).last_error_code,'scale_refresh_connection_failed');
    assert.equal((await sync()).published_snapshot_sha256,row.snapshot_sha256);
    await run("update scale_refresh_requests set status='pending' where store_id=$1",s);
    const retry=await service('claim',{lane:'full'});
    value.captured_at=(await single('select clock_timestamp() stamp')).stamp.toISOString();
    assert.equal((await service('finish',{op:retry.op,value})).result,'succeeded');
    assert.equal((await sync()).last_error_code,null);
    await runText('ingredient','applied',true);
    await runText('ingredient','applied');
    await runText('advertising','unchanged');
    for(const command of ['collect_aggregate','aggregate_day','reconcile_write'])await readRetry(command);
    // Safe deferral: only before a start. Second offline result is terminal.
    const writePoll=async()=> (await single("select caspi_link.poll(repeat('a',64),$1,repeat('a',16)) as state",[site.pi])).state;
    const recovery=randomUUID();
    await run("insert into scale_product_change_requests(id,store_id,status,department_number,plu_number,requested_fields,expected_fields) values ($1,$2,'pending',1,9,'{}','{}')",recovery,s);
    assert.equal(await writePoll(),'ready');
    assert.equal((await exchange('claim',{})).op,recovery);
    assert.equal((await exchange('finish',{op:recovery,failure:'device_offline'})).result,'deferred');
    assert.equal(await writePoll(),'idle');
    await run("update scale_product_change_requests set recovery_available_at=now()-interval '1 second' where id=$1",recovery);
    assert.equal(await writePoll(),'ready');
    assert.equal((await exchange('claim',{})).op,recovery);
    assert.equal((await exchange('finish',{op:recovery,failure:'device_offline'})).result,'failed');
    assert.equal(await writePoll(),'idle');
    assert.equal((await single("select state from caspi_link.lane_status where store_id=$1 and lane='product'",[s])).state,'warning');
    assert.equal((await single("select state from caspi_link.lane_status where store_id=$1 and lane='text'",[s])).state,'normal');
    const scan = async (edit, type='ingredient', version=2) => {
      const op=randomUUID();
      await run("insert into scale_text_refresh_requests(id,store_id,text_type,status,requested_at) values($1,$2,$3,'pending',now()-interval '1 second')",op,s,type);
      const task=await service('claim',{lane:'full'});
      assert.equal(task.kind,'text');
      const entries=Array.from({length:10},(_,i)=>({number:i+1,response_number:i+1,presence:'value',content:'확인',payload_sha256:'8'.repeat(64),bcc:23}));
      edit(entries);
      await db.exec("select pg_sleep(0.005)");
      const value={pi:site.pi,text_identity_version:version,text_type:type,captured_at:(await single('select clock_timestamp() t')).t.toISOString(),snapshot_hash:'7'.repeat(64),entries};
      const result=await service('finish',{op,value});
      assert.equal(result.result,'failed');
      assert.equal((await service('finish',{op,value})).result,'failed');
      return single("select failure_code,retryable from scale_text_refresh_requests where id=$1",[op]);
    };
    const mark=number=>({number,presence:'unverified',error_code:'text_unknown_data_e95',receipt_hash:'6'.repeat(64)});
    const gap=(n,next,digest='b')=>({...mark(n),error_code:'text_next_number',response_number:next,observed_sha256:digest.repeat(64)});
    const fourth=entries=>{entries[3]=mark(4)};
    const sparse=entries=>{fourth(entries);for(let i=4;i<10;i++)entries[i]=gap(i+1,11)};
    const ads=entries=>entries.forEach((_,i)=>entries[i]=gap(i+1,59));
    assert.equal((await scan(()=>{},'ingredient',1)).failure_code,'snapshot_conflict');
    const slots=()=>run("select text_number,presence,content from scale_text_snapshots where store_id=$1 and text_type='ingredient' order by text_number",s);
    const beforeErrors=(await slots()).rows;
    for(const edit of [
      a=>{a[4].response_number=11},
      a=>{delete a[3].response_number},
      a=>{a[3]=gap(4,4)},
      a=>{a[3]=gap(4,1001)},
      a=>a.fill(null).forEach((_,i)=>a[i]=mark(i+1)),
      a=>{a[3]={...mark(4),content:'오류'}},
      a=>{a[3]=mark(5)},
      a=>{a[3]={...mark(4),receipt_hash:null}},
      a=>{a[3]={...mark(4),error_code:'timeout'}}
    ]) assert.equal((await scan(edit)).failure_code,'snapshot_conflict');
    assert.equal((await scan(a=>{a[3]=gap(4,100)},'advertising')).failure_code,'snapshot_conflict');
    assert.deepEqual((await slots()).rows,beforeErrors);
    assert.deepEqual(await scan(sparse),{failure_code:'text_slot_unverified',retryable:false});
    const observedSlots=(await slots()).rows;
    assert.equal(observedSlots.filter(x=>x.content==='확인').length,3);
    assert.deepEqual(observedSlots[3],{text_number:4,presence:'decode_error',content:null});
    assert.ok(observedSlots.slice(3).every(x=>x.content===null && x.presence==='decode_error'));
    assert.equal((await single("select state from caspi_link.lane_status where store_id=$1 and lane='text_refresh' and text_type='ingredient'",[s])).state,'warning');
    for(const text_type of ['ingredient','advertising']) {
      const id=randomUUID();
      await run("insert into scale_text_refresh_requests(id,store_id,text_type,status,requested_at) values($1,$2,$3,'pending',now()-interval '1 second')",id,s,text_type);
      const task=await service('claim',{lane:'full'});
      assert.equal(task.kind,'text');
      const entries=Array.from({length:10},(_,i)=>({number:i+1,response_number:i+1,presence:'value',content:'시험',payload_sha256:'b'.repeat(64),bcc:23}));
      await db.exec("select pg_sleep(0.005)");
      const v={pi:site.pi,text_identity_version:2,text_type,captured_at:(await single('select clock_timestamp() t')).t.toISOString(),snapshot_hash:'9'.repeat(64),entries};
      assert.equal((await service('finish',{op:id,value:v})).result,'succeeded');
      assert.equal((await single("select count(*) n from scale_text_snapshots where store_id=$1 and text_type=$2",[s,text_type])).n,10);
    }
    assert.equal((await slots()).rows[3].content,'시험');
    assert.equal((await single("select state from caspi_link.lane_status where store_id=$1 and lane='text_refresh' and text_type='ingredient'",[s])).state,'normal');
    assert.equal((await scan(fourth)).failure_code,'snapshot_conflict');
    assert.ok((await slots()).rows.every(x=>x.content==='시험'));

    const states=await single("select jsonb_object_agg(text_type,state) summary from caspi_link.lane_status where store_id=$1 and lane='text_refresh'",[s]);
    assert.deepEqual(states.summary,{ingredient:'warning',advertising:'normal'});
    assert.equal((await scan(a=>a.forEach((_,i)=>a[i]=gap(i+1,59,'c')),'advertising')).failure_code,'snapshot_conflict');
    assert.deepEqual(await scan(ads,'advertising'),{failure_code:'text_slot_unverified',retryable:false});
    assert.equal((await single("select count(*) n from scale_text_snapshots where store_id=$1 and text_type='advertising' and presence='decode_error' and content is null",[s])).n,10);
    const action=await prepare('applied');
    await finish(action);
    assert.equal((await single("select state from caspi_link.lane_status where store_id=$1 and lane='product'",[s])).state,'normal');
    const racing=await service('claim',{lane:'full'});
    const during=await prepare('applied');
    await finish(during);
    value.captured_at=(await single('select clock_timestamp() stamp')).stamp.toISOString();
    assert.equal((await service('finish',{op:racing.op,value})).result,'failed');
    assert.equal((await sync()).last_error_code,'scale_refresh_snapshot_failed');
    assert.equal((await polling()).full,true);
    console.log('PASS',s);
  }
  for(const evidence of ['central','unchanged']) {
    const clocks=await single("select count(distinct store_id) n from caspi_link.product_observations where evidence=$1 and plu='9' and product_code='123' and normal_price='1200'",[evidence]);
    assert.equal(clocks.n,5);
  }

  console.log('PASS: five stores, verified product and text completion, snapshots, health, retry, isolation and replay');
} finally { await db.close(); }
