# 중앙 최소 백업·자원 보호

> **2026-11-23 전체 변경분 백업으로 전환 완료:** 현재 운영은 [전체 백업 지침](ALL_DATA_BACKUP_GUIDE.md)을 따른다. 중앙 DB 12개·복구 파일의 실제 Drive 독립 복원 후 적용했다. 아래 내용은 이전 방식과 원복 참고 기록이다. [검증·적용 기록](../operations/2026-11-23-all-data-backup.md).

> **2026-11-17 운영 전환 완료:** 현재 백업은 [변경 블록 백업 지침](CENTRAL_BLOCK_BACKUP_GUIDE.md)을 따른다. 기존 전체 기준본을 보존하고 DB 변경 블록만 업로드한다. 실제 Drive 여유 검사와 실패 시 정상 복구본 보존을 적용했다. 아래 파일 전체 업로드·휴지통 정리는 이전 v1 기록이며, 현재 v2는 Drive 삭제·휴지통 이동을 하지 않는다. [시험·적용 결과](../operations/2026-11-17-central-block-backup.md).


2026-11-10 사용자 재확인: **완성된 최신 복구본 1개만 보관하고 과거는 변경 이력으로 관리한다.**
2026-10-23 사용자 승인: 중요한 복구 자료만 컴퓨터 밖에 보관하고 중복 누적을 없앤다.
상시 업무를 중단해서 공간을 확보하지 않는다. 운영 DB·미확정 작업 원본을 삭제하지 않는다.

## 단일 담당과 보관 위치

- 담당: `scripts/central_cloud_backup.py`, 씽크패드 `waterbe-central-backup.service/timer`.
- 비공개 Drive: [워터비 / 중앙 복구 백업](https://drive.google.com/drive/folders/1qN3Ln3LbN033yj8pPRr7otm9mres_FOI).
- Supabase에 백업 DB를 반복 업로드하지 않는다. 기존 운영 동기화와 별개다.
- 코드·지침 원본은 Git이며, 실제 설치 Python 릴리스·연결 설정·systemd 단위도 복구 묶음에 담는다.
- 기본 DB 6개: 운영 이력, 누계, CASPi 수신·게시 상태, 상품 dispatch, 문구 dispatch, 남선 매출.
  2026-11-04부터 중앙으로 이관한 매장별 읽기 원본 DB 5개도 포함되어 현재 총11개다.
  미전송·미확정·중복 억제 상태를 잃지 않도록 DB 내용을 임의로 잘라내지 않는다.
- 사진 원본·빌드 산출물·패키지 캐시·가상환경·SSH 키·env 인증은 백업 대상이 아니다.
  인증은 별도 복구가 필요하므로 완전 무인 재해 복구 완료라고 하지 않는다.

## 중복·자원 제한

2026-10-27: 자동 상품·성분·광고 조회의 중앙 이력은 최초 상태와 실제 변경만
보존한다. 반복 조회는 최근 커서만 갱신한다. 실패·미확정·격리 및 누계 원본은
별도 보존한다. 과거 대용량 기록 정리 완료를 의미하지 않는다.
[적용 기록](../plans/RECEIPT_CHANGE_HISTORY_2026-10-27.md).

- 하루 한 번 03:30 **호스트 시간**. 씽크패드는 현재 KST이며 실제 timer를 확인한다.
- 파일별 압축 SHA256을 이름으로 사용한다. 동일 내용은 재업로드하지 않는다.
- `latest.json`이 가리키는 검증된 복구 목록 **하나**만 유지한다. 날짜별 완성본을 쌓지 않는다.
  새 복구본 생성 중에만 직전 검증본과 작성 중 파일이 일시적으로 함께 존재한다.
- 새 목록 검증 후 이전 목록과 참조 없는 파일을 Drive 휴지통으로 보낸다.
  시작 시 및 실패 시에도 마지막 검증 목록의 SHA256·필수 항목·참조 파일 존재/부모/크기를
  확인한 뒤 그 목록에 속하지 않는 관리 대상 백업만 정리한다. 실패한 부분 업로드가 누적되지 않게 한다.
  새 목록이 손상됐거나 참조 파일이 없으면 정리를 하지 않는다. 이름이 비슷한 수동 파일은 건드리지 않는다.
  휴지통은 복구 가능하지만 Google 저장 공간 반환에는 영구 삭제가 필요할 수 있다.
  이 프로그램은 영구 삭제하지 않으며 클라우드 용량 부족도 백업 실패로 남긴다.
- 업무 변경 이력은 기존 운영 이력 DB에 보존한다. 백업 시작·성공·실패·정리 내역은
  `cloud-backup/history.jsonl`에 작은 기록으로 남기고 최신 복구 묶음에도 포함한다.
  이 설정은 운영 DB·미확정 작업·중앙으로 이관한 증거의 임의 삭제 승인이 아니다.
- 로컬에는 한 DB씩 임시 스냅샷·압축 파일을 만들고 완료 시 제거한다.
  중단된 `cloud-backup/stage-*`는 다음 실행의 배타 잠금 안에서만 정리한다.
- 시작 여유 공간 최소 12GiB 또는 해당 DB 크기의 2배, 복사 중 8GiB 미만이면 백업만 실패한다.
- systemd: MemoryHigh 256MiB, MemoryMax 512MiB, swap 사용 금지,
  CPUQuota 25%(한 코어 기준), Nice 15, idle I/O, 최대 실행 2시간.
  2026-11-10: 대상 DB 증가로 30분 제한에 걸려 11월5일 이후 완성본을 만들지 못했던 문제를 보완했다.
  메모리·CPU·디스크 여유 제한은 유지하며 종료 신호 시 부분 업로드 정리를 시도한다.
  한도 초과로 백업이 실패해도 중앙 수집·저울 작업은 종료하지 않는다.
- 이력 워커는 `WATERBE_BACKUP_OWNER=cloud`에서 외부 백업 증거만 확인하고
  별도 일별 DB 복사본을 만들지 않는다. 36시간 지난 증거는 정상으로 취급하지 않는다.

## 검증·점검

1. SQLite 온라인 일관 스냅샷과 `integrity_check`.
2. 압축 해제 바이트 SHA256과 원본 스냅샷 대조.
3. Drive 부모·이름·크기·MD5 확인, 실제 다운로드 SHA256 확인.
4. 복구 목록도 업로드·다운로드 검증한 후 `cloud-backup/latest.json` 원자적 갱신.
5. `waterbe-central-health`가 백업 실행 실패와 36시간 초과를 기존 공통 이력·알림 경로로 관찰.
6. 분당 자원 점검: 디스크 여유 15GiB, MemAvailable 768MiB 미만은
   `central_resources` 장애 관찰. 기존 알림 지연·중복 억제를 따르며 새 Telegram 봇은 만들지 않는다.

확인 명령은 씽크패드에서:

```text
systemctl --user show waterbe-central-backup.service -p ExecMainStatus -p MemoryPeak
systemctl --user list-timers waterbe-central-backup.timer
cat ~/.local/state/waterbe-central/cloud-backup/latest.json
cat ~/.local/state/waterbe-central/resource-status.json
```

서비스 정상만으로 개별 업무 성공을 뜻하지 않는다. 전원·SSD 고장·OS 정지·
다른 프로그램의 무제한 사용까지 이 제한이 방지하지는 못한다.

## 복원과 구 백업 정리

Drive의 검증된 `manifest-*.json`을 내려받고 각 `files`의 ID로 파일을 받는다.
압축 SHA256 확인 후 DB gzip을 풀어 `restored_sha256`과 SQLite integrity를 확인한다.
`recovery.tar.gz`는 격리된 폴더에 경로 검사를 거쳐 풀고 서비스는 자동 시작하지 않는다.
정식 전환은 [재해 복구 계약](../plans/CENTRAL_DISASTER_RECOVERY.md)을 따른다.

`prune_legacy_central_backups.py --approved`는 별도 사용자 승인 아래 일회성으로만 쓴다.
최신 외부 복구 목록과 대상 파일 존재를 재검증한 뒤 정확히
`~/.local/state/waterbe-central/backups/<timestamp>` 아래의 구 복사본만 제거한다.
심볼릭 링크·예상 밖 경로는 거절하고 삭제 대상/바이트를 별도 JSON에 남긴다.
원본 운영 DB와 수집 이력은 정리 대상이 아니다.

## 적용·검증 기록 — 2026-10-23 18:00 KST

- 최초 외부 백업: `manifest-20261023T084904Z.json`, Drive ID
  `1YEBC89VXDrGRb1EROJAyRbegZGU-8_TO`. DB 6개와 복구 묶음 총 578,162,102바이트.
  17:59:50 완료, 각 파일 실제 재다운로드 해시 검증 통과.
- 일회성 구 백업 정리: 중앙 timestamp 79개와 이력 일별 복사본 포함 총 98개 폴더,
  106,585,570,580바이트 제거. 원본 DB는 제거하지 않았다.
  로컬 시점별 복사본은 삭제됐으며 외부에는 이번 최신 복구 시점이 보존된다.
- 디스크 여유 약 36GiB에서 142GiB로 증가. 최초 검증 메모리 피크 256.9MiB,
  swap 사용 0. 최초 대용량 검증 후 CPU 한도 25%로 복원했다.
- 로컬 cloud-backup은 잠금·성공 증거·정리 감사 기록 약 16KiB만 남았다.
- history 실행본은 `waterbe-history-cloud-backup-20261023`, health 실행본은
  `waterbe-health-resources-20261023`, backup 실행본은 `waterbe-backup-20261023`.
  버전 관리 기준에 승인된 파일 해시와 릴리스 트리를 연결한다.
- Linux 회귀 테스트 4개, 이력 워커 cloud-owner의 최신/오래된 증거 판정 시험 통과.
  당시에는 최근 두 시점 유지·휴지통 정리를 적용했으나, 2026-11-10부터 위 최신 한 시점 기준으로 변경했다.
- 원본 수신·누계·운영 DB의 장기 보존/증가량 문제는 별도 데이터 수명주기다.
  이번 작업을 원본 기록 자동 삭제 승인으로 확장하지 않았다.
