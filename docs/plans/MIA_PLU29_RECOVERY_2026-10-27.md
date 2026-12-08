# 미아 PLU29 상품명3 긴급 복구

2026-10-27 사용자 요청: 급한 상품명 변경과 기존 실패 수습. `scale-data/` 작업.

- 대상: 미아 / mia2, 부서1 PLU29 알탕재료(알곤이 세트).
- 변경: product_name_3 `곤이:러시아산` → `명태곤이:러시아산`.
- 기존 Bluetooth 작업 ID: `61471329-a748-4a12-a4dd-6343aec167cc`.
- 16:25:58 KST 동일 ID operation_status는 CASPi 검증 영수증 `not_found`.
- 16:26:27 KST 실제 저울 read_plu succeeded/BCC valid로 변경 전 값 확인. 읽기 ID `efce7f48-0e66-48c4-8b9c-856bc622a70a`.
- 공유 관측상 두 번째 작업 `362a4c4b-5caf-4de9-b0dd-1dadec6d8ac3`는 waiting, transport/request_id 없음. 공유 관측은 폰 로컬 실행 부재의 완전한 증명이 아님.
- 중앙 상품 변경 큐 조회에서 해당 PLU의 기존 행은 성공한 과거 2건뿐. 원 작업 ID의 중앙 요청은 없었음.
- cl5200-fast-change의 기존 결정적 큐 클라이언트 `request_cl5200_change.execute`를 씽크패드에서 사용. preview 후 동일 인자로 apply. 서비스 인증은 해당 호스트 기존 전용 환경에서만 로드.
- 새 클라이언트 작업 ID를 만들지 않고 원 Bluetooth operation ID를 client_request_id로 유지. 기대값은 변경 전 상품명3만, 요청값은 상품명3만. 중앙 DB 요청 행 ID `6da71ff5-4906-4607-ae44-6633c6c94614`.
- 결과 mode=succeeded. verified_at `2026-10-27T07:28:19.876828+00:00` (16:28:19 KST).
- 게시된 앱 스냅샷 captured_at `2026-10-27T07:28:19.268+00:00`, SHA256 `df824e3df1faa1be91f35768e22180750f1439d2f74d5430f408e81ba57e5e56`.
- 검증 결과 product_name_3 `명태곤이:러시아산`. 기존 스냅샷 SHA256과 달라짐을 큐 클라이언트가 확인.
- 최종 동일 ID 원본 영수증 재조회: write_plu succeeded, ACK `W02:O01`, read_back_verified=true, untouched_fields_unchanged=true. 변경 필드 `1F` 하나. receipt_hash `6828e949f41a37dae381aa47a9b1b37916b4d4cb904a9403fc58441877213f46`. CASPi 백업 `/var/lib/caspi/write-backups/61471329-a748-4a12-a4dd-6343aec167cc.json`.

원 Bluetooth 단절 원인은 별도 조사 대상이다. 현재 복구 성공을 과거 실패 당시의 성공으로 기록하지 않는다. 폰 대기 항목을 임의 삭제하거나 성공 처리하지 않았으며 물리 휴대폰 화면 수신은 미검증. 앱 배포·워커 재시작·네트워크 설정 변경 없음.
