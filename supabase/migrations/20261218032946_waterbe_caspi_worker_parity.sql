-- Waterbe store service compatibility. Run as one migration. No equipment
-- commands, binding updates, historical rewrites, extra cron or public RPC.
set local lock_timeout='3s';

-- Only one outstanding invalidation per store. Never splice a new PLU into a
-- signed full snapshot or advance last_full on the strength of a single PLU.
create table caspi_link.product_refresh_signal (
  store_id text primary key references caspi_link.devices(store_id),
  changed_at timestamptz not null
);
alter table caspi_link.product_refresh_signal enable row level security;
revoke all on caspi_link.product_refresh_signal from public,anon,authenticated;

create function caspi_link.observe_product() returns trigger
language plpgsql security definer set search_path='' as $fn$
begin
  -- Receipts are inserted once by the validated publisher, including delayed
  -- Bluetooth deliveries. Only ask for a fresh read, never copy receipt fields.
  insert into caspi_link.product_refresh_signal as signal(store_id,changed_at)
    select store_id,clock_timestamp() from caspi_link.devices
    where store_id=new.store_id and mode='live'
    on conflict(store_id) do update set changed_at=greatest(signal.changed_at,excluded.changed_at);
  return new;
end $fn$;
revoke all on function caspi_link.observe_product() from public,anon,authenticated;
create trigger waterbe_observe_product after insert on public.caspi_operation_receipts
for each row when (
  new.operation#>>'{receipt,status}'='succeeded' and
  ((new.operation->>'command'='write_plu' and new.operation#>'{receipt,read_back_verified}'='true'::jsonb
    and new.operation#>'{receipt,result,verified_readback,bcc_valid}'='true'::jsonb)
   or (new.operation->>'command'='read_plu' and new.operation#>'{receipt,bcc_valid}'='true'::jsonb)))
execute function caspi_link.observe_product();

-- Fast lane for a new observation. Coalesce bursts, back off on failure and
-- fall back to the regular schedule. Leave room for capture before app expiry.
create function caspi_link.full_due(s text, verified timestamptz, attempted timestamptz)
returns boolean language sql stable set search_path='' as $fn$
  select (coalesce(verified,'epoch') < now()-interval '27 minutes'
      and coalesce(attempted,'epoch') < now()-interval '10 minutes')
    or exists (select from caspi_link.product_refresh_signal
      where store_id=s and changed_at>coalesce(verified,'epoch')
        and changed_at>now()-interval '5 minutes'
        and (coalesce(attempted,'epoch')<changed_at
             or coalesce(attempted,'epoch')<now()-interval '1 minute'))
$fn$;
revoke all on function caspi_link.full_due(text,timestamptz,timestamptz) from public,anon,authenticated;

-- The installed app looks up this legacy controller_id. Report only sites
-- with BOTH channels alive. Never synthesize a per-store device timestamp.
create function caspi_link.publish_health() returns void
language plpgsql set search_path='' as $fn$
declare
  sites text[];
  active_id uuid;
  prior public.scale_controller_status;
begin
  select coalesce(array_agg(d.store_id order by d.store_id),'{}') into sites
    from caspi_link.devices d join caspi_link.service_state v using(store_id)
    where d.mode='live' and v.mode='live'
      and d.last_seen>now()-interval '90 seconds' and v.seen_at>now()-interval '90 seconds';
  select j.request_id into active_id from caspi_link.jobs j
    join public.scale_product_change_requests r on r.id=j.request_id and r.store_id=j.store_id
    where j.finished_at is null and j.kind='product' and j.store_id=any(sites)
      and r.status='processing' and r.lease_token=j.lease order by j.created_at limit 1;
  select * into prior from public.scale_controller_status where controller_id='central-windows';
  -- Don't race a separately restarted legacy controller.
  if prior.detail_code is distinct from 'store_services' then
    if prior.heartbeat_at>now()-interval '90 seconds' then return; end if;
    prior.instance_id:=gen_random_uuid();
    prior.started_at:=clock_timestamp();
  end if;
  insert into public.scale_controller_status(controller_id,instance_id,state,started_at,heartbeat_at,
    store_ids,current_request_id,detail_code)
  values('central-windows',prior.instance_id,
    case cardinality(sites) when 5 then 'online' when 0 then 'stopped' else 'degraded' end,
    prior.started_at,clock_timestamp(),sites,active_id,'store_services')
  on conflict(controller_id) do update set instance_id=excluded.instance_id,state=excluded.state,
    started_at=excluded.started_at,heartbeat_at=excluded.heartbeat_at,store_ids=excluded.store_ids,
    current_request_id=excluded.current_request_id,detail_code=excluded.detail_code
  where scale_controller_status.detail_code='store_services'
     or scale_controller_status.heartbeat_at<=now()-interval '90 seconds';
end $fn$;
revoke all on function caspi_link.publish_health() from public,anon,authenticated;

-- Latest independent outcome by store and lane, using existing indexed history.
-- This consumes no polling or extra copies of receipts. A successful lane is
-- unable to hide a failure in another one.
create view caspi_link.lane_status with (security_invoker=true) as
select d.store_id,k.lane,last_job.finished_at,
  case last_job.result when 'succeeded' then 'normal' when 'failed' then 'warning'
    when 'deferred' then 'recovering' else 'unobserved' end as state,
  last_job.reason
from caspi_link.devices d
cross join (values ('product'),('text'),('refresh'),('text_refresh'),('read')) k(lane)
left join lateral (
  select result,reason,finished_at from (
    select j.result,j.reason,j.finished_at from caspi_link.jobs j
      where j.store_id=d.store_id and j.kind=k.lane and k.lane in ('product','text')
    union all
    select t.result,t.reason,t.finished_at from caspi_link.read_tasks t
      where t.store_id=d.store_id and
        ((k.lane='refresh' and t.kind in ('refresh','scheduled')) or
         (k.lane='text_refresh' and t.kind='text') or (k.lane='read' and t.kind='read'))
  ) events where finished_at is not null and result<>'superseded'
    order by finished_at desc limit 1
) last_job on true;
revoke all on caspi_link.lane_status from public,anon,authenticated;

-- Evidence for a price/code investigation. The source of an observation is
-- not necessarily the writer. No customer data or duplicate history table.
create view caspi_link.product_observations with (security_invoker=true) as
select r.store_id,r.operation_id,r.published_at,
  r.operation#>>'{receipt,completed_at}' observed_at,
  r.operation#>>'{receipt,result,department}' department,
  item.plu,item.classification,item.product_code,item.normal_price,
  case when r.operation->>'command'='read_plu' then 'observation'
       when r.operation#>>'{receipt,result,mode}'='unchanged' then 'unchanged'
       when r.operation#>>'{receipt,result,mode}'='applied'
        and r.operation#>>'{receipt,result,ack}'='W02:O01'
       then case r.operation#>>'{receipt,origin}' when 'central_remote' then 'central'
            when 'local_bluetooth' then 'bluetooth' else 'unattributed' end
       else 'unattributed' end evidence
from public.caspi_operation_receipts r
cross join lateral (
  select max(f->>'little_endian') filter(where f->>'field'='02') plu,
         max(f->>'little_endian') filter(where f->>'field'='03') classification,
         max(f->>'little_endian') filter(where f->>'field'='0B') product_code,
         max(f->>'little_endian') filter(where f->>'field'='06') normal_price
  from jsonb_array_elements(case
    when r.operation->>'command'='read_plu' and r.operation#>'{receipt,bcc_valid}'='true'::jsonb
      and jsonb_typeof(r.operation#>'{receipt,result,fields}')='array'
      then r.operation#>'{receipt,result,fields}'
    when r.operation->>'command'='write_plu' and r.operation#>'{receipt,read_back_verified}'='true'::jsonb
      and r.operation#>'{receipt,result,verified_readback,bcc_valid}'='true'::jsonb
      and jsonb_typeof(r.operation#>'{receipt,result,verified_readback,fields}')='array'
      then r.operation#>'{receipt,result,verified_readback,fields}'
    else '[]'::jsonb end) f
  having count(*) filter(where f->>'field'='02')=1 and
         count(*) filter(where f->>'field'='03')=1 and
         count(*) filter(where f->>'field'='0B')=1 and
         count(*) filter(where f->>'field'='06')=1
) item
where r.operation#>>'{receipt,status}'='succeeded'
  and r.operation->>'command' in ('read_plu','write_plu');
revoke all on caspi_link.product_observations from public,anon,authenticated;


-- Patch only the audited definitions. Preserve owners, ACLs, device identity,
-- command validation, receipts, lease checks and every unrelated branch.
do $upgrade$
declare src text; target regprocedure;
begin

  target:='caspi_link.poll(text,text,text)'::regprocedure;
  if (select md5(prosrc) from pg_proc where oid=target) is distinct from 'e51eac6af01aebca3f65cd399c656d4a' then
    raise exception 'unexpected_caspi_poll_definition';
  end if;
  src:=pg_get_functiondef(target);
  src:=replace(src,$old$status in ('pending','applying')$old$,$new$(status in ('pending','applying') or
          (status='processing' and recovery_state='prewrite_pending'
           and recovery_available_at<=now() and recovery_attempts<1
           and not exists(select from caspi_link.jobs held where held.kind='product'
                          and held.request_id=scale_product_change_requests.id
                          and (held.dispatched_at is not null or held.result is distinct from 'deferred'))))$new$);
  execute src;

  target:='caspi_link.exchange(text,text,text,jsonb)'::regprocedure;
  if (select md5(prosrc) from pg_proc where oid=target) is distinct from '18e589971e1b52d91dffa85386158985' then
    raise exception 'unexpected_caspi_exchange_definition';
  end if;
  src:=pg_get_functiondef(target);
  src:=replace(src,$old$status in ('pending','applying')$old$,$new$(status in ('pending','applying') or
          (status='processing' and recovery_state='prewrite_pending'
           and recovery_available_at<=now() and recovery_attempts<1
           and not exists(select from caspi_link.jobs held where held.kind='product'
                          and held.request_id=scale_product_change_requests.id
                          and (held.dispatched_at is not null or held.result is distinct from 'deferred'))))$new$);
  src:=replace(src,$old$values(v_id,d.store_id,v_kind,v_request,v_lease,v_task) returning * into j;$old$,$new$values(v_id,d.store_id,v_kind,v_request,v_lease,v_task)
        on conflict(op) do update set lease=excluded.lease,created_at=clock_timestamp(),
          finished_at=null,result=null,reason=null
        where jobs.kind='product' and excluded.kind='product' and jobs.store_id=excluded.store_id
          and jobs.request_id=excluded.request_id and jobs.task=excluded.task
          and jobs.dispatched_at is null and jobs.result='deferred' and jobs.receipt_hash is null
          and p.recovery_attempts=1
        returning * into j;
      if not found then raise exception 'product_operation_conflict'; end if;$new$);
  src:=replace(src,$old$    update caspi_link.jobs set dispatched_at=clock_timestamp() where op=j.op;$old$,$new$    if j.kind='product' then
      perform public.report_scale_product_change_progress(p.id,j.lease,'connecting',null,j.op);
    elsif j.kind='text' then
      perform public.report_scale_text_change_progress(t.id,j.lease,'connecting',null,j.op);
    end if;
    update caspi_link.jobs set dispatched_at=clock_timestamp() where op=j.op;$new$);
  src:=replace(src,$old$  v_result:=case when v_ok then 'succeeded' else 'failed' end;$old$,$new$  -- Only a positive offline report BEFORE start can hand a lease back once.
  -- CASPi must never receive a second dispatch for an uncertain operation.
  if j.kind='product' and v_code='device_offline' and j.dispatched_at is null
      and j.receipt_hash is null and v_wire is null and v_receipt is null
      and p.recovery_attempts=0 and p.recovery_state='none'
      and not exists(select from public.caspi_operation_receipts where operation_id=j.op)
      and not exists(select from public.scale_product_change_progress
         where request_id=p.id and stage not in ('request_received','claimed')) then
    perform public.defer_scale_product_change_prewrite(p.id,j.lease,v_code,15,false);
    update caspi_link.jobs set finished_at=clock_timestamp(),result='deferred',reason=v_code where op=j.op;
    return jsonb_build_object('closed',true,'op',j.op,'result','deferred');
  end if;
  -- Lack of proof after dispatch must remain an attention state in SeaCode.
  if not v_ok and j.dispatched_at is not null and
     (v_code='evidence_invalid' or v_receipt->'write_started'='true'::jsonb) then
    v_code:='outcome_unknown';
  end if;
  v_result:=case when v_ok then 'succeeded' else 'failed' end;$new$);
  src:=replace(src,$old$    -- The receipt RPC above compared EVERY requested field to the decoded
    -- read-back plus PLU identity and ACK. Preserve the original JSON types.
    perform public.complete_scale_product_change_request(p.id,j.lease,v_ok,
      case when v_ok then p.requested_fields end,v_code,v_message,false);$old$,$new$    if v_ok then
      -- The accepted receipt has unique CAS fields, matching PLU and valid
      -- BCC (plus write ACK when applied). Pass the observed values only.
      select jsonb_object_agg(m.key, case when m.is_text then f->'text'
                                         else f->'little_endian' end)
        into v_after
        from jsonb_array_elements(v_receipt#>'{result,verified_readback,fields}') f
        join (values
          ('03','classification',false), ('04','plu_type',false),
          ('06','normal_price',false), ('0B','product_code',false),
          ('0D','tare',false), ('0F','quantity_unit_number',false),
          ('10','valid_days',false), ('19','ingredients_number',false),
          ('4F','processing_time_display',false), ('5A','advertising_number',false),
          ('0A','product_name_1',true), ('1E','product_name_2',true),
          ('1F','product_name_3',true), ('5C','product_name_4',true),
          ('5D','product_name_5',true)
        ) m(code,key,is_text) on m.code=f->>'field'
        where p.requested_fields ? m.key;
      if v_after is null then raise exception 'scale_change_readback_required'; end if;
      if v_receipt#>>'{result,mode}'='applied' then
        perform public.report_scale_product_change_progress(p.id,j.lease,'current_value_checked',null,j.op);
        perform public.report_scale_product_change_progress(p.id,j.lease,'write_started',null,j.op);
        perform public.report_scale_product_change_progress(p.id,j.lease,'write_acknowledged',null,j.op);
        perform public.report_scale_product_change_progress(p.id,j.lease,'readback_started',null,j.op);
      else
        perform public.report_scale_product_change_progress(p.id,j.lease,'no_write_needed',null,j.op);
      end if;
      perform public.report_scale_product_change_progress(p.id,j.lease,'readback_verified',null,j.op);
      select * into strict p from public.confirm_scale_product_change_readback(p.id,j.lease,v_after);
      if p.readback_matched is not true then raise exception 'caspi_readback_mismatch'; end if;
    else
      if v_code in ('outcome_unknown','delivery_unknown','evidence_invalid') or v_code like '%expected%' then
        perform public.report_scale_product_change_progress(p.id,j.lease,'verification_needed',null,j.op);
      end if;
      perform public.complete_scale_product_change_request(p.id,j.lease,false,
        null,v_code,v_message,false);
    end if;$new$);
  src:=replace(src,$old$    perform public.complete_scale_text_change_request(t.id,j.lease,v_after->>'presence',v_after->>'text',v_evidence);$old$,$new$    if v_evidence->'ack_verified'='true'::jsonb then
      perform public.report_scale_text_change_progress(t.id,j.lease,'write_started',null,j.op);
      perform public.report_scale_text_change_progress(t.id,j.lease,'ack_received',null,j.op);
    end if;
    if v_after->'bcc_valid'='true'::jsonb then
      perform public.report_scale_text_change_progress(t.id,j.lease,'bcc_verified',null,j.op);
    end if;
    perform public.report_scale_text_change_progress(t.id,j.lease,'readback_started',null,j.op);
    perform public.report_scale_text_change_progress(t.id,j.lease,'readback_verified',null,j.op);
    perform public.complete_scale_text_change_request(t.id,j.lease,v_after->>'presence',v_after->>'text',v_evidence);$new$);
  execute src;

  target:='caspi_link.service_poll(text,text,text)'::regprocedure;
  if (select md5(prosrc) from pg_proc where oid=target) is distinct from 'c0187baf94cbf4e03e6ab9612994728b' then
    raise exception 'unexpected_caspi_service_poll_definition';
  end if;
  src:=pg_get_functiondef(target);
  src:=replace(src,$old$coalesce(v.last_full,'epoch') < now()-interval '35 minutes'
       and coalesce(v.last_full_attempt,'epoch') < now()-interval '10 minutes'$old$,$new$caspi_link.full_due(s,v.last_full,v.last_full_attempt)$new$);
  execute src;

  target:='caspi_link.next_read(text,text,text)'::regprocedure;
  if (select md5(prosrc) from pg_proc where oid=target) is distinct from 'de2a3068ebfa7c82ba892c7092293de2' then
    raise exception 'unexpected_caspi_next_read_definition';
  end if;
  src:=pg_get_functiondef(target);
  src:=replace(src,$old$coalesce(v.last_full,'epoch')<now()-interval '35 minutes'
       and coalesce(v.last_full_attempt,'epoch')<now()-interval '10 minutes'$old$,$new$caspi_link.full_due(s,v.last_full,v.last_full_attempt)$new$);
  src:=replace(src,$old$ insert into caspi_link.read_tasks(op,store_id,kind,token,data) values(id,s,typ,tok,body);$old$,$new$ insert into caspi_link.read_tasks(op,store_id,kind,token,data) values(id,s,typ,tok,body)
 on conflict(op) do update set created_at=clock_timestamp(),finished_at=null,result=null,reason=null,proof=null
 where excluded.kind='read' and read_tasks.kind='read' and read_tasks.reason='remote_deferred'
   and read_tasks.store_id=excluded.store_id and read_tasks.data=excluded.data
   and read_tasks.finished_at is not null;
 if not found then raise exception 'read_operation_conflict'; end if;$new$);
  execute src;

  target:='caspi_link.finish_read(text,text,jsonb)'::regprocedure;
  if (select md5(prosrc) from pg_proc where oid=target) is distinct from '8c5e3b1c0b29c5905c72354e3b80f5e7' then
    raise exception 'unexpected_caspi_finish_read_definition';
  end if;
  src:=pg_get_functiondef(target);
  src:=replace(src,$old$   if j.kind='read' then
     update public.caspi_remote_read_requests set status='failed'$old$,$new$   if j.kind='read' then
     -- Only retry explicit transport failures of read tasks. The same operation
     -- and payload are mandatory. Invalid evidence and writes cannot enter here.
     if err='device_read_failed' and b ? 'failure' and exists (
         select from public.caspi_remote_read_requests where operation_id=j.op
           and store_id=s and attempt_count<3 and lease_until>clock_timestamp()
           and command in ('aggregate_day','collect_aggregate','reconcile_text','reconcile_write')) then
       perform public.defer_caspi_remote_read(j.op,'store-link-'||pi,err);
       update caspi_link.read_tasks set finished_at=clock_timestamp(),result='failed',reason='remote_deferred'
         where op=j.op;
       return jsonb_build_object('closed',true,'op',j.op,'result','failed');
     end if;
     update public.caspi_remote_read_requests set status='failed'$new$);
  src:=replace(src,$old$ if j.kind='refresh' then$old$,$new$ if not ok and j.kind in ('scheduled','refresh') then
   perform public.report_scale_snapshot_observation(s,pi,false,null,null,null,null,false,
     case err when 'device_read_failed' then 'scale_refresh_connection_failed'
       when 'snapshot_conflict' then 'scale_refresh_snapshot_failed'
       else 'scale_refresh_validation_failed' end);
 end if;
 if j.kind='refresh' then$new$);
  execute src;

  target:='caspi_link.monitor()'::regprocedure;
  if (select md5(prosrc) from pg_proc where oid=target) is distinct from '06a27f16d7c911c7bef57e35d2ece311' then
    raise exception 'unexpected_caspi_monitor_definition';
  end if;
  src:=pg_get_functiondef(target);
  src:=replace(src,$old$ if not pg_try_advisory_xact_lock(hashtextextended('waterbe-store-monitor',0)) then return;end if;$old$,$new$ if not pg_try_advisory_xact_lock(hashtextextended('waterbe-store-monitor',0)) then return;end if;
 -- A legacy display must never interrupt watchdog checks or backup rotation.
 begin
   perform caspi_link.publish_health();
 exception when others then
   raise warning 'controller_health_unavailable (%)',sqlstate;
 end;$new$);
  execute src;
end $upgrade$;
select caspi_link.publish_health();
