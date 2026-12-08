# 2026-11-19 네 매장 변경분 백업 정식 관리

사용자 요청: 전달받은 새 방식으로 시스템을 구현한다. 범위는 왕십리·마포·미아·월계의
작업/조회 영수증 및 Bluetooth 쓰기 claim이다. 기존 03:30·문어팀·누계·매출은 유지한다.
별도 전체 전환 답변이 없어 전달된 네 매장 범위를 적용했다.

## 구현과 적용

- 소스 `scripts/four_store_backup/`: 기존 검증된 핵심 12개 파일은 그대로 편입.
  관리용 `run.py`, 읽기 전용 `status.py`, 회귀 테스트와 줄바꿈 보존 규칙 추가.
- 중앙 설치: `/home/sdg/.local/lib/waterbe-four-backup-managed-20261119-0e6df8b9cac9`.
- 기존 서비스의 `99-managed-entry.conf`만 관리 실행기로 연결하고 자원 제한을 보완했다.
  서비스/타이머 신규 중복 등록은 없다. 기존 05:30 타이머를 그대로 사용한다.
- `~/.local/bin/waterbe-backup-status`로 네 매장과 중앙 전체 백업을 별도 조회한다.
- 배포 증거/롤백: `~/.local/state/waterbe-independent/managed-backup-install-20261119/`.
  `installed-v2.json`에 파일별 해시, 보존한 타이머/중앙 서비스 해시가 있다.
- 코드 기준: fetch 성공, HEAD/origin/main `760350478b5f6d6b379294250bc47bf1220fafb5`.
  별도 worktree `D:/codex-tmp/waterbe-backup-standard-20261119`,
  branch `codex/backup-standard-20261119`. 기존 미커밋 변경 보존, 커밋/푸시 미수행.

## 직접 검증한 결과 (KST)

- Windows/Linux 회귀 테스트 각각 15개 통과.
  해시 손상·경로 이탈·오래된 자료·중간 실패·checkpoint 교체 중단·중복 생성 억제 포함.
- 22:18 첫 운영 실행: 왕십리 SSH 연결 시간초과로 실패.
  operation_id `1f514ad2-5ee5-40df-9b2f-20967b60a186`.
  21:03 정상 head가 유지됐고 Drive 업로드 이전에 중단됐다.
- 왕십리 SSH 접속 회복을 확인한 뒤 같은 미완료 세대 재개.
  22:24:53 시작 → **22:25:48 종료 0**, pending complete=true.
  operation_id `4d302317-52a2-4049-880f-941daa6e61bd`.
- **새 영수증 58건, claim 0건**. journal 49,458B + manifest 1,387B = **50,845B** 신규 업로드.
  두 파일 실제 재다운로드 SHA-256 일치 후 head 전진.
- 메모리 피크 53,030,912B, swap 제한 0. 앱·저울·매출 서비스 중단/재시작 없음.
- 두 타이머 enabled. 다음 네 매장 예약: **11/20 05:30 KST**.
  LastTriggerUSec가 비어 있으므로 첫 예약 실행 성공은 아직 미확인이다.

| 매장 | 이번 수집 시각 | receipt sequence | claim sequence |
| --- | --- | ---: | ---: |
| 마포 | 11/19 22:25:04 | 20906083 | 0 |
| 미아 | 11/19 22:25:06 | 23870050 | 8 |
| 왕십리 | 11/19 22:25:09 | 22269649 | 0 |
| 월계 | 11/19 22:25:11 | 19981160 | 4 |

증거:

- 세대: `generation-544cea8ebe5841089aa5e3dae9d5db24`.
- journal Drive ID: `11GabMxk7X1Topk7uo8tHR8X8Inltldb_`.
- journal SHA-256: `32fd1a48e7d7ffc05530830d67e8eb973818f690f9b66aa349cb65338520e31b`.
- manifest Drive ID: `1uyFpbwdSbLN0jZmJgQ_z0K1BOp2qpa2U`.
- manifest SHA-256: `687cef9a44e57b0605ebd614750054b3a34a5f0664f88a329f43f66dd181da05`.

## 검증 범위와 남은 항목

- 사용자 전달 및 기존 OPS 기록에는 기준본과 20:41 세대의 Drive 독립 복원 시험이 있다.
  이번 22:25 세대는 업로드/재다운로드 검증이며 별도 SQLite 재생 복원은 하지 않았다.
  `latest_generation_restore_verified=false`로 명시한다.
- **기존 03:30 중앙 전체 백업은 11/19 03:52:43 snapshot_read_deadline으로 실패**.
  최신 전체 복원 증거는 11/17 01:08:22 UTC, DB 11개이며 약 60시간 오래됐다.
  네 매장 성공으로 이 실패를 덮지 않는다. 기존 전체 백업 설정/자료는 변경하지 않았다.
- 자동 중앙 사건 전달·외부 경보·ThinkPad 전원 장애 감시는 이번 관리 실행기에 미연결.
  현재 실행 ID, 로컬 상태, systemd journal과 이 작업 기록으로 추적한다.
- 기준본/누적 변경분/Drive 휴지통을 삭제하거나 정리하지 않았다.
  새 방식이 전체 운영 DB 또는 모든 매장으로 확대된 것은 아니다.

반복 점검과 복구 원칙: [네 매장 변경분 백업 지침](../guides/FOUR_STORE_BACKUP_GUIDE.md).
