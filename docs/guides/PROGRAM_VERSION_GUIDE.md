# 프로그램 버전 관리

## 공통 입구

```text
python scripts/waterbe_api.py call versions.check
```

씽크패드 설치 입구: `~/.local/bin/waterbe-versions`.
Windows 원격 입구: `ssh thinkpad '~/.local/bin/waterbe-versions'`.
기존 중앙/MCP 프로세스 재시작 없이 같은 점검 코드를 실행한다.

`config/program_versions.json`은 명시한 비교 기준이며 조회 결과로 자동 덮어쓰지 않는다.
관측 시각, 호스트, 파일 SHA-256, 기준 일치 여부와 기능 확인 여부를 구별한다.
`matching`은 명시한 파일 범위만 일치, `different`는 다름(신구 우열 판단 아님),
`unknown`은 조회 실패, `unregistered`는 비교 기준 미등록이다.
확인 실패를 최신으로 간주하지 않는다. 한 장비 실패는 다른 조회를 막지 않는다.

## 원본과 담당

| 대상 | 기준 원본 | 현재 점검 범위 |
| --- | --- | --- |
| CASPi 5대 | 카스씨엘 `config/caspi_common_release.json` | 공통 Python 10파일 실제 해시 대조 |
| 중앙 통신·누계·영수증·알림·감시 | systemd가 지정한 릴리스 | 7개 릴리스 내부 Python 전체 107파일의 경로·내용 해시 |
| 백업·소스 동기화·Telegram 연결 | systemd가 지정한 실행 파일 | 진입 파일 해시; 외부 실행기 의존성 미검증 |
| 남선·대영 적재, 워터비 MCP | 씽크패드 canonical 코드 | 소스 파일 해시, 실행 세션 버전은 미확인 |
| 시코드 APK | 시코드 표준 배포 `latest.json`·배포 기록 | 공개 포인터의 versionCode/versionName/sourceCommit; 폰 설치 조회는 미구현 |

중앙 최초 기준은 2026-10-22 실제 관측 진입 파일이며 승인된 전체 릴리스라는 뜻이 아니다.
기존 불변 릴리스 폴더 이름은 유지한다. 여러 폴더를 날짜만으로 일괄 최신화하지 않는다.
CASPi 기준은 이미 적용한 `caspi-20261022-r1`의 해시를 연결했다.
작업본 기반 릴리스라 clean Git 커밋은 미확인(null)으로 남긴다.
CASPi 매장별 설정·허용 폰·네트워크·쓰기 기준·DB는 공통 코드와 별개다.

## 변경·배포 절차

1. 담당 프로젝트에서 테스트한 소스 커밋 또는 dirty 명시, 릴리스 ID, 파일 해시를 기록한다.
2. 대상 호스트·이전 버전·백업 위치·적용 시각을 담당 배포 기록에 남긴다.
3. CASPi는 기존 공통 릴리스 설치기를 사용한다. 중앙은 담당 기존 설치 절차를 쓴다.
4. 설치 후 실제 해시와 기능별 새 성공 증거를 대조한다. 버전 일치와 업무 성공은 별개다.
5. 비교 기준 갱신은 검토한 배포와 같은 변경에 포함한다. 관측만으로 자동 승인하지 않는다.
6. 앱 배포는 사용자 요청 때만 한다. 차이를 발견해도 전역 정지·자동 배포하지 않는다.

공통 사건은 기존 [운영 기록 계약](OPERATION_HISTORY_GUIDE.md)을 재사용한다.
배포 operation_id, 담당 원본의 백업/검증 evidence ID로 연결하며 원시 오류·비밀은 넣지 않는다.
현재 버전 점검 자체는 읽기 전용이며 이력 append·Telegram 발신을 하지 않는다.

## 한계와 후속

릴리스 폴더 밖 import·Python 패키지·외부 실행기 의존성, 실행 중 메모리에 로드된 코드, 폰별 설치 버전,
전체 배포의 Git 역추적·성공 증거 자동 연결은 미완료다.
`active`/해시 일치를 전체 정상으로 보고하지 않는다. oneshot의 inactive는 고장이 아니다.
CASPi 코드 전용 상시 점검은 아래 15:45 기록을 따른다. 자동 업데이트·Telegram 발신은 없다.
조회는 수파 DB를 호출하지 않으며 저울 명령·재시작·매출 동기화를 실행하지 않는다.
앱 버전만 기존 공개 Storage의 작은 latest.json을 한 번 조회한다(APK 다운로드 없음).
새 API는 Windows 작업본에 구현했고 동일 독립 점검기는 씽크패드에도 설치했다.
중앙 MCP 실행본의 새 API 연결·자동 감시 연결은 별도다.
기존 출력 기록의 app_version/installation_id는 당시 출력 증거이며 현재 설치 버전으로 대신하지 않는다.

## 최초 검증 — 2026-10-22 15:33 KST

Windows에서 실제 원격 조회: CASPi 5대 공통 10파일, 중앙/요청형 13개 진입 파일,
앱 공개 포인터 모두 등록 기준 matching. 앱 포인터 1.0.4/4290,
sourceCommit `bab0fc6d403a0c7e0b0d2cbc96f7e3e56a535bcb`.
버전 단위 테스트 5개와 기존 API 테스트 8개 통과. 기능 검증은 이번에 실행하지 않았다.
이 시점의 관측 기록이며 이후 현재 상태는 명령을 다시 실행해 확인한다.

15:35 KST 확장 검증: 중앙 7릴리스 107 Python파일 트리 기준 등록 및 일치.
씽크패드 설치본 `/home/sdg/.local/lib/waterbe-versions-a6755b7403b41b41`에서
직접 전체 조회해 중앙 13개/CASPi 5대/공개 앱 포인터 일치 확인.
설치기는 `scripts/install_program_versions.py`. 파일 해시별 불변 릴리스,
기존 launcher 백업과 설치 증거를 `~/.local/state/waterbe-versions/<설치 ID>/`에 보존한다.
설치/불변 충돌 포함 버전 테스트 8개 및 기존 API 8개 통과. 기존 워커 재시작 0회.

## CASPi 확장 검증·상시 점검 — 2026-10-22 15:45 KST

- 다섯 Pi 공통10파일, 매장 ID, 부팅 자동 활성화, 실제 MainPID의 Python 실행
  경로/설정 경로, 공통 파일 설치 이후 시작한 프로세스인지 확인했다.
  프로세스 시작은 초 단위 btime 대신 boot clock을 써 반올림 오탐을 방지한다.
  메모리 안의 모든 모듈을 직접 해시한 것은 아니다.
- `python scripts/check_caspi_live.py [--store mia2]`는 요청형 실제 읽기다.
  매장마다 department1/record1 PLU, 성분1·광고1, 오늘 저장누계 1페이지를 조회한다.
  다섯 매장 20개 요청의 영수증 ID/해시 및 상품 BCC/문구 대상 증거 확인.
  읽기 영수증 원본은 각 Pi 기존 ledger에 보존한다. 폰 Bluetooth 검증/전체 상품·문구
  전수 검사/최신 누계 강제 수집/물리 쓰기 검증으로 확대 해석하지 않는다.
  문어 성분4의 기존 E95 미해결 범위도 이번 표본 성공으로 정상 처리하지 않는다.
- 씽크패드 `waterbe-caspi-versions.timer` 부팅5분 뒤·이후30분 간격(+최대60초 분산).
  `waterbe-caspi-versions.service`는 코드/프로세스만 확인하고 저울 명령은 보내지 않는다.
  원본 보고서를 `~/.local/state/waterbe-versions/reports/<시각-ID>.json`에 추가 보존,
  `latest.json`은 마지막 조회의 투영이다. checked_at이 40분 이상 오래되면 감시 최신성 미확인이다.
  삭제/보존기간 자동정리는 없다. partial은 실패 대상 표시이며 다른 매장은 계속 조회한다.
- 설치기 `scripts/install_caspi_version_monitor.py`, 실행본
  `/home/sdg/.local/lib/waterbe-versions-0efe8bec432fa2c4`. 기존 Pi·중앙 워커 재시작0.
  현재 비교 기준은 초기 검토 기준이며 새 릴리스 배포 시 명시적으로 함께 갱신한다.
- Telegram 자동 발신/자동 복구는 없다. 다른 Codex는 위 명령 또는 latest 보고서를 읽고,
  편차와 실패를 확인한 뒤 기존 카스씨엘 배포 절차로 해당 대상만 처리한다.
