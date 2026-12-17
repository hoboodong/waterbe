-- Metadata only. No business writes, message delivery or credential grants.
create schema waterbe_guard;
revoke all on schema waterbe_guard from public, anon, authenticated, service_role;
alter default privileges in schema waterbe_guard revoke execute on functions from public;

create table waterbe_guard.events (
  id bigint generated always as identity primary key,
  observed_at timestamptz not null default clock_timestamp(),
  issue text not null, opened boolean not null
);
create table waterbe_guard.active (
  issue text primary key, since timestamptz not null default now()
);
create table waterbe_guard.health (
  singleton boolean primary key default true check(singleton),
  checked_at timestamptz, backup_checked timestamptz, backup_fault boolean
);
insert into waterbe_guard.health default values;
create table waterbe_guard.drills (
  id bigint generated always as identity primary key,
  requested timestamptz not null default now(), nonce_hash bytea,
  started timestamptz, finished timestamptz, passed boolean,
  phase text, counts jsonb
);
create table waterbe_guard.contracts (
  project text primary key check(project in ('waterbe','cascl5200','seacode_new')),
  revision text not null check (revision ~ '^[0-9a-f]{40}$'),
  fingerprint text not null check(fingerprint ~ '^[0-9a-f]{64}$'),
  run_number bigint not null, attempt int not null, passed boolean not null,
  received timestamptz not null default now()
);
alter table waterbe_guard.events enable row level security;
alter table waterbe_guard.active enable row level security;
alter table waterbe_guard.health enable row level security;
alter table waterbe_guard.drills enable row level security;
alter table waterbe_guard.contracts enable row level security;

create function waterbe_guard.record_issue(k text, bad boolean) returns void
language plpgsql set search_path='' as $$
begin
  if bad is not false then
    insert into waterbe_guard.active(issue) values(k) on conflict do nothing;
  else
    delete from waterbe_guard.active where issue=k;
  end if;
  if found then
    insert into waterbe_guard.events(issue,opened) values(k,coalesce(bad,true));
  end if;
end $$;

create function waterbe_guard.contract_check() returns boolean
language sql stable set search_path='' as $$
  select count(*)=3 and count(distinct fingerprint)=1
     and bool_and(passed and received>now()-interval '36 hours')
  from waterbe_guard.contracts
$$;

create function waterbe_guard.report(p text,rev text,fp text,n bigint,a int,ok boolean)
returns boolean language plpgsql set search_path='' as $$
declare good boolean;
begin
  perform pg_advisory_xact_lock(737008,1);
  insert into waterbe_guard.contracts as c values(p,rev,fp,n,a,ok,now())
  on conflict (project) do update set revision=rev,fingerprint=fp,run_number=n,
    attempt=a,passed=ok,received=now()
    where (c.run_number,c.attempt)<(n,a);
  if not found and not exists(select from waterbe_guard.contracts
    where project=p and run_number=n and attempt=a and revision=rev
    and fingerprint=fp and passed=ok) then return false; end if;
  good:=waterbe_guard.contract_check();
  if (select count(*) from waterbe_guard.contracts)=3 then
    perform waterbe_guard.record_issue('projects.contract',not good);
  end if;
  return good;
end $$;

create function waterbe_guard.tick() returns void language plpgsql set search_path='' as $$
declare r record; b jsonb; d waterbe_guard.drills; t timestamptz:=now();
begin
  if not pg_try_advisory_xact_lock(737008,1) then return; end if;
  for r in select s.store_id,dv.last_seen,dv.mode device_mode,v.mode,v.seen_at,
     v.last_sync,v.last_collection,v.last_full,w.alarm
     from (values ('mapo'),('mia'),('mooner'),('wangsimni'),('wolgye')) s(store_id)
     left join caspi_link.devices dv using(store_id)
     left join caspi_link.service_state v using(store_id)
     left join caspi_link.watch w using(store_id)
  loop
    perform waterbe_guard.record_issue(r.store_id||'.connection',
      r.device_mode<>'live' or r.mode<>'live' or r.last_seen<t-interval '3 minutes'
      or r.seen_at<t-interval '3 minutes');
    perform waterbe_guard.record_issue(r.store_id||'.sync',r.last_sync<t-interval '7 minutes');
    perform waterbe_guard.record_issue(r.store_id||'.collection',r.last_collection<t-interval '25 minutes');
    perform waterbe_guard.record_issue(r.store_id||'.full_read',r.last_full<t-interval '70 minutes');
    perform waterbe_guard.record_issue(r.store_id||'.watch',r.alarm<>'ok');
  end loop;
  perform waterbe_guard.record_issue('history.monitor',not exists(
    select from waterbe_ops.control where live and alarm='ok'
    and last_check>=t-interval '4 minutes' and monitored_at>=t-interval '4 minutes'));
  perform waterbe_guard.record_issue('history.queue',exists(select from waterbe_ops.outbox
    where published_at is null and (fault or created_at<t-interval '5 minutes')));
  perform waterbe_guard.record_issue('backup.scheduler',not exists(select from waterbe_ops.control
    where backup_enabled and backup_checked>=t-interval '5 minutes'));
  perform waterbe_guard.record_issue('backup.pending',exists(
    select from caspi_link.archives a where a.recorded_at<t-interval '15 minutes'
    and not exists(select from caspi_link.mirror m where m.digest=a.digest and m.file_id is not null
      and m.bundle_hash is not null)));
  if (select backup_checked is null or backup_checked<=t-interval '5 minutes' from waterbe_guard.health) then
    b:=waterbe_mcp.backup_status();
    update waterbe_guard.health set backup_checked=t,backup_fault=(
      coalesce(jsonb_array_length(b->'streams'),0)<>4 or coalesce(jsonb_array_length(b->'archives'),0)<>5
      or exists(select from jsonb_array_elements((b->'streams')||(b->'archives')) j
        where coalesce((j->>'gaps')::bigint,-1)<>0));
    perform waterbe_guard.record_issue('backup.chain',(select backup_fault from waterbe_guard.health));
    perform waterbe_guard.record_issue('sales.pending',(b->>'unmirrored_sales_sources')::int>0);
  end if;
  perform waterbe_guard.record_issue('sales.execution',not exists(select from waterbe_ops.runs
    where state='complete' and finished_at>t-interval '16 hours'));
  select * into d from waterbe_guard.drills order by id desc limit 1;
  perform waterbe_guard.record_issue('backup.restore',d.id is null or d.passed is false
     or (d.passed is null and d.requested<t-interval '8 minutes')
     or not exists(select from waterbe_guard.drills where passed and finished>t-interval '30 hours'));
  perform waterbe_guard.record_issue('projects.contract',not waterbe_guard.contract_check());
  update waterbe_guard.health set checked_at=t;
end $$;

-- A one-use ticket is generated in the DB. The HTTP request carries no persistent secret.
create function waterbe_guard.request_drill() returns bigint language plpgsql set search_path='' as $$
declare ticket text:=gen_random_uuid()::text; request_id bigint; drill_id bigint;
begin
  perform pg_advisory_xact_lock(737008,2);
  if exists(select from waterbe_guard.drills where passed is null and requested>now()-interval '8 minutes')
    then raise exception 'drill running'; end if;
  update waterbe_guard.drills set nonce_hash=null, passed=false, phase='expired',finished=now()
    where passed is null;
  insert into waterbe_guard.drills(nonce_hash,phase) values(sha256(convert_to(ticket,'UTF8')),'queued')
    returning id into drill_id;
  select net.http_post(url:='https://uvlmxspvgaagqaisdvhj.supabase.co/functions/v1/waterbe-guard/restore',
    headers:=jsonb_build_object('Content-Type','application/json','Authorization','Bearer '||ticket),
    body:='{}'::jsonb,timeout_milliseconds:=110000) into request_id;
  return drill_id;
end $$;

create view waterbe_guard.dot_feed as
select id,observed_at,issue,case when opened then 'incident' else 'recovery' end as event
from waterbe_guard.events;
create view waterbe_guard.dot_status as
select h.checked_at, h.checked_at is null or h.checked_at < now()-interval '3 minutes' as stale,
  (select coalesce(jsonb_agg(issue order by issue),'[]'::jsonb) from waterbe_guard.active) issues,
  (select max(finished) from waterbe_guard.drills where passed) last_restore,
  (select max(id) from waterbe_guard.events) latest_id from waterbe_guard.health h;
revoke all on all tables in schema waterbe_guard from public, anon, authenticated, service_role;
revoke all on all functions in schema waterbe_guard from public, anon, authenticated, service_role;
grant usage on schema waterbe_guard to supabase_read_only_user;
grant select on waterbe_guard.dot_status,waterbe_guard.dot_feed to supabase_read_only_user;
