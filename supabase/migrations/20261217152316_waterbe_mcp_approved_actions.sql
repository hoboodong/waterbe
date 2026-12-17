-- Deliberately no Data API or app grants. Approval is a separate administrator
-- action. Store only the client digest and the exact canonical request digest.
create table waterbe_mcp.permits (
  operation_id uuid primary key,
  client_hash text not null references waterbe_mcp.clients(token_hash),
  action text not null check (action in ('scale.collect','scale.day.read','scale.products.refresh',
    'scale.texts.refresh','scale.product.change','scale.text.change')),
  store_id text not null check(store_id in ('mia','mapo','mooner','wangsimni','wolgye')),
  fingerprint text not null check(fingerprint ~ '^[a-f0-9]{64}$'),
  approved_at timestamptz not null default now(),
  submitted_at timestamptz, request_id uuid, requested_at timestamptz
);
alter table waterbe_mcp.permits enable row level security;
revoke all on waterbe_mcp.permits from public,anon,authenticated,service_role;

create function waterbe_mcp.dispatch(p_id uuid,p_client text,p_digest text,p_action text,p_args jsonb)
returns text language plpgsql security invoker set search_path='' as $$
declare
  permit waterbe_mcp.permits; s text:=p_args->>'store'; pi_name text; r_id uuid; stamp timestamptz;
  wire jsonb; product public.scale_product_change_requests; txt public.scale_text_change_requests;
  pr public.scale_refresh_requests; tr public.scale_text_refresh_requests; expected text;
  snapshot public.scale_sync_store_status; old_text public.scale_text_snapshots;
begin
  select * into permit from waterbe_mcp.permits where operation_id=p_id for update;
  if not found or permit.client_hash is distinct from p_client or permit.fingerprint is distinct from p_digest
     or permit.action is distinct from p_action or permit.store_id is distinct from s
     or not exists(select from waterbe_mcp.clients where token_hash=p_client and revoked_at is null and expires_at>now())
     then return 'approval_required'; end if;
  if permit.submitted_at is not null then return 'already_submitted'; end if;
  if permit.approved_at < clock_timestamp()-interval '10 minutes' then return 'expired'; end if;
  select d.pi into pi_name from caspi_link.devices d join caspi_link.service_state v using(store_id)
   where d.store_id=s and d.mode='live' and v.mode='live' and least(d.last_seen,v.seen_at)>now()-interval '3 minutes'
   and d.last_seen is not null and v.seen_at is not null;
  if pi_name is null then return 'device_unavailable';end if;
  perform set_config('request.headers',jsonb_build_object('x-store-id',s)::text,true);
  if p_action in ('scale.collect','scale.day.read') then
    wire:=jsonb_build_object('type','request','protocol_version',1,'operation_id',p_id,'store_id',pi_name,
       'origin','central_remote','command',case when p_action='scale.collect' then 'collect_aggregate' else 'aggregate_day' end);
    if p_action='scale.day.read' then
      wire:=wire||jsonb_build_object('business_date',(p_args->>'business_date')::date,
        'offset',(p_args->>'offset')::int,'limit',(p_args->>'limit')::int);
    end if;
    -- App request_caspi_remote_read requires an end-user JWT. This operator
    -- producer submits only these two fixed commands to the same store queue.
    insert into public.caspi_remote_read_requests(operation_id,store_id,caspi_store_id,command,request)
      values(p_id,s,pi_name,wire->>'command',wire) returning operation_id,created_at into r_id,stamp;
  elsif p_action='scale.products.refresh' then
    pr:=public.request_scale_refresh(s); stamp:=pr.requested_at;
  elsif p_action='scale.texts.refresh' then
    tr:=public.request_scale_text_refresh(s,p_args->>'text_type'); r_id:=tr.id; stamp:=tr.requested_at;
  elsif p_action='scale.product.change' then
    select * into snapshot from public.scale_sync_store_status where app_store_id=s for share;
    if snapshot.content_sha256 is distinct from p_args->>'base_content_sha256' or
       snapshot.last_full_verified_at is null or snapshot.last_full_verified_at<now()-interval '45 minutes'
       or snapshot.last_error_code is not null then return 'refresh_required'; end if;
    execute format('select f->>''value'' from public.%I t,jsonb_array_elements(t.fields) f
      where t.department_number=$1 and t.plu_number=$2 and f->>''semantic_key''=''normal_price''
      and f->>''presence''=''value''','scale_product_snapshots_'||s)
      into strict expected using (p_args->>'department')::int,(p_args->>'plu')::int;
    if expected is distinct from p_args->>'expected_price' or expected=p_args->>'price' then return 'baseline_mismatch'; end if;
    product:=public.request_scale_product_change(s,(p_args->>'department')::int,(p_args->>'plu')::int,
      jsonb_build_object('normal_price',expected::int),jsonb_build_object('normal_price',(p_args->>'price')::int),
      p_id,snapshot.content_sha256);
    r_id:=product.id;stamp:=product.requested_at;
  elsif p_action='scale.text.change' then
    select * into old_text from public.scale_text_snapshots where store_id=s and text_type=p_args->>'text_type'
      and text_number=(p_args->>'text_number')::int for share;
    if not found or old_text.presence is distinct from p_args->>'expected_presence'
      or nullif(old_text.content,'') is distinct from p_args->>'expected_content'
      or old_text.content=p_args->>'content' then return 'baseline_mismatch'; end if;
    txt:=public.request_scale_text_change_idempotent(p_id,s,p_args->>'text_type',(p_args->>'text_number')::int,
      'upsert',old_text.presence,nullif(old_text.content,''),p_args->>'content');
    r_id:=txt.id;stamp:=txt.requested_at;
  else raise exception 'unsupported'; end if;
  if stamp is null then raise exception 'missing receipt';end if;
  update waterbe_mcp.permits set submitted_at=clock_timestamp(),request_id=r_id,requested_at=stamp where operation_id=p_id;
  perform public.append_waterbe_history(jsonb_build_object('source','waterbe','feature',p_action,'store',s,
    'event_id','cloud-submit-'||p_id,'operation_id',p_id,'kind','request','result','pending',
    'target','store_queue','observed_at',now(),'route','waterbe-mcp'));
  return 'submitted';
end $$;
revoke all on function waterbe_mcp.dispatch(uuid,text,text,text,jsonb) from public,anon,authenticated,service_role;

create function waterbe_mcp.action_status(p_id uuid,p_client text)
returns jsonb language plpgsql stable security invoker set search_path='' as $$
declare p waterbe_mcp.permits; v jsonb;
begin
 select * into p from waterbe_mcp.permits where operation_id=p_id and client_hash=p_client;
 if not found then return jsonb_build_object('state','unknown'); end if;
 if p.submitted_at is null then
   return jsonb_build_object('state',case when p.approved_at<now()-interval '10 minutes' then 'expired' else 'approved' end);
 end if;
 if p.action in ('scale.collect','scale.day.read') then
   select jsonb_build_object('state',status,'completed_at',completed_at,'error_code',error_code,
     'receipt_hash',receipt->>'receipt_hash','result',receipt->'result') into v
     from public.caspi_remote_read_requests where operation_id=p.request_id and store_id=p.store_id;
 elsif p.action='scale.products.refresh' then
   select jsonb_build_object('state',status,'completed_at',completed_at,'error_code',failure_code) into v
     from public.scale_refresh_requests where requested_at=p.requested_at and store_id=p.store_id;
 elsif p.action='scale.texts.refresh' then
   select jsonb_build_object('state',status,'completed_at',completed_at,'error_code',failure_code) into v
     from public.scale_text_refresh_requests where id=p.request_id and store_id=p.store_id;
 elsif p.action='scale.product.change' then
   select jsonb_build_object('state',status,'verified_at',verified_at,'error_code',failure_code,
     'readback_matched',readback_matched,'result',result_fields) into v
     from public.scale_product_change_requests where id=p.request_id and store_id=p.store_id;
 elsif p.action='scale.text.change' then
   select jsonb_build_object('state',status,'completed_at',completed_at,'error_code',failure_code,
     'actual_presence',actual_presence,'actual_content',actual_content,'rollback_status',rollback_status) into v
     from public.scale_text_change_requests where id=p.request_id and store_id=p.store_id;
 end if;
 return jsonb_build_object('operation_id',p_id,'store',p.store_id,'action',p.action,'submitted_at',p.submitted_at,
        'request_id',p.request_id)||coalesce(v,jsonb_build_object('state','execution_unknown'));
end $$;
revoke all on function waterbe_mcp.action_status(uuid,text) from public,anon,authenticated,service_role;
