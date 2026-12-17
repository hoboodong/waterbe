# 워터비·씨코드·카스씨엘 연동 점검

## 변경 전에

세 저장소의 최신 main과 작업 중인 변경을 확인한다. [업무별 책임](PROGRAM_RESPONSIBILITIES_GUIDE.md)과
각 저장소의 AGENTS.md를 읽고, 영향을 받는 쪽의 지침·코드·테스트를 같은 작업에서 갱신한다.
기존 작업을 덮지 않는다. 다른 프로젝트가 필요 없는 작업은 그 근거만 확인한다.

| 변경 | 함께 확인할 곳 |
| --- | --- |
| 매장 추가·변경 | 카스씨엘 config/stores.json의 활성 매장·호스트·부서, 씨코드 caspi_store_config.dart의 앱 ID와 장비 ID, 워터비 MCP 매장 목록 |
| 저울 명령·오류·영수증 | 카스씨엘 contracts/caspi-v1.json과 실제 응답, 씨코드 test/fixtures 사본·파서·실패 처리, [저울 연결](SEACODE_SCALE_GUIDE.md) |
| Supabase·권한·수집·이력 | [공통 API 목록](../../config/api_catalog.json), [MCP](WATERBE_MCP_GUIDE.md), 앱 요청과 마이그레이션, 매장 수신·읽기·쓰기 권한, [운영 이력](OPERATION_HISTORY_GUIDE.md) |

각 프로젝트의 변경 커밋과 실제 적용 버전, 검증 범위, 보류 사항을 구분한다.
동일한 작업 ID로 요청과 영수증을 대조하고 누락을 성공으로 보지 않는다.
서버나 장비에 먼저 하위 호환 변경을 적용하고 기존 앱 검증 후 새 앱을 게시한다.
배포·실기기 변경에는 해당 작업에 대한 사용자 요청이 필요하다.

## 통합 조회와 검사

기본 배치는 한 상위 폴더 아래 waterbe, cascl5200, seacode_new다. 다른 경로를 쓰면
WATERBE_REPO, CASCL5200_REPO, SEACODE_NEW_REPO로 상대 프로젝트의 루트를 지정한다.
실행한 프로젝트는 스크립트 자체 경로를 쓴다. Python 3.11 기준이다.

워터비 루트에서 [통합 조회](../../scripts/project_status.py)를 실행한다.

```bash
python scripts/project_status.py
.venv/bin/python scripts/project_status.py --refresh --live
python scripts/check_waterbe.py --project waterbe --mode release
```

- 기본 조회는 로컬 HEAD, 저장된 origin/main, 앞선·뒤처진 커밋 수, 변경 파일 수와 작업본 호환성이다.
  --refresh는 각 main을 fetch한다. checkout이나 병합은 하지 않는다.
- --live는 [클라우드 인증](WATERBE_MCP_GUIDE.md)이 있는 환경에서 매장 마지막 수신·이력 최신성·[Drive 백업](ALL_DATA_BACKUP_GUIDE.md) 메타데이터만 조회한다.
  unverified에 항목이 있으면 해당 검사가 실패했고 종료 코드는 1이다. 다른 결과는 유지한다.
  종료 코드 0은 조회와 규격 검사가 끝났다는 뜻이다. stale, monitor_ok, pending, gaps 및 확인 시각을 따로 읽는다.
  설치 버전, 물리 저울, 실제 복원은 별도 검증한다. 업무 명령을 자동 전송하지 않는다.

## 자동 교차 검사

세 저장소의 [GitHub Actions](../../.github/workflows/compatibility.yml)는 push·PR에서 각자
실제 코드와 계약을 검사한다. main 푸시, main 수동 실행, 매일 03:27 KST 예약 실행에서는
[결과 전송기](../../scripts/report_waterbe.py)가 검사 성공 여부와 공통 검사기의 SHA-256을 전송한다.
검사기에는 명령·자료 예제의 정규화 해시, 매장 매핑, 핵심 API 권한 기준이 들어 있다.
PR과 다른 브랜치는 운영 결과를 바꾸지 않는다.

[수파베이스 검증 함수](../../supabase/functions/waterbe-guard/index.ts)가 GitHub OIDC 서명, 본문 해시,
저장소와 소유자 ID, 워크플로 경로, main, 실행 환경을 확인한다. 세 프로젝트의 최신 검사 결과가
모두 성공하고 검사기 해시가 같으며 36시간 이내일 때 통과한다. 오래된 실행은 최신 결과를 덮지 못한다.
소스나 키를 타 저장소와 공유하지 않는다. 개별 푸시가 나머지 두 저장소의 테스트를 다시 돌리지는 않는다.
전송 실패 시 GitHub 작업 실패를 확인하고, [다츠 감시](DOT_MONITORING_GUIDE.md)에서 누락·만료를 대조한다.

```sql
select project, left(revision, 7), received, passed, waterbe_guard.contract_check() as matched
from waterbe_guard.contracts order by project;
```

기준을 함께 개정하는 동안 불일치가 정상적으로 차단될 수 있다. 세 main을 모두 반영한 후
최신 실행의 실패 단계만 다시 확인한다. 과거 실행으로 덮지 않는다. 게시 전 release 모드는 계속 필수다.
검사기·보고 코드와 대상 지침을 세 저장소에서 함께 검토한다.

## 호환성 검사 범위

[공통 검사기](../../scripts/check_waterbe.py)의 원본은 워터비에 둔다. 양쪽 프로젝트의
scripts/check_waterbe.py는 같은 파일이다. --project 값은 해당 저장소 이름을 사용한다.

- local은 각 GitHub push와 PR에서 해당 저장소의 고정 기준을 검사한다. 다른 비공개 저장소의 인증은 쓰지 않는다.
- workspace는 기본값이다. 세 작업본의 검사기, 매장 매핑, 명령 목록, 문구 응답 예제를 포함한 JSON 해시,
  워터비의 핵심 조회·수집·쓰기 권한 분류를 대조한다. 각 프로젝트에서 이 모드로 변경 전후를 확인한다.
- release는 세 저장소를 fetch하고 후보 저장소의 최신 main 포함 여부와 커밋된 HEAD, 상대 저장소의 origin/main을 대조한다.
  상대 코드는 실행하지 않는다. 누락·불일치·fetch 실패 시 배포를 멈춘다. 세 커밋은 결과에 표시된다.
  씨코드 표준 게시 도구는 빌드 전후에 실행하며 카스씨엘 전체 패키지는 준비 단계에서 실행한다.
  워터비 운영 반영 및 개별 장비 패치는 담당자가 해당 저장소에서 release 검사를 먼저 실행한다.

정적 검사는 모든 DB 열이나 런타임 동작을 검증하지 않는다. 명령·자료 형식 변경은
[예제 대조](../../scripts/check_caspi_contract.py)와 양쪽 실제 생산자·소비자 회귀 검사를 함께 수행한다.
계약 개정 시 카스씨엘 원본과 앱 사본을 함께 수정하고, 예제 대조가 출력한 정규화 SHA-256을 확인한 뒤
워터비 검사기와 두 사본을 함께 갱신한다. 검사기 사본이 다른 전환 중에는 세 main이 맞을 때까지 게시하지 않는다.
