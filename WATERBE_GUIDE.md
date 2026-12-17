# 워터비 업무 안내

워터비는 매장의 상품·원재료를 준비하고 생산·포장·판매하며, 인력·품질·재고·매출을 관리한다.
시코드 앱은 현장 업무, CASPi는 저울 통신, Supabase와 매장별 서비스는 원격 요청·수집을 맡는다.
프로젝트별 책임과 원본은 [프로그램 역할](docs/guides/PROGRAM_RESPONSIBILITIES_GUIDE.md)에서 확인한다.

이 문서가 공통 입구다. **요청할 업무 → 담당 지침 → 원본·실행 → 결과 확인·기록** 순서로 찾는다.
아래 링크는 업무를 찾는 안내이며 실행 권한이나 현재 정상 상태를 뜻하지 않는다.

## 지침 사용 순서

세션 시작·재개 때 [최신 커밋 확인](docs/guides/GUIDE_MAINTENANCE_GUIDE.md#세션-시작-최신-커밋-확인)을 먼저 수행한다.

`AGENTS.md → 이 목차 → 해당 업무 지침 → 필요한 원본과 실행 절차` 순서로 읽는다.
여러 업무가 연결되면 관련 지침을 함께 읽되, 전체 문서를 매번 읽지는 않는다.
문서 작성·분리·연결 기준은 [지침 관리 기준](docs/guides/GUIDE_MAINTENANCE_GUIDE.md)을 따른다.

## 요청에서 시작하기

| 하려는 일 | 시작할 지침 | 함께 확인할 업무 |
| --- | --- | --- |
| 상품 등록·가격·명칭·마트코드 변경 | [매장·상품](docs/guides/STORE_PRODUCTS_GUIDE.md) | [앱·저울 대조](docs/guides/PRODUCT_DATA_AUDIT_GUIDE.md), [저울 적용](docs/guides/SEACODE_SCALE_GUIDE.md) |
| 성분·원산지·알레르기·대표품질·라벨 확인 | [품질](docs/guides/QUALITY_COMPLIANCE_GUIDE.md) | [원재료·레시피](docs/guides/RECIPES_COST_GUIDE.md), [저울 문구](docs/guides/SEACODE_SCALE_GUIDE.md) |
| 생산·할인·폐기·매출 함께 보기 | [통합 운영 조회](docs/guides/DAILY_STORE_REPORT_GUIDE.md) | 원본별 필수 확인과 자료 기준시각 |
| 입고·재고·레시피·원가 관리 | [재고·입고](docs/guides/INVENTORY_INBOUND_GUIDE.md), [레시피·원가](docs/guides/RECIPES_COST_GUIDE.md) | [생산](docs/guides/PRODUCTION_GUIDE.md), [데이터 검증](docs/guides/DATA_RULES_GUIDE.md) |
| 직원·근무표 관리 | [인사](PERSONNEL_GUIDE.md), [근무일정](docs/guides/STORE_SCHEDULING_GUIDE.md) | 직원 조건·매장별 필요 인원·확정 범위 |
| 매장·행사팀·장비 추가 | [매장](docs/guides/STORE_PRODUCTS_GUIDE.md), [행사팀 추가](docs/plans/MOONER_ONBOARDING.md) | 상품·직원·매출 귀속·저울·백업; 일반 신규 매장 절차는 별도 확인 |
| 앱·판·라벨 편집·배포 | [프로그램 역할](docs/guides/PROGRAM_RESPONSIBILITIES_GUIDE.md) | 담당 프로젝트의 시작 문서·현재 코드·검증·배포 절차 |
| 장애·누락·버전·백업 확인 | [통합 점검](docs/guides/SYSTEM_CHECK_GUIDE.md), [이력](docs/guides/OPERATION_HISTORY_GUIDE.md) | 원본·확인 시각·실제 적용 증거 |
| 다츠가 수파와 매장 상태를 외부에서 점검하고 사장님께 직접 보고 | [다츠 외부 점검 지침](docs/guides/DOT_MONITORING_GUIDE.md) | 다츠 대화로만 보고 · 텔레그램 발신 금지 |
| 용기 제작·공급처 문의 등 새 사업 업무 | [지침 유무 판단](docs/guides/GUIDE_MAINTENANCE_GUIDE.md#지침-유무와-판단-기준) | 합의된 조건·근거·견적; 개별 절차 미정, 대외 발신은 요청 범위 확인 |

기능은 [기존 API 카탈로그](config/api_catalog.json)와 [MCP 지침](docs/guides/WATERBE_MCP_GUIDE.md)에서 찾는다.
기준 확정 여부와 실행 능력은 구분한다. 공통 API가 미구현이어도 담당 지침의 수동 절차가 있으면 그 범위로 진행한다.
명령·권한·원본을 확인하지 못했으면 실행 가능하다고 단정하지 않는다.

## 1. 시스템 운영·담당·기록

- 씽크패드 원격 실행·파일 전송: [씽크패드 공통 접속](docs/guides/THINKPAD_CONNECTION_GUIDE.md).

| 업무 | 지침 |
| --- | --- |
| 세 프로젝트 작업·운영 상태 통합 조회, 변경 영향과 배포 전 호환성 | [세 프로젝트 연동 점검](docs/guides/PROJECT_INTEGRATION_GUIDE.md) |
| CASPi·중앙 프로그램 버전·실행 파일 대조 | [프로그램 버전 관리](docs/guides/PROGRAM_VERSION_GUIDE.md) |
| Codex Cloud 새 채팅·개발 도구 복원·시코드 디버그 APK 검사 | [클라우드 개발 환경](docs/guides/CLOUD_DEVELOPMENT_GUIDE.md) |
| AI 공통 지침·기능 발견·클라우드 MCP 연결과 이전 PC 경로 | [워터비 MCP 지침](docs/guides/WATERBE_MCP_GUIDE.md) |
| 상시 워커와 요청형 작업의 실행 장소 | [운영 실행 기준](docs/guides/OPERATING_EXECUTION_GUIDE.md) |
| 현재 채팅에서 수파·중앙·CASPi 전체 점검 | [통합 시스템 점검](docs/guides/SYSTEM_CHECK_GUIDE.md) |
| 프로그램 구성·프로젝트별 책임·구현 상태 | [프로그램 역할 지침](docs/guides/PROGRAM_RESPONSIBILITIES_GUIDE.md) |
| 이전 씽크패드 중앙 프로그램 관리 | [중앙 관리 지침](docs/guides/THINKPAD_CENTRAL_MANAGEMENT_GUIDE.md) |
| 수파베이스 → Drive 점검·중앙 변경분 백업·독립 복원 | [전체 백업 지침](docs/guides/ALL_DATA_BACKUP_GUIDE.md) |
| 이전 중앙 백업 방식과 원복 참고 | [중앙 백업 지침](docs/guides/CENTRAL_BACKUP_GUIDE.md) — 현재 방식은 전체 백업 지침 확인 |
| 네 매장 작업/조회 기록의 변경분 백업 세부 | [네 매장 변경분 백업](docs/guides/FOUR_STORE_BACKUP_GUIDE.md) — 전체 백업과 적용 범위 구분 |
| 전체 변경·오류·배포 이력 및 채팅 없는 원인 추적 | [운영 기록·추적 지침](docs/guides/OPERATION_HISTORY_GUIDE.md) |
| 앱 전체 자료·작업 상태 공유와 성공/실패 추적 | [앱 동기화·작업 추적 기준](docs/guides/APP_SYNC_OBSERVABILITY_GUIDE.md) |
| 에이전트 공통 API 목록·호출·권한·미구현 구분 | [API 사용 입구](docs/guides/PROGRAM_RESPONSIBILITIES_GUIDE.md#에이전트-공통-api-진입점) |
| 라즈·할인·남선·대영 출처별 데이터 워커 구성 | [데이터 워커 구성](docs/guides/PROGRAM_RESPONSIBILITIES_GUIDE.md#데이터-워커-구성--출처별-관리) |

## 2. 매장·상품·생산·매출

| 업무 | 지침 |
| --- | --- |
| 매장 생산량·저울누계·할인·폐기·매출 종합 조회 | [통합 운영 조회 지침](docs/guides/DAILY_STORE_REPORT_GUIDE.md) |
| 매장, 시코드 운영상품, 상품 ID와 상태 | [매장·상품 지침](docs/guides/STORE_PRODUCTS_GUIDE.md) |
| 상품 데이터 전담 점검·중지 코드·앱/저울 차이 | [상품 데이터 점검 담당](docs/guides/PRODUCT_DATA_AUDIT_GUIDE.md) |
| 문어행사팀 신규 등록·연결·진행 상태 | [문어행사팀 추가 작업](docs/plans/MOONER_ONBOARDING.md) |
| 재료, 발주규격, 레시피, 가격과 원가 | [레시피·원가 지침](docs/guides/RECIPES_COST_GUIDE.md) |
| 실제 생산량, 현장 신고와 날짜별 운영기록 | [생산량 지침](docs/guides/PRODUCTION_GUIDE.md) |
| 재고실사와 입고기록 | [재고·입고 지침](docs/guides/INVENTORY_INBOUND_GUIDE.md) |
| YAML 작성, 이력 보존과 검증 | [공통 데이터 작성·검증 지침](docs/guides/DATA_RULES_GUIDE.md) |
| 직원, 근무일정과 텔레그램 권한 | [인사관리 지침](PERSONNEL_GUIDE.md) |
| 근무일정 전담·직원 조건 정리·근무표 초안과 확정 | [매장 근무일정 담당](docs/guides/STORE_SCHEDULING_GUIDE.md) |
| 매출 조회·동기화 | [매출 지침](instances/sales/README.md) |
| 월계점 일일 생산·할인·폐기 연결 | [월계점 일일 운영 지침](WOLGYE_DAILY_OPERATIONS_GUIDE.md) |

매출 세부 기준은 출처별로 나눈다:
[공통](docs/guides/SALES_COMMON_GUIDE.md) ·
[남선](docs/guides/NAMSEON_SALES_GUIDE.md) ·
[대영](docs/guides/DAEYOUNG_SALES_GUIDE.md).
실제 작업은 위 매출 진입점에서 매장과 출처를 확인한다.

## 3. 저울 연동·품질점검

| 업무 | 지침 |
| --- | --- |
| 시코드 앱과 CL-5200 저울 연결·상태 검증 | [시코드·저울 연결 지침](docs/guides/SEACODE_SCALE_GUIDE.md) |
| 품질검사·다이버시점검·대표품질·상품라벨·원라벨·고정가격 상품 순내용량 대조 | [품질관리솔루션 운영 지침](docs/guides/QUALITY_COMPLIANCE_GUIDE.md) |
| 품질점검 워커 구성·저장·재점검(자동화 미구현) | [품질점검 워커 지침](docs/guides/QUALITY_CHECK_WORKER_GUIDE.md) |

품질점검 자체는 운영 지침으로 지금 수행한다. 자동 워커의 기획 상태와 구별한다.

## 4. 기획·이전·복구 문서

이전 목차와 기록은 [기획·복구 기록 안내](docs/plans/README.md)에서 찾는다.
현재 반복 업무의 기준은 위 담당 지침을 먼저 읽는다. 과거의 계획·검증 기록을 현재 가동 상태로 해석하지 않는다.

## 지침을 계속 연결하기

업무 변경 시 담당 지침과 영향받는 지침을 같은 작업에서 확인한다.
[갱신·완료 조건](docs/guides/GUIDE_MAINTENANCE_GUIDE.md#업무-변경과-지침을-함께-완료하기)과
[GitHub 관리](docs/guides/GITHUB_MANAGEMENT_GUIDE.md)를 따른다.
이번 정리의 검증과 미해결 사항은 [기초 정리 기록](docs/plans/GUIDE_FOUNDATION_2026-12-08.md)에 남긴다.

## 사업 기준·아카이브

| 구분 | 문서 |
| --- | --- |
| 합의된 사업 기준(기존 포괄적 원본 기준과 업무별 기준 대조 필요) | [BUSINESS_CANON](docs/guides/BUSINESS_CANON.md) |
| 재작성 전 구 가이드·온톨로지 초안 | [archive: 2026-09-pre-rewrite](docs/archive/2026-09-pre-rewrite/) |

## 기준 정의

클래스, 필드, 관계와 제약조건의 기술적 기준은 [schema.yaml](schema.yaml)을 따른다.

업무 데이터를 변경하기 전에 이 목차에서 해당 업무 지침을 읽고, 여러 영역이 연결된 작업이면 관련 문서를 모두 확인한다.

BUSINESS_CANON의 포괄적인 앱 원본 기준과 각 업무의 원본 구분이 다르면
[충돌 처리](docs/guides/GUIDE_MAINTENANCE_GUIDE.md#지침-유무와-판단-기준)를 따른다.
앱 상품값·실제 저울값·판매 원본을 같은 데이터로 취급해 덮어쓰지 않는다.
