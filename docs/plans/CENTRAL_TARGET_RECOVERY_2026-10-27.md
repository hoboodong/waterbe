# 중앙 요청별 복구·공용 작업함 결과 연결

## 기준과 구현

사용자 승인: 실패 대상만 분리, 재연결 후 중복 없이 이어 처리, 여러 폰의 공용
작업함 상태 수렴. 기존 앱 요청/응답과 상태 값은 유지한다.
Waterbe HEAD/origin 4091c8d 일치, CAS origin 0ee77e2 기준 별도 작업본에서 구현했다.
다른 미커밋 변경은 보존했다. 이전 클라우드 재시도 수정은
[이전 기록](CENTRAL_CLOUD_RETRY_2026-10-27.md)을 따른다.

- `central_request_recovery.py`: 기존 서버 processing 요청을 매장/종류별 5분에
  한 건씩 조회한다. 최소 2분 된 요청, ID 순서로 순환한다. 정상 새 요청 우선.
  새 API `get_scale_recovery_request`는 service_role만 허용하고 임대를 변경하지 않는다.
- 복구 요청은 `_recovery_status_only` 내부 표식으로 CASPi `operation_status`만
  호출한다. 로컬 dispatch DB가 없더라도 새 쓰기를 보내지 않는다. 기존 검증된
  영수증을 받으면 기존 ACK/readback/기대값 검증과 완료 RPC로 이어간다.
- CASPi 미확정 상품/문구 요청은 대상별로 남기고 다른 작업/읽기는 계속한다.
  서버 활성 대상 unique index와 Pi의 격리를 유지한다. 구 V1 무결성 회로는 유지한다.
- 문구 영수증 미확인은 확정 실패로 바꿔 임대를 풀지 않는다. processing을 유지하고
  다음 결과 확인으로 넘긴다. 매장 순서를 순환해 첫 매장만 계속 처리하는 문제를 줄였다.
- 복구 조회/공용 투영 보정 API 실패 자체가 정상 요청을 막지 않는다. 안전한 오류 코드만
  내부 이벤트로 남기고 다음 주기에 재확인한다.

## 공용 상태

기존 `scale_shared_work`와 동일 JSON 상태(waiting/processing/applied/attention)를 사용한다.
새 검증기나 임의 현재값 일치로 성공을 만들어 내지 않는다. 기존 수파 영수증 검증기를
통과해 `caspi_operation_receipts`에 보존된 같은 작업 ID·매장·대상만 투영한다.

- 새 영수증 insert trigger가 Bluetooth/중앙 write_plu/write_text 결과를 공용 작업함에 연결.
- 검증 성공만 applied, 실패·미확정은 attention. 원본 영수증/요청은 수정하지 않는다.
- 늦게 도착한 단말 관측은 중앙 요청/검증 영수증에서 만든 공용 결과를 덮지 않는다.
- 동일 영수증 재투영은 내용과 received_at을 바꾸지 않는다.
- 5분마다 기존 공용 작업 중 영수증 연결이 빠진 최대100건 및 투영 실패20건을 보정한다.
  초단위 전체 영수증 조회나 새 실행 큐를 추가하지 않는다.
- SQL 원본: CAS `scale-data/sql/20261027_caspi_shared_work_projection.sql`.
  새 함수의 public/anon/authenticated 직접 실행 권한은 제거했다.

## 적용과 확인

1. Python 감독30/상품39/전체조회26/문구13/원격실행14/복구5 = 127개 통과.
   Linux 설치본에서도 감독30/문구13/복구5 통과.
2. 수파 BEGIN/ROLLBACK 시험: 실제 보존된 검증 영수증 투영, 늦은 폰 관측 차단,
   중복 영수증 timestamp 불변, 보정 RPC 통과. 시험 변경은 rollback했다.
3. SQL 적용 완료. 초기 직접 REST 테이블 조회는 기존 권한 때문에403이었다.
   넓은 SELECT 권한을 부여하지 않고 전용 읽기 RPC를 추가하고 r2로 교체했다.
4. 최종 실행본: `/home/sdg/.local/lib/cas-supervisor-20261027-target-recovery-r2`.
   `30-cloud-retry.conf` drop-in의 실행 경로를 교체했다. 다른 설정/매장 registry 유지.
   operations는 이전 실제 DB 위치로 symlink하여 실행 중 DB 복제를 피했다.
5. 교체 전 processing4종 모두0, circuitfalse, 5매장 인덱스 검증 통과.
   최종 관리 사건 `central-restart-d1abc48a-c77c-44c2-91f9-584b30e6a1a4`,
   2026-10-27 14:58:39 KST 활성화. 실제 중앙 인증으로 복구/보정 RPC 응답 확인.
6. 실제 공용 결과 보정16건: 마포 완료5/확인필요3, 미아 확인필요3,
   월계 완료1/확인필요4. 공용 투영 실패0, 4개 실행 큐 pending/processing0.
   확인 필요를 성공으로 덮지 않았다. 이후 실행로그 신규 오류 없음 확인.

## 한계와 후속 판단

- 폰 두 대를 직접 조작해 화면 수렴까지 검증한 것은 아니다. 서버 공용 상태·동일
  앱 계약과 실제 저장을 확인한 상태다. 오프라인 폰은 재연결/동기화 뒤 반영된다.
- CASPi에 영수증이 없거나 실행 여부가 불명확하면 자동 재쓰지 않는다. 동일 요청은
  확인 필요로 보존하며 결과 조회를 계속한다. 실제값만 보고 과거 성공을 추정하지 않는다.
- 이전에 terminal failed가 된 요청을 임의로 새 요청으로 만들지 않는다. 이번 보정은
  원본 상태의 공용 반영이며 오류 원인별 재승인/현재값 확인은 별도다.
- 물리 시험 쓰기·두 폰 단절·전체 컴퓨터 정전 시험은 수행하지 않았다. 중앙과 수파
  구현/설치 완료를 모든 장비 장애가 없다는 보장으로 확대하지 않는다.
- 원래 CAS 작업본에 이번 코드/테스트/SQL만 반영했다. 이전 파일 바이트는
  `D:/codex-tmp/cas-central-retry-20261027/canonical-before-target-recovery`에 보존.
  커밋/푸시는 아직 하지 않았다.
