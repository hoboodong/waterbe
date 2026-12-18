-- Publish independently verified rows without treating an unreadable ingredient
-- as absent. Keep the original lease, device, time, publication and replay checks.
do $migration$
declare
  target regprocedure := 'caspi_link.finish_read(text,text,jsonb)'::regprocedure;
  src text := pg_get_functiondef(target);
begin
  if (select md5(prosrc) from pg_proc where oid=target) is distinct from 'f8d9d1bee1c817c428fe703bda498eda' then
    raise exception 'unexpected_caspi_finish_read_definition';
  end if;
  src := replace(src,$old$     if j.kind='text' then
       if raw->>'text_type'$old$,$new$     if j.kind='text' then
       perform pg_advisory_xact_lock(hashtextextended('seacode-scale-text-snapshot:'||s||':'||(j.data->>'text_type'),0));
       if raw->>'text_type'$new$);
  src := replace(src,$old$       perform public.publish_scale_text_snapshot($old$,$new$       if exists(select from jsonb_array_elements(raw->'entries') x where x->>'presence'='unverified') then
         -- Only a complete, ordered scan with real successful reads qualifies.
         -- Never erase an earlier verified observation or represent it as fresh.
         if j.data->>'text_type' is distinct from 'ingredient'
           or coalesce(v_proof,'') !~ '^[0-9a-f]{64}$'
           or exists(select from jsonb_array_elements(raw->'entries') with ordinality a(x,i)
             where x->'number' is distinct from to_jsonb(i)
                or coalesce(x->>'presence','') not in ('value','empty','missing','unverified')
                or (x->>'presence'='unverified' and (
                     x->>'error_code' is distinct from 'text_absence_not_verified'
                     or coalesce(x->>'receipt_hash','') !~ '^[0-9a-f]{64}$'
                     or x - array['number','presence','error_code','receipt_hash'] <> '{}'::jsonb
                     or exists(select from public.scale_text_snapshots st where st.store_id=s
                       and st.text_type='ingredient' and st.text_number=i and st.presence<>'decode_error')))
                or (x->>'presence'<>'unverified' and (
                     coalesce(x->>'payload_sha256','') !~ '^[0-9a-f]{64}$'
                     or jsonb_typeof(x->'bcc') is distinct from 'number')))
           then raise exception 'text_guard'; end if;
         select count(*) into n from jsonb_array_elements(raw->'entries') x where x->>'presence'<>'unverified';
         if n=0 then raise exception 'text_guard'; end if;
         -- On a protected decode_error row the non-null digest identifies the
         -- error receipt, and zero is the no-BCC sentinel. Neither is write evidence.
         raw := jsonb_set(raw,'{entries}',(
           select jsonb_agg(case when x->>'presence'='unverified' then
             jsonb_build_object('number',i,'presence','decode_error','content',null,
                                'payload_sha256',x->>'receipt_hash','bcc',0)
             else x end order by i)
           from jsonb_array_elements(raw->'entries') with ordinality a(x,i)));
       end if;
       perform public.publish_scale_text_snapshot($new$);
  src := replace(src,$old$     ok:=true;
   end if;$old$,$new$     if j.kind='text' and n is not null then
       ok:=false;
       err:='text_slot_unverified';
       msg:='일부 성분 문구를 읽지 못했습니다. 확인한 번호만 갱신했습니다.';
     else
       ok:=true;
     end if;
   end if;$new$);
  src := replace(src,$old$complete_scale_text_refresh_request(j.op,j.token,ok,err,case when not ok then msg end,not ok);$old$,
                     $new$complete_scale_text_refresh_request(j.op,j.token,ok,err,case when not ok then msg end,not ok and err<>'text_slot_unverified');$new$);
  if position('text_slot_unverified' in src)=0 or position('with ordinality' in src)=0 then
    raise exception 'partial_read_patch_failed';
  end if;
  execute src;
end $migration$;
