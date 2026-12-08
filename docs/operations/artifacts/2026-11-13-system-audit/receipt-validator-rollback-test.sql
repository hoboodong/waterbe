-- A verified unchanged text operation performs no write and therefore has no ACK.
-- Keep applied/legacy write checks, permissions, immutable receipts and delivery deduplication.
BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '30s';
DO $migration$
DECLARE
  definition text := pg_get_functiondef('public._store_caspi_receipt_delivery(text,jsonb,text)'::regprocedure);
  old_guard text := $old$jsonb_array_length(v_result->'acknowledgements') < 1 or$old$;
  new_guard text := $new$(case when v_result->>'mode' = 'unchanged' then
             jsonb_array_length(v_result->'acknowledgements') <> 0 or
             jsonb_typeof(v_result->'before') is distinct from 'object' or
             v_result->'before' is distinct from v_result->'after' or
             v_result#>'{after,text_type}' is distinct from v_write->'text_type' or
             v_result#>'{after,text_number}' is distinct from v_write->'text_number' or
             coalesce(v_result#>>'{after,payload_sha256}', '') !~ '^[0-9a-f]{64}$'
           else jsonb_array_length(v_result->'acknowledgements') < 1 end) or$new$;
BEGIN
  IF md5(definition) IS DISTINCT FROM '8b2549d8af47827acc808bf7b38e0992' THEN
    RAISE EXCEPTION 'receipt_validator_baseline_changed';
  END IF;
  IF (length(definition)-length(replace(definition,old_guard,'')))/length(old_guard) <> 1 THEN
    RAISE EXCEPTION 'receipt_validator_guard_not_unique';
  END IF;
  EXECUTE replace(definition,old_guard,new_guard);
END
$migration$;

DO $test$
DECLARE e jsonb := $fixture${"operation_id": "0e7e6852-00fd-48a5-ba98-3e92a1eed7f9", "caspi_store_id": "wolgye2", "command": "write_text", "route": "central_remote", "publisher": "central_worker", "receipt": {"command": "write_text", "completed_at": "2026-11-13T02:12:48.905Z", "device_id": "caspi-wolgye2-01", "operation_id": "0e7e6852-00fd-48a5-ba98-3e92a1eed7f9", "origin": "central_remote", "protocol_version": 1, "read_back_verified": true, "receipt_hash": "f13513493b9c632c7ec9f5e2004683de873075c377789f94f9534104f196fca9", "result": {"acknowledgements": [], "after": {"bcc": 109, "bcc_valid": true, "error_code": null, "exists": true, "payload_base64": "Xj0wMS4qPTAxLiQ9MC4mPUE5RkU3RUVDLkA9MjU4MC4/PTMuRD0xRS4qIMb3wOUgwd8guvG00iC17sDMILvnv+u1ySC89iA=", "payload_sha256": "18a403aad619bb4188939b50a5f4df373d789af7dedfba5b1afe47669a36d23d", "presence": "value", "text": "* 포장 중 비닐 등이 사용될 수 ", "text_number": 2, "text_type": "advertising"}, "before": {"bcc": 109, "bcc_valid": true, "error_code": null, "exists": true, "payload_base64": "Xj0wMS4qPTAxLiQ9MC4mPUE5RkU3RUVDLkA9MjU4MC4/PTMuRD0xRS4qIMb3wOUgwd8guvG00iC17sDMILvnv+u1ySC89iA=", "payload_sha256": "18a403aad619bb4188939b50a5f4df373d789af7dedfba5b1afe47669a36d23d", "presence": "value", "text": "* 포장 중 비닐 등이 사용될 수 ", "text_number": 2, "text_type": "advertising"}, "mode": "unchanged", "prior_review": "/var/lib/caspi/write-backups/0e7e6852-00fd-48a5-ba98-3e92a1eed7f9-text-prior-review.json", "read_back_verified": true, "text_number": 2, "text_type": "advertising"}, "status": "succeeded", "store_id": "wolgye2", "type": "response"}, "write_request": {"command": "write_text", "expected_content": "* 포장 중 비닐 등이 사용될 수 ", "expected_presence": "value", "operation": "upsert", "operation_id": "0e7e6852-00fd-48a5-ba98-3e92a1eed7f9", "origin": "central_remote", "requested_content": "* 포장 중 비닐 등이 사용될 수 ", "store_id": "wolgye2", "text_number": 2, "text_type": "advertising"}}$fixture$::jsonb; bad jsonb; ack jsonb; n integer:=0;
BEGIN
ack:=public._store_caspi_receipt_delivery('wolgye',e,'central_worker'); IF ack->>'stored' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'test_store_failed'; END IF;
ack:=public._store_caspi_receipt_delivery('wolgye',e,'central_worker');
bad:=jsonb_set(e,'{receipt,result,before,text}', '"different"'::jsonb); BEGIN PERFORM public._store_caspi_receipt_delivery('wolgye',bad,'central_worker'); RAISE EXCEPTION 'test_invalid_accepted'; EXCEPTION WHEN raise_exception THEN IF SQLERRM NOT IN ('unverified_caspi_text_write','unverified_caspi_text_operation') THEN RAISE; END IF; n:=n+1; END;
bad:=jsonb_set(e,'{receipt,result,mode}', '"applied"'::jsonb); BEGIN PERFORM public._store_caspi_receipt_delivery('wolgye',bad,'central_worker'); RAISE EXCEPTION 'test_invalid_accepted'; EXCEPTION WHEN raise_exception THEN IF SQLERRM NOT IN ('unverified_caspi_text_write','unverified_caspi_text_operation') THEN RAISE; END IF; n:=n+1; END;
bad:=jsonb_set(e,'{receipt,result,after,payload_sha256}', '"bad"'::jsonb); BEGIN PERFORM public._store_caspi_receipt_delivery('wolgye',bad,'central_worker'); RAISE EXCEPTION 'test_invalid_accepted'; EXCEPTION WHEN raise_exception THEN IF SQLERRM NOT IN ('unverified_caspi_text_write','unverified_caspi_text_operation') THEN RAISE; END IF; n:=n+1; END;
bad:=jsonb_set(e,'{receipt,result,after,bcc_valid}', 'false'::jsonb); BEGIN PERFORM public._store_caspi_receipt_delivery('wolgye',bad,'central_worker'); RAISE EXCEPTION 'test_invalid_accepted'; EXCEPTION WHEN raise_exception THEN IF SQLERRM NOT IN ('unverified_caspi_text_write','unverified_caspi_text_operation') THEN RAISE; END IF; n:=n+1; END;
bad:=jsonb_set(e,'{receipt,result,read_back_verified}', 'false'::jsonb); BEGIN PERFORM public._store_caspi_receipt_delivery('wolgye',bad,'central_worker'); RAISE EXCEPTION 'test_invalid_accepted'; EXCEPTION WHEN raise_exception THEN IF SQLERRM NOT IN ('unverified_caspi_text_write','unverified_caspi_text_operation') THEN RAISE; END IF; n:=n+1; END;
bad:=jsonb_set(e,'{receipt,read_back_verified}', 'false'::jsonb); BEGIN PERFORM public._store_caspi_receipt_delivery('wolgye',bad,'central_worker'); RAISE EXCEPTION 'test_invalid_accepted'; EXCEPTION WHEN raise_exception THEN IF SQLERRM NOT IN ('unverified_caspi_text_write','unverified_caspi_text_operation') THEN RAISE; END IF; n:=n+1; END;
bad:=jsonb_set(e,'{write_request,requested_content}', '"different"'::jsonb); BEGIN PERFORM public._store_caspi_receipt_delivery('wolgye',bad,'central_worker'); RAISE EXCEPTION 'test_invalid_accepted'; EXCEPTION WHEN raise_exception THEN IF SQLERRM NOT IN ('unverified_caspi_text_write','unverified_caspi_text_operation') THEN RAISE; END IF; n:=n+1; END;
bad:=jsonb_set(e,'{receipt,result,after,text_number}', '3'::jsonb); BEGIN PERFORM public._store_caspi_receipt_delivery('wolgye',bad,'central_worker'); RAISE EXCEPTION 'test_invalid_accepted'; EXCEPTION WHEN raise_exception THEN IF SQLERRM NOT IN ('unverified_caspi_text_write','unverified_caspi_text_operation') THEN RAISE; END IF; n:=n+1; END;
bad:=jsonb_set(e,'{receipt,result,before}', 'null'::jsonb); BEGIN PERFORM public._store_caspi_receipt_delivery('wolgye',bad,'central_worker'); RAISE EXCEPTION 'test_invalid_accepted'; EXCEPTION WHEN raise_exception THEN IF SQLERRM NOT IN ('unverified_caspi_text_write','unverified_caspi_text_operation') THEN RAISE; END IF; n:=n+1; END;
IF n<>9 THEN RAISE EXCEPTION 'test_count'; END IF; END $test$;
SELECT 'passed: unchanged + idempotency + 9 invalid proofs' AS test;
ROLLBACK;
