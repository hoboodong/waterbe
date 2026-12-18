-- A subsequent advertising refresh must not hide a failed ingredient read.
-- Same independent state per site and type for writes and refreshes.
create or replace view caspi_link.lane_status with (security_invoker=true) as
select d.store_id,k.lane,last_job.finished_at,
  case last_job.result when 'succeeded' then 'normal' when 'failed' then 'warning'
    when 'deferred' then 'recovering' else 'unobserved' end as state,
  last_job.reason,k.text_type
from caspi_link.devices d
cross join (values ('product',null),('text','ingredient'),('text','advertising'),
                   ('refresh',null),('text_refresh','ingredient'),
                   ('text_refresh','advertising'),('read',null)) k(lane,text_type)
left join lateral (
  select result,reason,finished_at from (
    select j.result,j.reason,j.finished_at from caspi_link.jobs j
      where j.store_id=d.store_id and j.kind=k.lane and k.lane in ('product','text')
        and (k.text_type is null or j.task->>'text_type'=k.text_type)
    union all
    select t.result,t.reason,t.finished_at from caspi_link.read_tasks t
      where t.store_id=d.store_id and
        ((k.lane='refresh' and t.kind in ('refresh','scheduled')) or
         (k.lane='text_refresh' and t.kind='text' and t.data->>'text_type'=k.text_type) or
         (k.lane='read' and t.kind='read'))
  ) events where finished_at is not null and result<>'superseded'
    order by finished_at desc limit 1
) last_job on true;
revoke all on caspi_link.lane_status from public,anon,authenticated;
