-- Emergency rollback only for this exact fix. No data, schedule,
-- role or queue changes. The migration must run as one transaction.
do $patch$
declare
  fn regprocedure;
  ddl text;
  old_expr text;
  new_expr text;
  entry record;
begin
  perform set_config('lock_timeout','1500ms',true);
  perform set_config('search_path','pg_catalog',true);
  for entry in select * from (values
    ('waterbe_ops.copy_status()', '4122c54374c03a72a47dd69eab0abedd'),
    ('waterbe_ops.health()', '133834eb8df085a2c2dd180451621642'),
    ('waterbe_ops.history_tick()', '07637ab0da898fa46e9fe9ca7907d1aa'),
    ('waterbe_ops.pack_start()', 'f699affa771c5f09013a67da1bdb479a')
  ) as expected(signature, fingerprint)
  loop
    if (select md5(replace(prosrc,chr(13),'')) from pg_proc where oid=entry.signature::regprocedure)
        is distinct from entry.fingerprint then
      raise exception 'unexpected history predicate or function revision (before) in %',entry.signature;
    end if;
  end loop;
  for entry in select * from (values
    ('waterbe_ops.copy_status()', 'hot', '70 minutes'),
    ('waterbe_ops.pack_start()', 'start_at', '3 minutes')
  ) as targets(signature, cursor_name, age_limit)
  loop
    fn := entry.signature::regprocedure;
    ddl := pg_get_functiondef(fn);
    old_expr := format('exists(select from public.waterbe_operation_history where sequence>%s and received_at<now()-interval %L)',entry.cursor_name,entry.age_limit);
    -- Correlated EXISTS can start at the very first page when the planner
    -- expects an early match. Keep the cursor and index ordering inside a
    -- non-flattenable subquery. Test age outside, including out-of-order times.
    new_expr := format('exists(select from (select received_at from public.waterbe_operation_history where sequence>%s order by sequence offset 0) as wb_tail where wb_tail.received_at<now()-interval %L)',entry.cursor_name,entry.age_limit);
    if array_length(string_to_array(ddl,new_expr),1) is distinct from 2 then
      raise exception 'unexpected history predicate in %', fn;
    end if;
    execute replace(ddl,new_expr,old_expr);
  end loop;

  foreach fn in array array['waterbe_ops.history_tick()'::regprocedure,'waterbe_ops.health()'::regprocedure]
  loop
    ddl := pg_get_functiondef(fn);
    old_expr := 'select * into ctl from waterbe_ops.control where id for update;';
    new_expr := 'select waterbe_ops.copy_status() into wb_copy_state from waterbe_ops.control where id and live;'
        || chr(10) || ' ' || old_expr || chr(10)
        || ' if ctl.live and wb_copy_state is null then wb_copy_state:=waterbe_ops.copy_status(); end if;';
    ddl := replace(ddl,new_expr,old_expr);
    ddl := replace(ddl,'declare ctl waterbe_ops.control; wb_copy_state text;', 'declare ctl waterbe_ops.control;');
    execute replace(ddl,'wb_copy_state','waterbe_ops.copy_status()');
  end loop;
  for entry in select * from (values
    ('waterbe_ops.copy_status()', '5ad07e0b01f3e2b1841b0c171719e6f1'),
    ('waterbe_ops.health()', '1278ccb3021843e0e12193a7bf23e876'),
    ('waterbe_ops.history_tick()', '8dcf117a7d52eaa0d3fcad94627a9692'),
    ('waterbe_ops.pack_start()', '4c4748fc0aff19c60462d2603efbd211')
  ) as expected(signature, fingerprint)
  loop
    if (select md5(replace(prosrc,chr(13),'')) from pg_proc where oid=entry.signature::regprocedure)
        is distinct from entry.fingerprint then
      raise exception 'unexpected history predicate or function revision (after) in %',entry.signature;
    end if;
  end loop;
end $patch$;
