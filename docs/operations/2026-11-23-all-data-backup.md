# 2026-11-23 전체 백업 변경분 방식 전환

## 요청과 범위

사용자: “백업은 이제 저 방식으로 하게 시스템을 구현해”, “전부 새 방식으로”.
왕십리·마포·미아·월계의 직접 수집 journal을 유지하면서 기존 중앙 백업 전체와
누락돼 있던 MCP 작업 DB를 변경분 방식으로 통합한다.
원본/정상 백업 삭제, 요금제/권한 변경, Telegram 발신은 하지 않는다.

현재 상태: **전체 백업·Drive 독립 복원·운영 전환 완료. 새 설정의 첫 예약 실행은 11월 24일 예정이며 아직 미확인.**
문서 작성이나 릴리스 설치를 실제 복원 성공으로 간주하지 않는다.

## 확인한 원인

- 기존 네 매장 백업은 11월 20일 05:30 이후 RAM 4GiB 조건에 막혔다.
  작은 worker의 실제 프로세스 메모리와 무관하게 예약 백업이 실패했다.
- 중앙 변경 블록 백업은 receipt-state.sqlite3 복사 제한 120초에 걸렸다.
  이전 전체 성공 증거는 11월 17일이다.
- 실제 `waterbe-central` 실행기의 backup 분기는 오래된 전체 로컬 복사 명령을
  호출했다. 저장소 소스와 달랐다. 자동·수동 입구를 같은 service로 연결해야 한다.
- 기존 DB 11개에 MCP actions.db가 빠져 있었다. 이번 범위는 총 12개다.
- 확인 시 Drive는 400GiB 한도, 약 390GiB 여유였다. 이번 작업에서 요금제나
  기존 Drive 파일/휴지통을 변경하지 않았다.

## 변경 내용과 증거 위치

- 소스: `scripts/logical_backup/`, `scripts/four_store_backup/`.
- 새 중앙 상태: `/home/sdg/.local/state/waterbe-independent/all-logical-backup-v1`.
- 검증/롤백 자료: `/home/sdg/.local/state/waterbe-independent/logical-backup-validation-20261123`.
- Windows 작업 사본: `D:/codex-tmp/waterbe-all-backup-20261123`.
- 기존 Drive 기준본 manifest: `1_kv1PSvZlsXkmWpYR_xI_EHFS9dNGDgx`.
  SHA-256 `f7e0d9f31ac91bd4896f9f1cde9afe0b07eb8d13fe1adde6614f175bbf9c0afe`.

기존 기준본을 재사용하고 변경된 행·파일만 업로드한다. 로컬에는 비교용 최신 DB
한 벌과 한 DB씩 처리하는 임시 파일만 유지한다. 실패 시 완료된 개별 checkpoint와
직전 전체 성공 proof를 보존한다. 새 전체 proof는 12개와 복구 파일이 모두 검증된 뒤 게시한다.
새 기준본이 필요했던 MCP DB만 최초 한 번 압축 전체 파일을 만든다.

## 현재까지 시험

- 실제 receipt DB 약 8.37GB를 읽기 전용으로 복사: 314.069초,
  499 callback, 재시작 0회, integrity/FK 통과. 자체 시험 복사본은 검증 후 정리했다.
- 네 매장 resource guard: RAM 1GiB, 디스크 12GiB+64MiB로 조정.
  내부 subprocess guard에도 남아 있던 80GiB FLOOR를 같은 기준으로 연결했다.
  64MiB 세대 한도·cursor·anchor·업로드 해시 규칙 유지. Linux 17개 테스트 통과.
- 중앙 단위 시험 22개 통과: 변경/삭제/한글/BLOB/rowid/sequence/UNIQUE 교환, 손상,
  전송 실패·응답 유실·중간 promotion 중단·Drive만으로 복원·변경 파일 복원 검증.
- 첫 실제 검증 회차는 최적화 적용을 위해 **자체 검증 unit만** 중단했다.
  operation_id `24dfe4c96a9b40e1a1c9aed67ea5c2a0`은 실패 기록을 그대로 보존한다.
- 두 번째 실제 회차 operation_id `072bc599bae648248a2fde1559bdb374`:
  15:00~15:50 KST, DB 12개와 복구 파일 1,122개 완료.
  신규 객체 11개, 총 **56,282,653 bytes**. 중단 회차에서 이미 검증해 보존한
  history journal 12,436,467 bytes도 포함한 실제 신규 업로드 합계다.
  기존 수 GB 기준본은 재업로드하지 않았다.
- 새 manifest `16q4ut32ubC5eBllgSG5GpAwNIoP0i4yc`, SHA-256
  `8aff252f31b974797dab2e06b18ce68582b2bcbda0416d34dfac08c783bc8494`.
- 실제 receipt DB: 변경 7,542행, journal 1,079,183 bytes, snapshot 304.383초.
  원본 쓰기에 따른 복사 재시작 2회를 포함해 완료했다.
- 최초 전환 작업은 CPU 50%로 시작, 12 논리 CPU·load 약 1·가용 RAM 약 4.1GiB 확인 후
  해당 transient unit만 CPU 100%(한 코어)로 변경했다. 메모리 상한 512MiB와 swap 0 유지.
  운영 기본은 CPU 50%다. 이 변경은 다른 서비스의 CPU 설정을 바꾸지 않았다.
- 네 매장 15:50 재개는 내부 FLOOR 때문에 실패했다. operation_id
  `888bed60-3419-438d-9154-c21c34142a8e`를 보존하고, 원본/기준점 변경 없이 같은 pending을 재개했다.
- 네 매장 15:54~15:55 재개 성공. operation_id `c8a00e22-fe76-40ef-ba53-00f0e990d393`.
  manifest `1KreLU37ObXEP3Zt57pjpl0h9qoyoNkLD`, SHA-256
  `e0792fa20d34f916fb419b06621285bcdc844bdf8daf01e1f46eca89092b8a2d`.
  systemd 메모리 peak 111.2MiB, swap 0. 최신 세대는 게시/재다운로드 검증이며
  별도 현장 SQLite 재생 복원 시험과 구분한다.
- 최종 코드 릴리스: `waterbe-logical-backup-20261123-bd46e427b162`,
  `waterbe-four-backup-20261123-3e753b0c9b4e`.
  전체 첫 백업은 앞선 v2 릴리스로 실행했고, 최종 릴리스는 복구/상태/설치 및
  변경 없는 원본 생략 개선을 포함한다. 최종 코드 22개 시험으로 확인했다.
  독립 복원 릴리스 `835911f7c60c`와 최종 릴리스의 runner/rows/files/base 복원 코드는
  바이트가 같다. 마지막 변경은 상태 판정과 재설치 처리뿐이다.

## 최종 복원·운영 적용

- 15:56~16:22 KST, 새 빈 디렉터리에서 **Drive 파일만** 사용해 12개 DB와
  복구 파일 1,122개를 복원했다. 로컬 원본/비교 mirror는 복원 입력으로 사용하지 않았다.
- 모든 DB의 논리 SHA-256 일치, SQLite integrity_check 및 foreign_key_check 통과.
  기준본/전송 객체 SHA-256과 복구 파일별 SHA-256도 확인했다.
- 복원 증거: 검증 디렉터리의 `independent-restore/verification.json`,
  `independent-restore-result.json`; 운영 상태 디렉터리의 `independent-restore.json`.
- 시험 DB/캐시 21,168,297,252 bytes를 검증 후 자체 복원 디렉터리에서만 정리했다.
  원본, 기존 정상 백업, Drive 파일은 삭제하지 않았다. 증거 JSON은 남겼다.
  정리 후 가용 공간 70,720,225,280 bytes, 비교용 최신 mirror 약 15.8GB 한 벌 유지.
- 네 매장 추가 업로드 4,879,192 bytes(기록 4,877,803 + manifest 1,389).
  중앙과 합친 이번 신규 객체 크기는 **61,161,845 bytes**, 약 61MB다.
- 중앙 03:30 service를 새 불변 릴리스로 교체했고, 실제 `waterbe-central backup`
  실행기도 동일 service를 호출하게 고쳤다. 인수 있는 호출은 실행하지 않고 거절한다.
  `waterbe-backup-status`는 중앙과 네 매장 원본 증거를 함께 확인한다.
- 네 매장 05:30에 `After=waterbe-central-backup.service`를 추가했다.
  중앙 oneshot이 아직 진행 중이면 그 시작 작업이 끝난 뒤 네 매장이 실행된다.
- 16:25 KST 최종 적용. 기존 구버전 실패 플래그는 새 백업/독립 복원 검증 후
  해당 백업 unit에만 reset-failed했다. 기존 실패 로그는 보존했고 성공 실행으로 재작성하지 않았다.
- 상태 판정은 이전 성공 proof가 있어도 실제 service가 실패하면 실패로 표시한다.
  최종 점검: 중앙 fresh, 네 매장 verified_publication, 두 타이머 active.
  **첫 새 예약 실행은 미확인**: 중앙 11/24 03:30, 네 매장 11/24 05:30 KST.
- 설치 버전 검사기는 `waterbe-versions-12ae68b589de7d56`.
  두 백업 실행 파일·전체 Python 릴리스 해시 matching. 다른 구성의 기준은 유지했다.
- 앱/저울/매출 서비스 중단·재시작, DB 마이그레이션, 인증/요금제/권한 변경,
  Telegram 발신은 하지 않았다. 실행한 서비스는 백업 및 자체 검증 작업이다.

롤백: 첫 전환 전 파일은 상태 디렉터리의
`activation-rollbacks/a7c6d2e159d64e238b7791e489545a1a`, 최종 상태 판정 갱신 전 파일은
`activation-rollbacks/e7a1656124324e81bd389d36d5e3475f`에 보존했다.
각 `files.json`에서 대상과 보존본을 대조한다. 백업 실행 중 원복하지 않으며,
이전 버전 실행 시 필요한 이전 format proof도 함께 확인한다.

## 적용 순서 기록

완료한 순서: 12개 백업 완료 → Drive만으로 별도 디렉터리에 독립 복원 → 논리 SHA-256,
SQLite integrity_check/FK, 복구 파일 해시 → 기존 unit/실행기/proof 보존 →
중앙 03:30 service와 수동 입구 교체 → 상태/버전 등록.
네 매장 밀린 기록의 실재개는 중앙 백업 종료 후 독립 복원 시작 전에 완료했다.

행 기반 복원은 SQLite 페이지 배치가 다를 수 있어 원본 DB 파일의 바이트 일치를
주장하지 않는다. 논리 내용 해시와 모든 전송 객체 SHA-256을 각각 검증한다.
새 예약 첫 실행 성공은 실제 실행 전까지 미확인으로 남긴다.

## 감시 범위

실행별 operation_id와 사건은 새 상태 디렉터리의 history.jsonl에 남긴다.
중앙 공통 history 워커로의 매 회차 자동 전달은 아직 연결하지 않았다.
기존 history_worker의 DB 개수 6개 고정 검사는 현재 범위와 맞지 않는 별도 구식 경로다.
새 상태 명령은 실제 12개 coverage·실행 설정·복원 증거·자료 시각을 따로 확인한다.
백업 성공이 모든 매장의 현장 원본 수집 최신성을 뜻하지 않는다.
