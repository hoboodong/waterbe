# 네 매장 저울 기록 변경분 백업

> **2026-11-23 업데이트:** 중앙 전체 자료는 [전체 백업 지침](ALL_DATA_BACKUP_GUIDE.md)으로 전환했다. 이 네 매장 직접 백업은 유지하며, 실제 재개·Drive 재다운로드 검증을 마쳤다. 자원 기준은 아래 최신 기준을 적용한다. [작업 기록](../operations/2026-11-23-all-data-backup.md).

2026-11-19 사용자 요청으로 기존에 검증·설치된 네 매장 변경분 백업을 정식 관리한다.
대상은 왕십리·마포·미아·월계 CASPi의 작업/조회 영수증과 Bluetooth 쓰기 claim이다.
저울의 모든 설정이나 중앙 전체 DB를 복원하는 백업으로 확대 해석하지 않는다.

## 담당과 실행

- 소스: `scripts/four_store_backup/`. 기존 검증된 핵심 파일은 바이트 그대로 편입했다.
- 씽크패드: `waterbe-four-store-backup.service` / `.timer`, 매일 05:30 Asia/Seoul.
- 서비스 실행본은 `/home/sdg/.local/lib/waterbe-four-backup-managed-*` 불변 릴리스다.
  정확한 현재 경로는 `systemctl --user cat waterbe-four-store-backup.service`로 확인한다.
- 상태: `/home/sdg/.local/state/waterbe-independent/four-backup-operational-v1/`.
- 원본: 네 라즈의 `/var/lib/caspi/operations.sqlite3`, `receipt_event` 및
  `bluetooth_write_claim`. 읽기 전용 연결과 제한된 변경분 조회만 수행한다.
- 기존 03:30 중앙 백업은 별도 담당이다. 문어팀·누계·매출·중앙 전체 DB의 기존
  백업/정상 복구본을 이 네 매장 백업으로 대체하거나 정상 처리하지 않는다.

## 저장 계약

1. 직전 검증된 `head.json`과 checkpoint 해시를 확인한다.
2. 장비 식별자, 직전 행의 해시, 연속 번호를 확인하고 이후 변경분만 읽는다.
   네 매장 중 하나라도 누락되거나 페이지가 남으면 이번 게시를 중단한다.
3. Google Drive의 기존 비공개 네 매장 폴더에 journal과 manifest를 추가한다.
   전체 DB를 매번 업로드하지 않는다. 기존 기준본과 부모 manifest 연결은 보존한다.
4. 실제 업로드 파일을 다시 내려받아 SHA-256을 확인한 뒤에만 head를 전진시킨다.
5. 중간 실패는 `pending.json`의 같은 세대를 재개한다. 응답 유실 시 기존 파일을
   확인하며 동일 이름의 중복 생성이나 성공 기준점 선행 갱신을 금지한다.

Drive 폴더: `1SQNeRVQ9wkZ1QhNGHFkQ9wkLacK5DlV3`.
인증은 씽크패드의 기존 gog 환경을 사용한다. 비밀을 코드/기록에 넣지 않는다.
기존 전체 기준본, 다른 백업, 운영 DB, Drive 휴지통은 수정·삭제하지 않는다.
변경분 보존은 전체 DB 사본 반복 적재와 다르지만 이력 자체는 계속 늘어난다.
정리·기준본 재통합 정책은 이번 구현에 포함하지 않았다.

## 자원 및 실패 처리

- 기존 중앙 백업과 공유 잠금, 자체 scheduler/managed 잠금으로 동시 실행을 막는다.
- 읽기 행수·바이트·시간 제한, 세대별 로컬 64MiB 한도를 유지한다.
- 2026-11-23 기준: 가용 RAM 1GiB, 디스크 여유 12GiB+64MiB 및 전송 중 추가 바이트, Drive 여유를 검사한다.
  바깥 실행기와 내부 subprocess FLOOR를 같은 기준으로 맞췄다. 실제 재개 peak 111.2MiB,
  unit 한도 256MiB 및 세대 64MiB는 유지한다. 운영 서비스 대신 백업만 실패한다.
- systemd 메모리 256MiB, swap 0, CPU 25%, idle I/O, 실행 상한 600초.
- 실패해도 기존 정상 head/Drive 파일은 보존하며 다음 실행은 미완료 세대를 재개한다.
  SSH 실패 진단은 원시 오류 대신 접속 불가 매장 별칭만 남긴다.
- 강제 종료로 `run-status.json`이 running에 남으면 systemd 실제 상태와 함께 판단한다.

## 점검과 증거

```sh
~/.local/bin/waterbe-backup-status
systemctl --user status waterbe-four-store-backup.service
systemctl --user list-timers waterbe-four-store-backup.timer
```

첫 명령은 로컬 증거와 systemd 상태만 읽고 업로드/다운로드/백업을 실행하지 않는다.
네 매장 백업과 기존 중앙 백업을 별도 판정한다. 실패·오래됨·첫 예약 실행 대기는
종료코드 1이다. 과거 성공 파일 존재만으로 현재 정상이라고 하지 않는다.

- `run-status.json`: 실행 operation_id, 시작/종료, 결과, 마지막 성공 시각.
- `head.json`/`checkpoint.json`: 실제 Drive 파일 ID·SHA-256·재다운로드 검증.
- 매장별 captured_at과 최신 번호: 자료 신선도. 기본 36시간 이후 stale.
- `published_readback_verified`는 업로드 파일 일치 증거이며 독립 DB 복원 완료가 아니다.
  최신 세대 독립 재생 시험은 따로 확인해야 한다.
- 중앙 공통 이력으로의 매 실행 자동 전달과 외부 장애 알림은 아직 미연결이다.
  운영 기록은 이 지침과 연결된 작업 기록 및 해당 호스트의 원본 증거로 추적한다.
  ThinkPad 자체가 꺼진 상황도 이 로컬 명령만으로 감시할 수 없다.

실제 적용/시험/남은 항목: [2026-11-19 작업 기록](../operations/2026-11-19-four-store-backup-managed.md).

## 변경과 롤백

새 릴리스마다 core/runtime pin과 회귀 테스트를 검사한다. 해시 고정을 위해
`.gitattributes`로 원본 파일의 줄바꿈 변환도 막았다. DB나 인증은 Git에 넣지 않는다.

운영 적용 중 수정한 항목은 서비스의 `99-managed-entry.conf` drop-in과
`~/.local/bin/waterbe-backup-status`다. 원래 서비스·타이머와 03:30 설정은 보존했다.
롤백 자료는 `~/.local/state/waterbe-independent/managed-backup-install-20261119/`에 있다.
백업이 실행 중이지 않을 때만 이전 ExecStart로 복원하고 daemon-reload한다.
새 백업의 head/pending/Drive 파일은 되돌리거나 삭제하지 않는다.
핵심 pin이 바뀐 코드로 미완료 세대를 임의 재개하지 않는다.
