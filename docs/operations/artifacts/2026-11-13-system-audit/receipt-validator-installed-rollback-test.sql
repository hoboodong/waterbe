BEGIN;
SET LOCAL statement_timeout='30s';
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

bad:=jsonb_set(e,'{operation_id}',to_jsonb(gen_random_uuid()::text));
bad:=jsonb_set(bad,'{receipt,operation_id}',bad->'operation_id');
bad:=jsonb_set(bad,'{write_request,operation_id}',bad->'operation_id');
bad:=jsonb_set(bad,'{receipt,result,mode}','"applied"'::jsonb);
bad:=jsonb_set(bad,'{receipt,result,acknowledgements}','["W20:O01"]'::jsonb);
ack:=public._store_caspi_receipt_delivery('wolgye',bad,'central_worker');
IF ack->>'stored' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'legacy_applied_rejected'; END IF;
bad:=jsonb_set(bad,'{operation_id}',to_jsonb(gen_random_uuid()::text));
bad:=jsonb_set(bad,'{receipt,operation_id}',bad->'operation_id');
bad:=jsonb_set(bad,'{write_request,operation_id}',bad->'operation_id');
bad:=bad #- '{receipt,result,mode}';
ack:=public._store_caspi_receipt_delivery('wolgye',bad,'central_worker');
IF ack->>'stored' IS DISTINCT FROM 'true' THEN RAISE EXCEPTION 'legacy_without_mode_rejected'; END IF;

IF n<>9 THEN RAISE EXCEPTION 'test_count'; END IF; END $test$;
SELECT 'passed: unchanged + idempotency + 9 invalid proofs + 2 legacy formats' AS test;
ROLLBACK;
