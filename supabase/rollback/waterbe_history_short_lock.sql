-- Guarded rollback to the version with the indexed tail probe.
do $patch$
declare
  fn regprocedure := 'waterbe_ops.history_tick()'::regprocedure;
  ddl text := pg_get_functiondef(fn);
  src text;
begin
  perform set_config('lock_timeout','1500ms',true);
  perform set_config('search_path','pg_catalog',true);
  select md5(replace(prosrc,chr(13),'')) into src from pg_proc where oid=fn;
  if src is distinct from 'd2b7eb19232156af13c38095e16f55af' then
    raise exception 'unexpected history worker revision';
  end if;
  ddl := replace(ddl,$new$if not pg_try_advisory_xact_lock(hashtextextended('waterbe_ops.history_tick.v2',0)) then return; end if;
 select waterbe_ops.copy_status() into wb_copy_state$new$,'select waterbe_ops.copy_status() into wb_copy_state');
  ddl := replace(ddl,'select * into strict ctl from waterbe_ops.control where id;', 'select * into ctl from waterbe_ops.control where id for update;');
  ddl := replace(ddl, 'if not ctl.live then update waterbe_ops.control set last_check=ts where id and not live; return; end if;', 'if not ctl.live then return;end if;');
  ddl := replace(ddl,chr(10)||' '||chr(10)||' if not ctl.live then return;end if;',
    chr(10)||' update waterbe_ops.control set last_check=ts;'||chr(10)||' if not ctl.live then return;end if;');
  ddl := replace(ddl,$new$perform public.set_waterbe_history_status(report);
 update waterbe_ops.control set last_check=ts where id and live;
 if not found then raise exception 'history mode changed' using errcode='40001'; end if;$new$, 'perform public.set_waterbe_history_status(report);');
  execute ddl;
  select md5(replace(prosrc,chr(13),'')) into src from pg_proc where oid=fn;
  if src is distinct from '07637ab0da898fa46e9fe9ca7907d1aa' then raise exception 'unexpected rollback revision %',src; end if;
end $patch$;
