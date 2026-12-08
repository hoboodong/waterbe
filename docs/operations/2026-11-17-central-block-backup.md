# 중앙 변경 블록 백업 전환 — 검증·운영 적용 완료

## 요청과 범위

- 2026-11-17 사용자 승인: 기존 정상 복구본·운영 데이터를 보존하면서 변경 블록만 저장, 업로드 전 여유공간 검사, 실패 시 정상 복구본 보존. 실제 DB 독립 복원·SHA-256·SQLite integrity·손상/중단 시험 및 롤백 준비 후 적용.
- Drive 영구 삭제, 권한·요금제 변경, 앱·저울·매출 서비스 중단은 금지. dot 시제품은 인수/검증 완료로 간주하지 않고 독립 구현했다.
- Windows 작업본 `D:/codex-tmp/waterbe-block-backup-20261117`, 분기 `fix/central-block-backup-20261117`, 기준 `7603504`. 다른 작업본의 미커밋 변경은 보존한다.
- 씽크패드 Git은 로컬 `ac836fc`, fetch 후 origin/main `7603504`이고 미커밋 변경이 있어 갱신하지 않았다. 실제 설치본을 기준으로 조사했다.

## 착수 시 확인

- 기존 실행본: `/home/sdg/.local/lib/waterbe-backup-single-20261110-1b5027aaffe54880/central_cloud_backup.py` (SHA-256 `1b5027aaffe548809f97960ac6182be36c74e86c84e4188d88fdc75011046079`). 03:30 KST 시작, 04:16:04 종료0.
- 최신 완전 백업: `manifest-20261116T183006Z.json`, ID `15lpNe9QN3ic8we7j1mddIDEAsMB34kXw`, DB11개·복구 묶음 5,144,293,732바이트. SHA-256 `a23a6060e2140aea334609f207fc02f2c21e39b4c3a0690c6a61bc670b89fca2`.
- Drive about 실제값: 한도16,106,127,360 / 사용15,022,785,564 / 여유1,083,341,796 / 휴지통5,518,505,082바이트. Gmail 등을 포함한 전체 사용량으로 여유를 계산한다. 휴지통 파일도 임의 삭제하지 않는다.
- 씽크패드 디스크 여유 약122GiB, MemAvailable 약4.2GiB. 시작 전부터 `caspi-receipt-sync.service` 실패가 관찰됐으며 이 백업 작업에서 변경하지 않는다.

## v2 저장 계약

- `central_block_backup.py`: 64KiB 블록. 기존 v1 gzip DB를 불변 기준본으로 재사용한다. 매번 SQLite 온라인 스냅샷과 직전 복원본을 비교하여 달라진 블록만 gzip pack에 기록한다. 파일 증가/축소·끝 블록 길이도 기록한다.
- 최신 manifest는 DB별 기준본, 현재 유효한 블록→pack 대응표, 필요한 pack의 ID·크기·SHA-256, 완성 DB 크기·SHA-256을 담는다. 과거 manifest를 순차 적용하는 체인이 아니다. 참조 없는 pack은 최신 대응표에서 제외하지만 이번 승인에서는 Drive 파일을 삭제하거나 휴지통으로 보내지 않는다.
- 외부 인증·전체 운영 데이터 삭제/정리 없음. `central_backup_legacy_v1.py`는 위 설치본의 검증된 snapshot 주변 기능·Drive 업로드 검증·복구 묶음 기능을 재사용하기 위한 고정 의존성이다. v1의 `run/prune_to_latest`는 호출하지 않는다.
- Drive quota 실패/미확인은 업로드 금지. 전체 예상 신규 업로드와 manifest 여유16MiB, 계정 여유512MiB를 확보해야 한다. 개별 업로드 직전에도 다시 검사한다. 다른 앱의 동시 사용까지 예약할 수 없으므로 API quota 실패도 안전 종료한다.
- 업로드 전 모든 DB를 별도 파일로 재구성하여 전체 SHA-256와 `PRAGMA integrity_check`를 확인한다. 업로드/MD5/다운로드 SHA 확인 후 클라우드 파일로 다시 복원하고 manifest 검증을 끝낸 뒤에만 로컬 `latest.json`을 fsync+원자 교체한다.
- 기존 `backup.lock`을 사용한다. 실패 시 기존 latest와 이전 전체 복구본을 유지한다. 원본/pack 해시가 다르거나 DB 목록이 변경되면 검토를 요구한다. 재시도는 같은 내용 이름의 업로드를 검증해 재사용한다.
- 정기 `auto`는 `cloud-backup/block-work` 한 자리만 사용한다. 업로드 전 중단된 로컬 스냅샷은 재생성, 완성 plan은 재개, proof 교체 직후 중단은 커밋된 manifest 해시로 구별한다. 성공 시 자체 임시 DB만 제거한다. 실행 원본과 Drive 파일에는 삭제 API를 호출하지 않는다.

## 시험·복원 입구

- 시험 root: `/home/sdg/.local/state/waterbe-central/block-backup-validation-20261117`.
- 최초 `trial/restored`에서 검증한 DB는 `independent-restored/`로 이동했다. 최종 게시 성공 후 자체 임시 DB만 정리했고, 현재 이곳에는 `verification.json`에 DB별 크기·SHA-256·검사 결과를 보존한다.
- 클라우드 객체로 재구성한 경로는 `~/.local/state/waterbe-central/cloud-backup/block-work/cloud-verified`였다. 정기 auto의 성공 후 정리 동작을 실제로 통과했다.
- `python3 <release>/central_block_backup.py restore --proof <verified-proof.json> --work <새 디렉터리>`로 독립 복원한다. 기존 파일/디렉터리 덮어쓰기는 거절한다. 운영 워커를 실행하지 않는다. recovery.tar.gz는 경로 검토 후 별도 복원하며 인증은 별도 제공해야 한다.
- 동일 호스트 별도 디렉터리 복원 시험이며 별도 하드웨어에서 업무 가동까지 검증한 것은 아니다.
- 실제 완료 증거는 아래 최종 결과와 `completed-backup-evidence.json`을 따른다.

## 적용·롤백 조건

- 기존 백업 서비스가 실행 중이면 교체하지 않는다. 검증된 불변 릴리스와 새 ExecStart drop-in 하나만 추가하고, 기존 자원 제한(CPU25%, MemoryHigh256MiB/Max512MiB, swap0, idle I/O,2시간)·03:30 timer를 유지한다. 다른 서비스 재시작 없음.
- 이전 latest proof, unit/drop-in 내용과 해시, 새 릴리스 해시를 시험 root의 rollback 자료에 보존한다. `legacy-full-proof.json`은 첫 v2 커밋 시 기존 전체 복구본의 proof를 보존한다.
- 롤백은 새 백업이 실행 중이 아님을 확인하고 이전 manifest 및 참조 객체를 검증한 뒤 latest를 이전 proof로 원자 교체하고 새 drop-in만 제거하는 방식이다. 기존 전체 백업 파일은 보존된다.
- 단, 여유1GB에서 구형 전체 업로드를 다시 예약하면 재발한다. 구형 실행 복귀 전 전체 업로드 필요량+여유 검사를 반드시 추가하거나 용량 문제를 먼저 해결한다. 실패했다고 무조건 구형 전체 업로드를 자동 재실행하지 않는다.
- 기존 이력 워커에는 `verified_databases == 6` 고정 검사가 남아 있다. 현재 기존 정상 백업도11개라 맞지 않는 선행 문제이며, 실제 백업 실패와 구분한다. 이 작업에서 성공 증거를6개로 위조하거나 이력 워커를 중단하지 않는다.

## 실제 시험 결과와 전환 착수

- Linux 자동 시험20개 통과. 증거 `unit-test-result.json`. 변경/무변경/증가/축소/복귀, 손상·잘린 pack·누락 블록, 원본 해시 불일치, 기존 출력 보호, quota 미확인·부족 시 업로드0, 업로드 중단 후 객체 재사용, proof 교체 중단, 임시 복원 파일 정리, WAL·rollback-journal 동시 쓰기를 포함한다.
- 실제 history DB의 pack 손상, SIGTERM 및 SIGKILL 복원 중단 시험 통과. 이전 정상 proof 불변, 미완성 출력이 정상 DB로 게시되지 않음. `faults/result.json`, `faults-hard-stop/result.json`.
- 10:08:16~11:09 KST 전후, 기존 Drive 기준본으로 실제 DB11개(15,501,082,624바이트)를 별도 파일에 복원했다. 온라인 스냅샷과 각각 전체 SHA-256가 같으며 전부 `integrity_check=ok`. `prepare-evidence.json`, `prepare-journal.txt`.
- 큰 receipt DB 8,363,810,816바이트 중 새 pack은317,349바이트. 전체 DB 새 pack 합계76,529,413바이트. dispatch/text-dispatch/남선/문어팀의 무변경 DB4개는 추가 업로드0.
- 실제 파일 헤더에서 history·aggregate만 WAL, 나머지는 rollback-journal임을 확인했다. 최종 코드는 WAL만 읽기 시점을 고정하고 다른 DB는64페이지씩 backup step을 수행하여 단계 사이 운영 쓰기를 허용한다. 스냅샷 전체120초 제한은 유지한다. 운영 DB journal 설정은 변경하지 않았다.
- 변경한 최종 코드의 실제 미아 읽기 DB 스냅샷 시험: 11:09:59 종료0, 1,074,487,296바이트,49.487초, SHA-256 `de8a0e11463259602517388f4612dac064b4f14a5e627b2b1c552ee4c44a601a`, integrity ok. `final-snapshot-test/result.json`.
- 소스 커밋 `233349a`(이전 구현819e625, 임시 파일 재시도 보완9e260dc). 최종 불변 릴리스 `/home/sdg/.local/lib/waterbe-backup-block-20261117-b248b9a7f66673d5`, 진입 파일 SHA-256 `b248b9a7f66673d5cb3e06a000c1fe78fba047c238a1aa894900f7e4d0da036e`, 고정 의존성 SHA는 위1b5027…와 동일하다.
- 11:11:26 KST 기존 백업 service에 `zzzzzz-block-backup.conf`를 추가하고 최종 `auto --work .../cloud-backup/block-work` 실행을 시작했다. 이전 unit과 proof는 `rollback-ready.json`에 보존했다. CPU25%, MemoryHigh256MiB/Max512MiB/swap0,2시간,03:30 timer 유지. 다른 운영 서비스 중단/재시작 없음.
- 최초 검증 파일은 `independent-restored/`로 이동하여 게시 작업과 분리했다. 게시용 작업 공간만 고정 `cloud-backup/block-work`로 옮겼다. 최종 auto 설정을 첫 recovery.tar.gz에도 포함했다.
- 실제 클라우드 검증이 끝나기 전에는 이전 v1 latest를 유지한다. 첫 실제 완료 증거와 임시 파일 정리 결과는 아래에 기록한다.

## 최종 결과 — 2026-11-17 11:35 KST

- 실제 운영 service: **11:11:26 시작 → 11:31:25 종료0**. 새 업로드를 다운로드 검증한 뒤 Drive 기준본·변경 pack으로 DB11개를 다시 독립 복원, 모든 SHA-256와 SQLite integrity 검사를 통과한 후에만 v2 latest로 교체했다.
- 실제 신규 업로드 **85,919,053바이트**: DB 변경 pack76,529,413 + 복구 설정 묶음9,375,693 + manifest13,947. 기존 약5.14GB 전체 DB 파일을 다시 올리지 않았다.
- 새 manifest: `1_kv1PSvZlsXkmWpYR_xI_EHFS9dNGDgx`, SHA-256 `f7e0d9f31ac91bd4896f9f1cde9afe0b07eb8d13fe1adde6614f175bbf9c0afe`, 생성 기준시각 `20261117T010822Z`(검증 종료시각과 구분). 참조 객체 합계5,220,874,298바이트는 기존 기준본을 포함한 복구 세트이며 이번 업로드 크기가 아니다.
- Drive 실제 quota: 사용15,108,704,617 / 한도16,106,127,360 / 여유997,422,743바이트. 사용량 증가는 신규 업로드와 정확히 같았다. 휴지통5,518,505,082바이트는 변함없다. 기존 전체 manifest 및 DB11개·복구 묶음의 존재/부모/이름/크기를 재확인하고 이전 복구 묶음도 다시 다운로드·SHA 검증했다. 영구 삭제·휴지통 이동0.
- 서비스 자원: 메모리 최고269,484,032바이트(약257MiB), swap 최고0, CPU시간225.48초. 기존 자원 제한·2시간 상한·03:30 KST 예약 유지.
- 작업 공간 `cloud-backup/block-work`는 정상 종료 시 자동 제거됐다. 별도 복원·최종 스냅샷·손상/중단 시험으로 만든 자체 임시 파일 **16,597,398,130바이트**도 검사 증거 저장 후 정리했다. 운영 DB나 기존 백업을 삭제한 것이 아니다. 남은 검증 디렉터리는 약1.1MB, 확인 시 로컬 여유130,936,811,520바이트였다.
- 버전 점검 입구를 기존 설치기로 갱신했다. `/home/sdg/.local/lib/waterbe-versions-d851e4cc0eda5daf`, 검토한 backup component만 변경하고 실제 진입 파일·릴리스 트리 일치를 확인했다. 기존 launcher 권한700 유지, 다른 운영 워커 재시작0. `version-registration.json`.
- 기존 중앙 작업본 `config/program_versions.json`에는 작업 전부터 JSON 파싱 오류가 있었다. 이를 임의 덮어쓰지 않고 실제 설치된 유효한 버전 기준에서 백업 항목만 갱신했다. 이 한계와 기존 history의 DB6개 고정 판정은 별도 문제이며 백업 완료와 구별한다.
- 공통 사건 ID `central-block-backup-20261117`; 기존 `cloud-backup/history.jsonl`의 activation/deployed 기록과 정상 manifest ID로 연결했다. 인증·요금제·운영 데이터·앱/저울/매출 서비스는 변경하지 않았다.

## 증거 위치

씽크패드 `/home/sdg/.local/state/waterbe-central/block-backup-validation-20261117/`:

- `completed-backup-evidence.json`, `verified-cloud-manifest.json`, `publication-journal.txt`: 실제 새 복구본과 운영 service 결과.
- `prepare-evidence.json`, `independent-restored/verification.json`: 실제 DB별 SHA·크기·무결성.
- `unit-test-result.json`, `faults/result.json`, `faults-hard-stop/result.json`, `final-snapshot-test/result.json`: 자동/실제 손상·중단·최종 스냅샷 시험.
- `rollback-ready.json`, `deployment-preflight.json`, `version-registration.json`: 이전 설정·proof와 새 실행본, 버전 등록.
- `temporary-cleanup.json`: 이번 작업에서 생성한 임시 파일의 정확한 정리 목록. Drive·운영 데이터 삭제0.

현재 Drive 사용량 자체를 줄인 작업은 아니다. 다른 자료나 실제 변경 데이터로 남은 공간이 부족해지면 새 백업만 실패로 기록하고 마지막 정상 복구본을 유지한다. 과거 휴지통·미참조 pack의 공간 회수는 별도 승인 범위다.
