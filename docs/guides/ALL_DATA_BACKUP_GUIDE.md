# 중앙 전체 변경분 백업

2026-11-23 사용자 요청: 네 매장에 한정하지 않고 문어팀·누계·매출·중앙 기록도
새 방식으로 전환한다. 실제 운영 적용 여부는 [작업 기록](../operations/2026-11-23-all-data-backup.md)을 확인한다.
이 지침의 존재나 소스 작성만으로 전환 완료를 판단하지 않는다.

2026-11-23 실제 전체 백업·Drive 독립 복원·운영 전환 완료.
중앙 03:30, 네 매장 05:30 KST이며 새 설정의 첫 예약 실행은 11월 24일 예정이다.
운영 상태는 `~/.local/bin/waterbe-backup-status`로 확인한다.
실행 설정·성공 증거·최신 자료 시각·독립 복원·예약 실행 여부를 구분한다.

## 매일 자동 복원 시험

매일 04:17 KST(UTC 전날 19:17) 수파베이스 Cron `waterbe-drive-drill`이
[검증 함수](../../supabase/functions/waterbe-guard/index.ts)에 2분 동안 한 번만 쓸 수 있는 작업을 요청한다.
서버가 완료된 baseline·history·namseon·daeyoung 최신 묶음과 다섯 매장의 최신 미러 페이지를 고른다.
[복원 코드](../../supabase/functions/waterbe-guard/restore.ts)는 Drive에서 내려받은 바이트의 SHA-256을
DB 기준값과 대조하고, 압축 해제·레코드·페이지 식별·상위 해시를 검증한다.
임시 폴더에 9종을 별도 JSONL 파일로 복원하고 다시 열어 행과 내용을 대조한 뒤 정리한다.
업무 DB나 원본 파일에 쓰지 않는다. 전체 이력 재구성, 이전 PC의 SQLite 12개, Auth·Storage 전체는 대상 밖이다.

```sql
select requested, started, finished, passed, phase, counts
from waterbe_guard.drills order by id desc limit 5;
```

실패, 8분 초과 미완료, 30시간 동안 성공 기록이 없으면 [다츠 알림함](DOT_MONITORING_GUIDE.md)에 기록한다.
실패 시 단계와 마지막 성공 시각을 확인한다. 오류 원문·인증 자료·원본 레코드를 기록하지 않는다.
관리자가 승인된 재검증을 실행할 때는 `select waterbe_guard.request_drill()`로 새 시험 한 건만 요청한다.
2026-12-18 08:55, 08:58 KST에 실제 Drive 자료로 두 번 성공했다. 두 번 모두 기준본 17건,
이력 52건, 남선 2묶음, 대영 4묶음, 매장별 한 페이지였다. 설정 중 초기 실패도 이력에 보존했다.

## 수파베이스에서 Google Drive로 보내는 백업

2026-12-17 KST 확인. 이 경로는 두 PC가 모두 꺼져 있어도 독립적으로 실행된다.
수파베이스 예약 작업 `waterbe-ops-backup`이 매분 전송할 변경을 찾는다. 운영 이력은 기준본과
증분으로 나누고, 남선·대영 매출은 적재 원본 버전이 바뀔 때 처리한다. Edge Function
`waterbe-ops-backup`은 Storage와 Drive에 보관한 파일의 SHA-256과 다운로드 결과를 검증한다.
매장별 보관 자료는 별도로 `caspi_link.archives`와 `caspi_link.mirror`를 대조한다.

[클라우드 MCP](WATERBE_MCP_GUIDE.md)의 `backup.status`를 사용한다.

- `enabled`, `last_scheduler_check`, `monitor_at`, `monitor_ok`부터 본다.
  `streams`의 기준본 마지막 번호와 이력 시작 번호를 `cutover_seq`와 비교한다.
  `history_head`에는 아직 전송 시각이 되지 않은 새 사건도 포함된다.
- 네 스트림과 다섯 매장별 건수, 이전 해시 연결 누락(`gaps`), 매출 버전 대기(`unmirrored_sales_sources`),
  매장별 전송 대기(`pending`)를 확인한다. 새 자료는 다음 전송 후 다시 본다.
  과거 시도 실패와 현재 누락을 구별한다. 파일 ID와 검증 기록은 독립 복원 시험을 대신하지 않는다.
- 이전 SQLite 12개와 코드·설정·증거 파일은 아래 기존 백업을 유지한다. 매출·이력과 매장별
  보관 자료 외에 씽크패드 전용 작업 DB나 인증 자료, 전체 Supabase를 복제하는 절차가 아니다.
  기존 백업을 종료하거나 원본을 지우려면 별도 승인과 대상별 복원 검증이 필요하다.

## 두 PC 없이 복원하기

2026-12-18 KST 독립 시험 `waterbe-cloud-stores-20261218`에서 12월 17일 03:34 KST 기준
구글 드라이브의 중앙 SQLite 12개와 복구 파일 1,163개를 새 클라우드 임시 공간에서 복원했다.
103개 객체 중 97개는 Drive 연결 도구로, 256MiB 초과 6개는 기존 인증 호스트의 Drive 다운로드로 준비했다.
새로 복원한 각 DB의 SQLite 무결성, 외래키, 논리 해시를 검증했다. 비교용 복원본은 사용 후 정리했다.
운영 서버를 복원본으로 전환하거나 인증 정보를 복사하지 않았다.

1. 별도의 승인된 Drive 계정으로 복원 시점의 manifest와 참조 파일을 내려받는다.
   큰 파일은 일반 Drive 다운로드를 쓴다. 기존 PC의 계정 파일은 필요 없다.
   무결성 기준은 신뢰된 최신 proof의 SHA-256이다. 해당 시험의 기준은
   `304917bae9214bf2076293ed62cb02cacc312e2de6c0636abeb24fbf26ea9995`이다.
2. [오프라인 복원기](../../scripts/cloud/restore_legacy.py)는 Python 3.11 이상에서 동작한다.
   root에는 원래 파일명 또는 SHA-256 이름의 객체, row-manifest-해시.json 또는 manifest를 둔다.
   `python3 scripts/cloud/restore_legacy.py ROOT SHA256 NEW_OUTPUT --verify-only`로 검증한다.
   실제 복원본이 필요하면 새 경로에서 --verify-only를 뺀다. --only DB명 또는 --only recovery도 가능하다.
   운영 경로, 기존 DB, SSH, 실행 중인 중앙 워커에 연결하지 않는다. 새 호스트에서만 실행하고 복구한 코드는 검토 전 실행하지 않는다.
3. 수파베이스의 새 백업은 별도 형식이다. [Drive 묶음 복원기](../../scripts/cloud/restore_drive.py)는
   `python3 scripts/cloud/restore_drive.py ROOT NEW_SQLITE`로 선택한 자료를 꺼내 다시 읽어 비교한다.
   ROOT의 anchors.json에는 baseline, history, namseon, daeyoung별로 완료된 waterbe_ops.packs의
   digest(sha256), content_sha, items를, 다섯 store_id별로 archives와 mirror에서 확인한
   bundle_hash(sha256), digest, seq를 기록한다. 각 키와 같은 이름으로 Drive 파일을 둔다.
   시험에서는 스트림별 한 묶음과 다섯 매장별 한 페이지를 검증했다. 전체 이력의 재구축이나 Auth·Storage 재해 복구 시험은 아니다.
4. 이전 작업 DB는 보존용이다. 새 작업의 원본은 수파베이스와 각 매장에 있다. 오래된 쓰기 큐를 재가동하지 않는다.
   두 PC가 꺼지면 기존 03:30 로컬 백업은 멈추며 수파베이스 백업과 매장 자료 전송은 계속된다.

## 범위와 원본

담당 소스는 `scripts/logical_backup/`, 실행 호스트는 ThinkPad이다.
기존 중앙 백업의 DB 11개와 추가로 확인된 MCP 작업 DB 1개가 대상이다.

| 데이터 | ThinkPad 원본 (홈 기준) |
| --- | --- |
| 중앙 이력 | `.local/state/waterbe-history/operations.db` |
| 전체 매장 누계 | `.local/state/cas-central/aggregate-central.sqlite3` |
| 저울 영수증·게시 상태·요청 결과·Bluetooth claim | `.local/state/cas-central/receipt-state.sqlite3` |
| 왕십리·마포·미아·월계·문어팀 저울 조회 보관 | `.local/state/cas-central/read-archive-{store}.sqlite3` 5개 |
| 상품 쓰기 중복 방지 | `.local/state/cas-supervisor/operations/caspi-remote-dispatch.sqlite3` |
| 문구 쓰기 중복 방지 | `.local/state/cas-supervisor/operations/caspi-text-dispatch.sqlite3` |
| 남선 매출 | `waterbe/instances/sales/namseon/namseon_sales.db` |
| MCP 요청·실행 결과 | `.local/state/waterbe-mcp/actions.db` |

기존 복구 묶음의 설정·설치 코드·작업 증거·스냅샷 파일도 변경된 파일만 저장한다.
대영 매출의 기존 Drive 원본/클라우드 자료는 해당 저장소에 그대로 유지한다.
이 목록은 Supabase 전체 DB·Auth·Storage를 새로 복제한다는 의미가 아니다.
원본 수집이 지연돼 있다면 백업 성공이 현장 저울의 최신 수신을 증명하지 않는다.

기존 네 매장 현장 직접 수집 백업은 [별도 지침](FOUR_STORE_BACKUP_GUIDE.md)을 따른다.
공유 `backup.lock`으로 두 백업을 겹쳐 실행하지 않는다.

## 새 저장 계약

- 이미 검증된 Drive 기준본을 재사용한다. 새 기준본을 매일 만들지 않는다.
- 각 DB를 읽기 전용 SQLite backup API로 일관된 임시 스냅샷으로 만든다.
  WAL에서만 읽기 트랜잭션을 고정한다. rollback journal에서는 긴 읽기 잠금을 유지하지 않는다.
- 직전 검증된 작업용 DB와 비교해 행의 추가·수정·삭제만 압축 journal에 저장한다.
  한글·NUL 문자·정수·실수·BLOB·rowid·sqlite_sequence·DDL을 보존한다.
- 복원은 기준본에 journal을 순서대로 적용한다. 삭제는 복원본에만 적용하는 사건이며
  운영 원본이나 기존 Drive 백업을 삭제하는 명령이 아니다.
- 기준본/파일/전송 객체의 SHA-256, journal 연결, 최종 논리 내용 SHA-256과
  SQLite `integrity_check`·외래키 검사를 확인한다.
  행 기반 복원은 DB 내부 페이지 배치가 달라질 수 있어 DB 파일 바이트 동일성을 주장하지 않는다.
- 로컬 별도 파일 재생과 실제 Drive 재다운로드 검증을 통과한 뒤에만 개별 checkpoint를 전진시킨다.
  대상 12개와 복구 파일이 모두 준비돼야 전체 `latest.json`을 원자적으로 게시한다.
- 기존 기준본과 정상 manifest는 보존한다. 삭제·휴지통·공유 권한 변경 API는 호출하지 않는다.
- DDL 변경·지원하지 않는 테이블·대상 DB 누락은 정상으로 덮지 않고 명시적으로 실패한다.
  새 DB/스키마는 별도 기준본 검토가 필요하다.

## 실행과 복원

실제 불변 릴리스 경로는 `systemctl --user cat waterbe-central-backup.service`에서 확인한다.
운영 적용 후 자동 03:30 예약과 `waterbe-central backup`은 같은 service를 호출한다.
최초 검증은 별도 transient unit에서 실행하며 기존 운영 서비스를 중단하지 않는다.

```sh
python3 -B <설치 릴리스>/runner.py run \
  --root /home/sdg/.local/state/waterbe-independent/all-logical-backup-v1

python3 -B <설치 릴리스>/runner.py restore \
  --root /home/sdg/.local/state/waterbe-independent/all-logical-backup-v1 \
  --proof <검증된 latest.json> --output <존재하지 않는 새 복원 디렉터리>
```

복원은 운영 DB에 덮어쓰지 않는다. Drive 객체만 내려받아 구성하고 별도
`verification.json`에 각 DB 논리 해시·테이블별 행수를 남긴다. 복구 파일은 `recovery/`에
경로 이탈·링크를 거절하고 복원한다. 복원한 서비스 자동 시작이나 인증 복원은 하지 않는다.

## 용량과 자원

- 로컬에는 비교용 최신 DB 한 벌과 한 DB씩 처리하는 임시 공간을 사용한다.
  날짜별 전체 사본을 누적하지 않는다. DB 전체 복사를 전혀 하지 않는 방식은 아니다.
- 임시 스냅샷/검증본은 해당 DB 검증 후, 다운로드 캐시는 전체 게시 후 자체 경로 안에서만 정리한다.
  원본 DB·다른 작업의 검증본·기존 백업 파일은 정리 대상이 아니다.
- 가용 메모리 최소 1GiB, 디스크 최소 12GiB 및 대상 DB 3배+8GiB의 여유를 확인한다.
  업로드 전 실제 Drive 여유에 신규 객체와 512MiB 안전 여유가 있는지 확인한다.
- 테스트/운영 unit에 메모리 상한 512MiB, swap 0, 낮은 CPU/I/O 우선순위를 적용한다.
  자원 부족이면 백업만 실패한다. 앱·저울·매출 서비스를 종료하거나 메모리를 강제로 비우지 않는다.
- SQLite backup은 4096페이지 단위로 진행한다. 복사 900초 제한에서 백업만 중단한다.
  기존 64페이지마다 디스크 검사하던 비용과 반복 복사 여부를 실제 시험으로 대조했다.

## 실패와 재개

- `stage/plan.json`은 업로드 전 고정한 변경분/부모 해시다. 완성 plan은 재사용하며
  업로드 응답 유실은 같은 이름의 Drive 파일을 조회·검증한다. 애매하면 새 파일을 만들지 않는다.
- `promotion.json`으로 로컬 DB와 checkpoint 교체 사이 중단을 복구한다.
- 이번 전체 회차가 실패해도 직전 전체 `latest.json`과 성공한 개별 DB checkpoint를 보존한다.
  새 시도는 이전 검증 지점부터 계산한다. 다른 자료의 성공을 전체 성공으로 바꾸지 않는다.
- 실행 결과는 `status.json`, 백업 사건은 `history.jsonl`, 성공 증거는 `latest.json`과
  Drive manifest/객체 ID로 연결한다. 동일 실행에 operation_id를 사용한다.
- 상태 점검은 현장 원본이나 Drive를 새로 다운로드하지 않는다. 확인 시각과 각 DB 수집 시각을 구분한다.
  타이머 활성화·수동 시험 성공·예약 실행 성공·독립 복원 검증은 각각 별도 항목이다.
- 기존 중앙 health reader용 `waterbe-central/cloud-backup/latest.json`에는 같은
  manifest ID/해시와 실제 DB 개수 12를 게시한다. 구 reader 날짜 형식만 호환한다.
  기존 history worker의 개수 6개 고정 판독은 별도 구식 경로이며 새 상태 명령을 기준으로 확인한다.
- 과거 성공 proof만으로 새 실행 실패를 숨기지 않는다. service 실패/실행 중 상태도 함께 판정한다.

## 적용과 롤백

운영 전환은 실제 대상 전체 백업과 Drive 독립 복원을 통과한 후 수행한다.
기존 서비스/drop-in/명령 실행기와 proof를 검증 디렉터리에 보존한다.
새 불변 릴리스와 해당 백업의 ExecStart만 바꾼다. 다른 운영 워커의 재시작은 하지 않는다.
원복할 때도 기존 정상 Drive 파일을 먼저 확인하며, 공간 검사 없이 전체 업로드 구버전을 실행하지 않는다.
검증본이나 pending 상태를 지워 성공으로 만드는 방식은 금지한다.
