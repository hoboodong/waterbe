# AGENTS.md

Waterbe 업무를 시작할 때 [WATERBE_GUIDE.md](WATERBE_GUIDE.md)에서 해당 업무 지침을 찾아 읽는다.

새 세션 시작·기존 세션 재개 시 먼저 [세션 시작 최신 커밋 확인](docs/guides/GUIDE_MAINTENANCE_GUIDE.md#세션-시작-최신-커밋-확인)을 실행한다. 확인 실패를 최신 상태로 간주하지 않는다.

Codex Cloud의 `/workspace`에서 워터비 개발을 시작하거나 재개할 때는
[클라우드 개발 환경 복원](docs/guides/CLOUD_DEVELOPMENT_GUIDE.md)에 따라
저장소 루트에서 `bash scripts/cloud/setup.sh --check`를 실행한다.
준비된 도구는 재사용하고, 누락된 도구는 지침의 동의·접근 범위 안에서 복원한다.
다옴·씽크패드와 운영 워커에는 이 절차를 적용하지 않는다.

## 업무 입구

업무별 연결은 [WATERBE_GUIDE.md](WATERBE_GUIDE.md) 한 곳에서 관리한다.
작업이 끝나면 [관련 지침 갱신과 연결 검사](docs/guides/GUIDE_MAINTENANCE_GUIDE.md#업무-변경과-지침을-함께-완료하기)를 함께 수행한다.
문서·코드·검증 자료의 공유 범위는 [GitHub 관리 지침](docs/guides/GITHUB_MANAGEMENT_GUIDE.md)을 따른다.

## 공통 원칙

- 업무를 시작할 때 해당 기준이 지침에 있는지 먼저 확인한다. 지침에 없는 기준을
  채팅 기억이나 추정으로 기존 합의처럼 적용하지 않는다. 지침 부재·충돌 시
  [지침 관리 기준](docs/guides/GUIDE_MAINTENANCE_GUIDE.md#지침-유무와-판단-기준)을 따른다.

- 활성 중앙 워커는 모두 씽크패드에서 실행한다. Windows 예약 작업을 다시 켜거나
  Windows 정지본 DB를 최신 원본으로 쓰지 않는다. 현재 상태/경로/보류 범위는
  [중앙 이전 기록](docs/plans/THINKPAD_CENTRAL_MIGRATION.md)과 공통 접속 지침을 따른다.
  이는 현재 상시 통신·수집 워커의 실행 기준일 뿐 업무별 호스트 제한이 아니다.
  개발·점검·매출 동기화·OCR·검산은 양쪽 모두 가능하며 환경·성능·접속에 따라
  선택한다. [운영 실행 기준](docs/guides/OPERATING_EXECUTION_GUIDE.md)을 따른다.

- 씽크패드 원격 실행·파일 전송은 [씽크패드 공통 접속](docs/guides/THINKPAD_CONNECTION_GUIDE.md)을 따른다. 두 호스트의 파일과 실행 주체를 구별한다.

- 변경·장애 원인 조사는 [운영 기록·추적 지침](docs/guides/OPERATION_HISTORY_GUIDE.md)을 따른다. 채팅 기억 대신 원본·사건 이력·확인 시각을 대조하며 미연결 기록과 구현/배포 상태를 구별한다.
- 새 기능은 담당 원본·공통 사건 ID·성공 증거·중앙 기록 연결·감시 불가 범위를 함께 명시한다. 기존 기록 경로를 재사용하고 비밀/원시 오류를 공통 이력에 넣지 않는다. `history.status`가 오래됐으면 현재 정상으로 보고하지 않는다.

- 생산량·할인·매출 조회는 [통합 운영 조회 지침의 조회 완료 조건](docs/guides/DAILY_STORE_REPORT_GUIDE.md#조회-완료-조건--답변-전-필수)을 반드시 통과한 뒤 답한다. 원본 미조회 상태에서 기록 없음·0을 단정하거나 기본계획으로 대신 답하지 않는다.

- 사용자의 요청 범위만 변경한다.
- 삭제, 이름 변경 또는 기록 재작성은 사용자가 명시적으로 요청하지 않았다면 먼저 확인한다.
- 여러 업무영역이 연결된 작업은 관련 지침을 모두 읽고 처리한다.

## 하위 에이전트 모델 사용

- 사용자가 하위 에이전트 위임을 요청한 경우에만 위임한다.
- 단순 조회·파일 탐색·요약은 `gpt-6-luna`의 `low`를 사용한다.
- 일반적인 코드 수정·테스트·Git 작업은 `gpt-5.6-terra`의 `low`를 사용한다.
- 조금 복잡한 분석·수정은 `gpt-5.6-terra`의 `high`를 사용한다.
- 하위 에이전트에는 Sol 또는 Astra 모델을 사용하지 않는다.
- 불필요한 다중 에이전트 실행과 같은 내용의 중복 조사를 피한다.
