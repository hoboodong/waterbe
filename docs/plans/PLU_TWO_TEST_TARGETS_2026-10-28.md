# 시험 PLU 두 개 선택 및 가격 복사·교환 기초 검증

## 사용자 위임과 대상

사용자는 시험 대상을 다시 지정하는 대신 에이전트가 안 쓸 것으로 보이는 두 개를
선택해 시험하도록 위임했다. 이 요청을 대상 선정 권한으로 적용했다.
원본 조회 없이 과거 시험 번호를 곧바로 사용하지 않았다.

| 매장 | 부서/PLU | 실제 이름 | 원래 가격 | 시험 가격 |
| --- | --- | --- | ---: | ---: |
| 미아 | 1/999999 | test-plu | 1001 | 1000 |
| 월계 | 1/9999 | test | 1000 | 1001 |

2026-10-28 현장 CASPi의 번호 읽기로 이름·번호·가격·BCC를 확인했다.
두 상품의 상품코드는0이다. MCP products.read로 각 매장 운영상품23개를 모두
조회(has_more=false), 같은 코드0의 운영상품이 없음을 확인했다.
공유 작업 조회에도 해당 번호의 작업은 없었으나, 그 자료는 폰 최신 상태의 증명이 아니다.
별도 중앙 큐 직접 조회에서 대상별 pending/processing 요청0건을 확인했다.
CASPi 대상별 quarantine0건, 기존 수정기 잠금·기대값·백업·ACK/read-back을 유지했다.

CASPi 전체 미완료 이력 검색은5초/90초 제한 안에 완료하지 못했다. 이를 미완료0건으로
기록하지 않았다. 시험은 정상 공통 큐와 기존 대상별 보류 검사로 실행했다.
운영상품 연결 검사는 미사용의 절대 증명이 아니며 모든 판매·라벨 이력을 조회한 것은 아니다.

## 실행 범위

cl5200-fast-change의 기존 request_cl5200_change.execute 공통 큐를 사용했다.
원래 두 가격을 읽기 백업하고, 한 대상씩 미리보기→기대값이 있는 적용→검증을 수행했다.
가격 하나만 선택 복사하여 두 가격이 교환된 상태를 만든 뒤, 원래 가격으로 복원한다.
시험용 새 실행 파일/서비스 설치·운영 앱 배포·PLU 생성/삭제·번호 변경은 하지 않는다.

이 시험은 기존 단일 수정 기능으로 가격 값을 복사·교환하는 **기초 실행 검증**이다.
동일 저울 내 새 쌍 대상 실행기, 원자적 교환/자동 복구, 비교 팝업, Bluetooth 폰
종단, 전체 지원 필드와 PLU 번호 변경·삭제가 검증됐다는 의미가 아니다.
쓰기 템플릿은 운영 설정에서 승인된 external_baseline으로 확인했다.
보이지 않는 모든 저장값의 복원을 보증하지 않는다.

## 작업과 증거

| 단계 | 고정 client operation ID | 중앙 요청 ID |
| --- | --- | --- |
| 미아1001→1000 | f161090f-a913-41b9-bc61-54a8ad6d8769 | e93a7d77-8c09-43dd-a496-78588ddcda06 |
| 월계1000→1001 | a93def21-f59b-4c4f-9b0c-13ac94816a21 | daed6386-acc7-4775-aa3c-5a1f731b559c |
| 미아1000→1001 복원 | b161090f-a913-41b9-bc61-54a8ad6d8769 | 828ec564-54c1-472a-8b9c-8fbb18e07e26 |
| 월계1001→1000 복원 | b93def21-f59b-4c4f-9b0c-13ac94816a21 | 9de66cc4-898c-4ce6-910b-427de92e255d |

첫 두 변경은 mode=succeeded, verified_at와 app_captured_at 및 새 스냅샷 해시를
확인했다. 미아00:14:57KST, 월계00:16:18KST 저울 검증 완료.
미아 원복은00:17:40KST 검증·앱 게시 성공. 각 중간 실제 읽기 원문 비교에서
변경된 필드는06(가격) 하나였고 필드 개수도 같았다.

CASPi 영수증은 SQLite primary operation ID로 읽기 전용 재조회해 ACK W02:O01,
read_back_verified=true,untouched_fields_unchanged=true 및 백업 파일 존재를 확인한다.
기존 /var/lib/caspi/write-backups/<operation ID>.json과 중앙 게시/영수증 이력을 재사용한다.

중앙 결과: `/home/sdg/.local/state/waterbe-central/plu-test-20261028/`.
Windows 증거: `D:/codex-tmp/plu-capabilities-20261027/`의
two-test-plu-plan-20261028.json,각 매장 *-test-target-20261028.json,
*-test-receipts-20261028.json,*-test-restored-read-20261028.json.

## 최종 확인

월계 원복도00:19:00KST 검증 및 앱 게시 성공. 변경2건+복원2건 모두 영수증
해시·ACK W02:O01·read_back_verified·untouched_fields_unchanged와 백업 존재를 확인했다.
마지막 실제 번호 읽기에서 **양쪽 반환 payload가 각 시험 전 payload와 바이트 단위로 같았다**.
미아 가격1001,월계1000으로 원복했다. 미반환 저장값까지 같다는 주장은 하지 않는다.
최종 증거 two-test-plu-final-verification-20261028.json, 중앙 결과4건을 로컬
central-test-results-20261028/에도 보관했다. 대기·검증 불명 상태를 성공으로 간주하거나
새 ID로 같은 쓰기를 재전송하지 않았다.

관련 미완료 범위: [선행 검증](PLU_TRANSFER_VALIDATION_2026-10-27.md).
