-- Publish independently verified rows without treating an unreadable text slot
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
  src := replace(src,$old$       perform public.publish_scale_text_snapshot($old$,$new$       -- Older collectors copied the requested number into the result even
       -- when the scale returned a later entry. Reject those scans in full.
       if raw->'text_identity_version' is distinct from '2'::jsonb
          or coalesce(v_proof,'') !~ '^[0-9a-f]{64}$'
          or exists(select from jsonb_array_elements(raw->'entries') with ordinality a(x,i)
             where x->'number' is distinct from to_jsonb(i)
                or coalesce(x->>'presence','') not in ('value','empty','missing','unverified')
                or (x->>'presence' in ('value','empty') and x->'response_number' is distinct from to_jsonb(i))
                or (x->>'presence'='missing' and x->>'response_number' is not null)
                or (x->>'presence'<>'unverified' and (
                     coalesce(x->>'payload_sha256','') !~ '^[0-9a-f]{64}$'
                     or jsonb_typeof(x->'bcc') is distinct from 'number')))
          then raise exception 'text_guard'; end if;
       if exists(select from jsonb_array_elements(raw->'entries') x where x->>'presence'='unverified') then
         -- A previously good value blocks replacement. Quarantine a legacy
         -- alias only with a verified different number and the same payload.
         if exists(select from jsonb_array_elements(raw->'entries') with ordinality a(x,i)
            where x->>'presence'='unverified' and (
                coalesce(x->>'receipt_hash','') !~ '^[0-9a-f]{64}$'
                or case x->>'error_code'
                  when 'text_unknown_data_e95' then
                     x - array['number','presence','error_code','receipt_hash'] <> '{}'::jsonb
                  when 'text_next_number' then
                     x - array['number','presence','error_code','receipt_hash','response_number','observed_sha256'] <> '{}'::jsonb
                     or coalesce(x->>'observed_sha256','') !~ '^[0-9a-f]{64}$'
                     or jsonb_typeof(x->'response_number') is distinct from 'number'
                     or coalesce(x->>'response_number','') !~ '^[1-9][0-9]{0,3}$'
                     or (x->>'response_number')::int not between i+1 and
                          (case when j.data->>'text_type'='ingredient' then 1000 else 99 end)
                  else true end
                or exists(select from public.scale_text_snapshots st where st.store_id=s
                     and st.text_type=j.data->>'text_type' and st.text_number=i and st.presence<>'decode_error'
                     and (x->>'error_code' is distinct from 'text_next_number'
                       or st.presence not in ('value','empty')
                       or st.payload_sha256 is distinct from x->>'observed_sha256'))))
           then raise exception 'text_guard'; end if;
         select count(*) into n from jsonb_array_elements(raw->'entries') x where x->>'presence'<>'unverified';
         if n=0 and (exists(select from jsonb_array_elements(raw->'entries') x
                            where x->>'error_code' is distinct from 'text_next_number')
                    or (select count(distinct (x->'response_number',x->'observed_sha256'))
                        from jsonb_array_elements(raw->'entries') x)<>1)
           then raise exception 'text_guard'; end if;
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
       msg:='저울이 요청한 문구를 반환하지 않은 번호는 보호했습니다.';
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

-- Old or mismatched observations must not become verified via the write
-- path either. Retain the existing uncertain-outcome / no-resend handling.
do $migration$
declare
  target regprocedure := 'caspi_link.exchange(text,text,text,jsonb)'::regprocedure;
  src text := pg_get_functiondef(target);
begin
  if (select md5(prosrc) from pg_proc where oid=target) is distinct from 'a466296e4081336068a66ce95e77ba73' then
    raise exception 'unexpected_caspi_exchange_definition';
  end if;
  src := replace(src,$old$    v_ack:=public.publish_caspi_receipt_from_central(d.store_id,v_envelope);$old$,
  $new$    if j.kind='text' and v_receipt->>'status'='succeeded' and exists(
      select from (values(v_receipt#>'{result,before}'),(v_receipt#>'{result,after}')) phase(entry)
      where entry->'text_number' is distinct from to_jsonb(t.text_number)
         or entry->>'text_type' is distinct from t.text_type
         or case when entry->>'presence'='missing' then entry->>'error_code' is distinct from '0x99'
                 else entry->'response_number' is distinct from to_jsonb(t.text_number) end
    ) then
      v_ok:=false;
      v_code:='evidence_invalid';
    else
    v_ack:=public.publish_caspi_receipt_from_central(d.store_id,v_envelope);$new$);
  src := replace(src,$old$              else 'caspi_failed' end;
    end if;$old$,$new$              else 'caspi_failed' end;
    end if;
    end if;$new$);
  if position('response_number' in src)=0 then raise exception 'text_write_guard_failed'; end if;
  execute src;
end $migration$;
