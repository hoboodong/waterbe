# 저울 작업함 공통 관리 (2026-10-30, 소스 구현·미배포)

사용자는 저울 관련 작업을 단순한 작업함에서 관리하고, AI도 같은 원본을 보고 처리할 것을 승인했다. 결과는 됐음/안 됐음과 실행 중의 처리 중. 일부 완료라는 기본 상태는 만들지 않는다. 입력 검증 확대는 후속으로 보류.

앱 D:/codex-tmp/seacode-caspi-changes-20261024의 docs/WORK_INBOX_2026-10-30.md에 상세 원본·범위·검증·배포 순서. 기준 a20c1f1(+2304). Waterbe fetch HEAD=origin/main f1fa2bb, 기존 dirty파일 보존.

## 구현

앱 세필터·처리 버튼·복사이동교환 묶음, 공통 서비스 조회내구성, 중단된 조회 표시, 모든 미완료 상태의 수정/재확인/추적종료 경로. 기존 scale_change_outbox→operation_diagnostics→scale_shared_work 재사용. 종료는 실제 저울 성공·접수취소·격리해제와 별개. 오프라인은 로컬종료/공유대기 표시, 같은 UUID로 재공유. 늦은 결과로 종료결정 소실 방지. 미해결 실패는 자동15일정리에서 제외.

Waterbe scripts/waterbe_mcp_actions.py에 scale.work.close(매장,원작업UUID,사유4종) 추가. 앱과 같은 close_scale_work RPC. scale.work.read(include_closed)는 실제 사용 가능한 다음 동작과 됐음/안됐음/처리중을 반환한다. MCP native 요청형 실제읽기/누계수집도 같은 ID로 공용 read 관측을 보낸다. work_tracking_shared=false이면 실제 조회 결과와 공유 기록 실패를 구분한다. 원영수증 조회는 실제쓰기 재전송 안 함. install_waterbe_mcp.py는 phone_work_status도 같은 불변 릴리스에 포함해 해시를 관리한다.

DB 추가SQL은 앱 supabase/migrations/20261030000001_scale_work_tracking.sql. 기존 진단원장·공용투영만 사용하며 새 물리 실행큐 없음. row/advisory lock·매장·사유·UUID충돌·늦은투영 보호. SQL/MCP/앱 모두 아직 운영에 배포하지 않았다. 배포 때문에 기존 사용자 작업을 임의로 종료하거나 실제 저울값을 바꾸지 않는다.

## 검사

앱 전체 저울 회귀367통과2생략, lib분석정상, 추가집중검사/화면320px2배글씨·390px. 전용 시험venv(MCP2.3.0) MCP20검사·작업조회1검사 통과. 초기 기본Python MCP모듈 부재는 전용환경으로 해결; 운영파이썬 변경 없음. 네트워크 없는 임시PostgreSQL17에서 SQL동작·매장경계·멱등성·사건충돌NULL·늦은성공·조회회귀·권한 검사 통과, 컨테이너정리. 운영SQL미적용/실폰설치·두폰공유·실물쓰기 미검증.

## 다음

사용자 승인 후 현재 운영정의대조→추가SQL→중앙MCP불변릴리스·기능발견확인→앱새버전 표준배포·공개포인터/APK/잠금독립검증. 공통로그/설치증거는 기존이력에 연결. 구폰/오프라인 미전송 작업은 공유전까지 AI가 볼 수 없는 범위다. 앱 읽기wrapper와 하위CASPi영수증ID의 전체직결은 미완료이며 하위영수증은 기존 원본으로 확인한다. 연결/페어링 및 상시워커 자동작업은 기존담당이력에 남고 사용자작업으로 복제하지 않는다.

최종 확인: 카드compact/인증 관련 집중26통과, 종료기록 새수정진입20통과, lib분석문제없음. MCP공유관측은 diagnostic 접수 ACK 뒤 같은ID의 shared projection(feature/status)까지 재조회해야 공유성공으로 반환한다. MCP20검사 재통과. 운영배포/실제작업종료/물리저울쓰기 없음.


## 2026-10-30 승인 배포 완료 (+2305)

사용자 짧은 긍정으로 앱/공용기록/MCP배포승인. 공통배포ID174aea3b-295d-537f-ac8f-7d114658a22f. 앱 source4951b66906d1dbfce5dcd1a33c9fcfad5408cb94, versionCode4305, 독립공개다운로드27,830,084바이트·SHA25637a1a8de3f6b1a38bfffddbe5969b299ad0fa18603df1f8c7b049da64b497d42·잠금없음HTTP400. 표준배포도구13검사/lib분석/필수회귀통과, Gradle315.6초,2303정리2304/2305유지. 첫실행중단뒤 원프로세스없음/공개4304/2305파일없음/잠금없음 확인후 같은도구 재개. 중복게시없음.

SQL20261030000001적용/마이그레이션원장등록·앱/서비스권한/트리거2개/스키마노출확인. MCP waterbe-mcp-80acfe301287cda5설치,20+1검사 및 실제STDIO시작/설명/미리보기/다섯매장저장작업읽기 확인. 현재Codex연결도 scale.work.close 호출가능. 기존사용자작업종료0/실제저울쓰기0. 원격Waterbe HEAD ac836fc는 origin/main보다2뒤이며 기존dirty파일 보존/대상소스해시가드·백업후설치, 강제Git갱신없음. 해당main차이에MCP실행코드차이없음.

증거: D:/codex-tmp/work-inbox-app-release-verified-20261030.json 및 work-inbox-rollout-evidence-20261030.json. 중앙 ~/.local/state/waterbe-mcp/work-inbox-deploy-20261030T130034Z 및 install-20261030T130036Z에 설치·프로토콜·DB·공개앱확인기록 보존. 실제폰설치/양폰실사용동기화 미확인. Git추가푸시/main병합없음. 이전미배포표시는 당시소스상태이며 이 추가기록이 최신배포상태다.

2026-10-30 최신 배포 확인: 앱2305/SQL20261030000001/MCP80acfe301287cda5 완료. 공통배포사건174aea3b-295d-537f-ac8f-7d114658a22f 중앙추가원장 stored, content_hash113105c82e6c77101e4660e19a833fcca3529967f967b9d26ecee93c0a719a7f. 클라우드 이력 전달은 기존 큐 대기이며 서버 도착을 단정하지 않음. 실폰 설치 미확인.
