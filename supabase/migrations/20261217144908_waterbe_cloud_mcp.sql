-- No Data API grants, cron or operational changes. Only project administrators
-- can register a client. The private token never enters Postgres.
create schema waterbe_mcp;
revoke all on schema waterbe_mcp from public, anon, authenticated, service_role;
create table waterbe_mcp.clients (
  token_hash text primary key check (token_hash ~ '^[0-9a-f]{64}$'),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default now()+interval '30 days',
  revoked_at timestamptz,
  check (expires_at > created_at and expires_at <= created_at+interval '30 days')
);
alter table waterbe_mcp.clients enable row level security;
revoke all on waterbe_mcp.clients from public, anon, authenticated, service_role;

create function waterbe_mcp.backup_status() returns jsonb
language sql stable security invoker set search_path = '' as $$
with completed as (
 select stream,id,parent,digest,start_seq,last_seq,done_at,file_id,content_sha,
        lag(digest) over w as previous,lag(last_seq) over w as previous_seq
 from waterbe_ops.packs where state='done'
 window w as (partition by stream order by id)
), streams as (
 select s.stream,count(p.id) as completed,max(done_at) as latest,
 count(p.id) filter(where done_at>=now()-interval '24 hours') as completed_24h,
 count(p.id) filter(where parent is distinct from previous or start_seq<>previous_seq
    or digest is null or file_id is null or content_sha is null) as gaps,
 min(start_seq) as first_seq,max(last_seq) as last_seq
 from (values ('baseline'),('history'),('namseon'),('daeyoung')) s(stream)
 left join completed p using(stream) group by s.stream
), archives as (
 select a.store_id,a.seq,a.parent,a.digest,m.checked_at,
 lag(a.digest) over(partition by a.store_id order by a.seq) as previous
 from caspi_link.archives a left join caspi_link.mirror m
 on m.digest=a.digest and m.file_id is not null and m.bundle_hash is not null
), stores as (
 select s.store_id,count(a.seq) as archived,max(checked_at) as latest_mirror,
 count(a.seq) filter(where checked_at is null) as pending,
 count(a.seq) filter(where parent is distinct from previous) as gaps
 from (values ('mapo'),('mia'),('mooner'),('wangsimni'),('wolgye')) s(store_id)
 left join archives a using(store_id) group by s.store_id
), sources as (
 select 'namseon' as src,file_id,imported_at from public.namseon_sales_sources
 union all select 'daeyoung',file_id,imported_at from public.daeyoung_sales_sources
)
select jsonb_build_object(
 'checked_at',now(), 'enabled',c.backup_enabled,'last_scheduler_check',c.backup_checked,
 'monitor_ok',c.alarm='ok','monitor_at',c.monitored_at, 'cutover_seq',c.first_seq,
 'streams',(select jsonb_agg(x order by stream) from streams x),
 'history_head',(select max(sequence) from public.waterbe_operation_history),
 'unmirrored_sales_sources',(select count(*) from sources s where not exists
   (select from waterbe_ops.sales_checkpoint m where m.src=s.src and m.file_id=s.file_id and m.version=s.imported_at)),
 'in_progress',(select count(*) from waterbe_ops.packs where state in ('queued','running')),
 'unsuccessful_attempts_24h',(select count(*) from waterbe_ops.packs where queued_at>=now()-interval '24 hours'
    and state in ('failed','expired','unclaimed')),
 'archives',(select jsonb_agg(x order by store_id) from stores x),
 'scope','Drive manifest and chain metadata only. No restore, legacy SQLite, Auth or full Storage verification.'
) from waterbe_ops.control c where c.id
$$;
revoke all on function waterbe_mcp.backup_status() from public,anon,authenticated,service_role;
