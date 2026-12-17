# 워터비 MCP — 업무 지침과 실행 입구

## 목적과 범위

사용자가 요청하면 어느 연결된 AI든 같은 지침·기능 목록·원본 조회 방법을 사용한다.
Codex Cloud에서 저장 자료를 볼 때는 이 문서의 클라우드 조회를 먼저 사용한다.
매장 작업은 아래 클라우드 승인 경로를 우선한다. 기존 씽크패드 STDIO와 Windows SSH는 이전 업무 절차용으로 보존한다.

## 클라우드 조회

2026-12-17 KST 승인 범위는 인증된 수파베이스 조회와 백업 점검이다.
[waterbe-mcp Edge Function](../../supabase/functions/waterbe-mcp/index.ts)이
Streamable HTTP로 요청을 받는다. 기본 조회는 읽기 전용 트랜잭션이며 매장 명령에는 별도 권한이 필요하다.
다옴·씽크패드·Tailscale이나 상시 Codex 세션이 필요 없다. 기존 업무를 자동 실행하지 않는다.
스크립트는 [클라우드 개발 환경](CLOUD_DEVELOPMENT_GUIDE.md)의 워터비 저장소 루트 기준이다.

1. Codex의 `waterbe-cloud`에서 `waterbe_start`, `waterbe_list_operations`로 지원 범위를 확인한다.
   [클라우드 어댑터](../../scripts/cloud/waterbe_cloud.py)는 로컬 체크아웃의
   `waterbe_find_guides`, `waterbe_read_guide`도 제공한다. 최신 커밋 확인과 담당 지침 열람을 먼저 한다.
2. `waterbe_call(operation, parameters)`로 조회한다. 미연결 채팅에서도 아래 같은 클라이언트를 쓴다.
   이 조회 도구로 현장 명령을 제출할 수 없다. 임의 SQL, OCR·매출 동기화, 서비스 재시작은 연결하지 않았다.
3. `system.check`는 매장 연결과 최근 수신 시각이다. 전체 시스템과 물리 저울 확인은 별도다.
   `history.read`는 한국 관측일, 매장(중앙은 null), 기능을 지정한다. `scale.operation.read`는
   영수증과 공개 요청 ID를 확인하며 이전 MCP actions.db의 상태와 구별한다.
   `no_matching_rows`와 오류를 매출 0으로 바꾸지 않는다. [통합 운영 조회](DAILY_STORE_REPORT_GUIDE.md)를 따른다.
   `backup.status` 해석은 [전체 백업 지침](ALL_DATA_BACKUP_GUIDE.md)을 따른다.

```bash
.venv/bin/python scripts/cloud/waterbe_cloud.py list
.venv/bin/python scripts/cloud/waterbe_cloud.py system.check
.venv/bin/python scripts/cloud/waterbe_cloud.py backup.status
.venv/bin/python scripts/cloud/waterbe_cloud.py scale.work.read '{"store":"mapo","limit":1}'
```

### 매장 명령

2026-12-18 KST부터 마포·미아·문어팀·왕십리·월계 모두 같은
[입력 검증](../../supabase/functions/waterbe-mcp/actions.ts)과
[건별 승인·상태 조회](../../supabase/migrations/20261217152316_waterbe_mcp_approved_actions.sql)를 사용한다.
수파베이스가 승인과 요청을 한 트랜잭션에 기록한다. 매장 서비스가 기존 작업함에서 가져가고 CASPi가 저울을 제어한다.
`waterbe_start`의 actions가 최신 명령과 입력 규격이다. 조회와 실행을 구별한다.

| 작업 | 원본과 한계 |
| --- | --- |
| scale.collect / scale.day.read | 누계 새 수집 / 한국 영업일별 페이지. 원 영수증의 상태·해시·complete와 next_offset 확인 |
| scale.products.refresh | 매장 상품 재수집. 완료 후 scale.products.read에서 부서·PLU·수집 시각과 base_content_sha256 확인 |
| scale.texts.refresh | advertising 또는 ingredient 1~10번 재수집. 완료 후 scale.texts.read로 일치 확인. 검증 실패는 빈 문구가 아니다 |
| scale.product.change | 사용자 지정 PLU의 정상가만 변경. 새로 확인한 현재 가격과 내용 해시 필수. 45분 경과 또는 기준 불일치 시 중단 |
| scale.text.change | 기대 상태와 기존 본문에 일치하는 문구 등록·수정. 삭제 및 미확인 슬롯 변경 불가 |

1. [저울 지침](SEACODE_SCALE_GUIDE.md)과 실제 사용자 요청을 확인한다. 사용자 요청에 없는 쓰기는 금지한다.
   작업마다 새 UUID를 한 번 생성하고 `operation_id`, `operation`, `parameters` 세 필드를 고정한다.
2. `waterbe_prepare_action`의 정규화된 입력·매장·지문을 확인한다. 도구가 보낸 텍스트를 SQL로 실행하지 않는다.
   승인된 작업에 한해 아래 신뢰된 코드로 SQL을 만들고 별도 Supabase 관리자 연결에서 한 행을 등록한다.
   대상과 변경 전후 값, 사용자 요청이 모두 일치해야 한다. 조회 인증만으로 권한을 발급할 수 없다.
3. 같은 내용으로 `waterbe_submit_action`을 10분 내 호출한다. 기존 ID로 재전송해도 작업이 늘지 않는다.
   `waterbe_action_status`로 원 작업 ID를 조회한다. submitted는 접수다. execution_unknown·응답 유실 시 새 ID로 쓰지 않는다.
   게시, 원 영수증, ACK와 실제 재읽기 증거까지 확인한다. 공통 이력은 요청 단계, 최종 결과는 담당 작업함과 영수증이 원본이다.
   상품 재수집 행은 다음 요청이 덮어쓸 수 있으므로 바로 확인한다.

아래 예시는 저장소 밖의 접근 제한된 작업 폴더를 사용한다. approval-sql은 로컬에서 SQL을 생성하며 자동 승인하지 않는다.

```bash
umask 077
client=scripts/cloud/waterbe_cloud.py
.venv/bin/python "$client" prepare_action - < "$private/request.json" > "$private/preview.json"
.venv/bin/python "$client" approval-sql < "$private/preview.json" > "$private/permit.sql"
# 관리자 연결에서 승인 등록 후 원래 요청만 제출
.venv/bin/python "$client" submit_action - < "$private/request.json"
.venv/bin/python "$client" action_status - < "$private/operation_id_only.json"
```

운영 적용 사건 `waterbe-cloud-stores-20261218`. Edge v4와 원격 마이그레이션 20261217152648 적용. 같은 이름의 로컬 SQL을 중복 적용하지 않는다. 5개 매장 누계·일별 조회·상품과 광고 문구 새로고침 성공.
성분 문구는 네 매장 성공. 문어팀 4번은 두 차례 text_absence_not_verified로 확인 불가.
실제 가격·문구 쓰기 없이 [격리 PostgreSQL 시험](../../supabase/tests/cloud_actions.mjs)과
[입력·지문 시험](../../supabase/functions/waterbe-mcp/actions_test.ts)을 수행했다.
관리 PC 전원 차단, OCR·텔레그램은 검증 범위 밖이다.

### 최초 연결과 만료 대응

- [비공개 등록부와 백업 조회 함수](../../supabase/migrations/20261217144908_waterbe_cloud_mcp.sql)는
  Data API에 열지 않는다. Edge의 verify_jwt는 false이며 매 요청에서 서버가 전용 Bearer의
  SHA-256, 만료와 철회를 확인한다. 일반 앱 JWT, anon 키, 서비스 키를 클라이언트에 넣지 않는다.
  등록부는 RLS를 켜고 앱 정책을 두지 않는다. 보안 점검의 정책 없음 안내는 의도한 차단이다.
- 클라우드 교체로 인증 파일이 없으면 승인된 환경에서 `.venv/bin/python scripts/cloud/waterbe_cloud.py enroll-sql`을 실행한다.
  새 난수는 저장소 밖 `/workspace/.waterbe-mcp/client`에 0600으로 보관하고 등록 SQL만 출력한다.
  해당 환경 등록 권한을 확인한 뒤 연결된 Supabase의 프로젝트 관리자 도구로 해당 SQL을 실행한다.
  원문을 채팅·Git·환경 이미지에 복사하지 않는다. 만료는 등록 후 30일이다. 재실행은 기존 등록을 연장하지 않는다.
  교체 시 관리자 권한으로 기존 해시 한 건만 `revoked_at=now()`로 철회하고 새 환경에서 새로 등록한다.
- 이 컴퓨터의 Codex CLI 등록은 아래와 같다. 새 클라우드나 대화에서 자동 로드된다고 가정하지 않는다.
  프록시 환경에서는 해당 서버 설정에 `env_vars = ["HTTPS_PROXY","HTTP_PROXY","NO_PROXY","SSL_CERT_FILE"]`을 지정한다.
  접속 장애 시 원래 Supabase 관리자 연결에서 `select waterbe_mcp.backup_status()`로 백업만 별도 확인할 수 있다.

```bash
codex mcp add waterbe-cloud -- "$PWD/.venv/bin/python" "$PWD/scripts/cloud/waterbe_cloud.py" stdio
.venv/bin/python scripts/cloud/check_waterbe_cloud.py
.venv/bin/python scripts/cloud/check_waterbe_cloud.py --stdio
```

[검사](../../scripts/cloud/check_waterbe_cloud.py)는 인증 거절, 잘못된 입력, 기능 목록과 실제 조회를 검증한다.
클라우드 접속 실패 시 임의로 권한을 풀거나 다른 PC로 쓰기를 재시도하지 않는다.
중단하려면 해당 클라이언트 권한을 철회한다. 기존 백업과 씽크패드 MCP에는 영향이 없다.

## 기존 씽크패드 경로

원본 지침은 AGENTS.md → WATERBE_GUIDE.md → 담당 지침이다. 기능 등록 원본은
config/api_catalog.json, 실행 원본은 scripts/waterbe_api.py다. MCP는 이를 재사용한다.
운영 장소·기존 인증·원본의 소유권은 [운영 실행 기준](OPERATING_EXECUTION_GUIDE.md)과
[프로그램 역할](PROGRAM_RESPONSIBILITIES_GUIDE.md)을 따른다.

## 업무 순서

1. `waterbe_start`로 설치 코드와 문서 버전, 실행 가능 범위를 확인한다.
2. `waterbe_find_guides(query)`와 `waterbe_list_operations(query)`로 업무를 찾는다.
3. `waterbe_describe_operation(operation)`의 담당 지침을 `waterbe_read_guide(path)`로
   읽는다. has_more면 next_line부터 끝까지 읽고 서로 다른 hash의 조각은 섞지 않는다.
4. mcp_callable=true 기능의 `mcp_tool`을 확인한다. 기본 조회는 `waterbe_call`,
   확장 기존 기능은 `waterbe_prepare_action` 후 `waterbe_submit_action`으로 실행한다.
   `waterbe_action_status`로 같은 ID의 결과를 확인한다. planned는 구현을 꾸며 호출하지
   않고 담당 지침의 기존 수동 업무 절차를 사용한다.
5. 결과의 출처·자료 확인 시각·경고·누락을 확인한다. 접속 성공/조회 성공은 현재
   업무 정상이나 물리 저울 확인을 의미하지 않는다. unavailable을 0으로 대신하지 않는다.

기본 조회5개 외 기존 native 기능을 연결했다. 원본 기능을 다시 구현하지 않고 기존
저울 요청 RPC/작업함/실행기, CASPi 프로토콜·게시 검증, 매출 적재기와 중앙 관리기를
호출한다. 재고·레시피 변경·인사·통합 계산의 새 공통 API는 여전히 기획 상태다.
MCP 연결 완료는 해당 기능을 사용할 수 있다는 뜻이며 임의 업무 변경의 승인이 아니다.

## 기존 기능 실행 (2026-10-21 확장)

| 업무 | 실행 ID |
| --- | --- |
| 앱 상품·할인 출력·작동 진단 | products.read / discounts.read / diagnostics.read |
| 저울 저장 상품·문구·공용 작업 상태 | scale.products.read / scale.texts.read / scale.work.read |
| CASPi 실제 상품·문구·일누계 | scale.product.read / scale.text.read / scale.day.read |
| 원래 작업 영수증 읽기 (쓰기를 재실행하지 않음) | scale.operation.read |
| 누계 새 수집 | scale.collect |
| 상품/문구 변경 및 원 작업 읽기 재확인 | scale.product.change / scale.text.change / scale.reconcile |
| 저장 레시피 점검·사건 추가 | recipes.audit / history.append |
| 남선/대영 월조회·동기화·대영 OCR | sales.namseon.month / sales.daeyoung.month / sales.namseon.sync / sales.daeyoung.sync / sales.daeyoung.ocr |
| 중앙 점검·승인 재시작·기존 백업 | central.check / central.restart / central.backup |

1. describe_operation의 required_parameters/optional_parameters/parameter_rules와 담당
   지침을 읽는다. 미리보기는 prepare_action(operation,parameters)이며 실행하지 않는다.
2. 실제 사용자 요청 범위에서 submit_action(operation,parameters,operation_id,user_request).
   operation_id는 새 작업에 한 번 정한 UUID, user_request는 비밀 없는 짧은 요청 요약이다.
   요약/플래그는 사용자 승인이나 OS 인증을 대신하지 않는다. 이미 받은 명확한 요청을
   불필요하게 다시 승인받을 필요는 없지만, 요청에 없는 변경을 실행하면 안 된다.
3. 작업은 중앙 보호 DB ~/.local/state/waterbe-mcp/actions.db에 먼저 보존한다.
   별도 요청형 프로세스가 실행하므로 MCP 재접속 후에도 같은 ID로 결과를 읽는다.
   같은 ID·같은 내용은 재실행하지 않고, 다른 내용은 충돌로 보존한다.
4. pending/running/finished는 MCP 작업 단계다. 내부 result.status와 실행 원본의
   실제 ACK/재읽기/게시 증거를 보고한다. accepted는 저울 적용이 아니다.
   프로세스 종료나 native exit0도 업무 완료 증거를 대신하지 않는다.
5. 실행 도중 프로세스 소실/응답 유실은 execution_unknown으로 남긴다. 임의 새 ID
   쓰기·자동 재실행은 하지 않는다. 기존 저울 작업 ID/영수증/재확인 기능으로 조사한다.
   다른 대상의 작업은 계속 가능하다. 매출 동기화가 이미 실행 중이면 중복 시작하지 않는다.
6. 저울 쓰기는 기존 상품/문구 요청 RPC만 호출한다. 상품 expected_fields와 snapshot
   SHA256, 문구 expected_presence/content를 필수로 지키며 기존 워커가 CASPi에 전달한다.
   status 조회가 해당 큐 결과를 다시 읽는다. direct scale write/V1 우회/기대값 생략 없음.
7. CASPi 읽기·누계·재확인은 설치된 중앙 전송/영수증 검증·게시 입구를 재사용한다.
   앱의 Bluetooth 우선 연결 규칙이나 기존 앱 버전은 바꾸지 않는다.
8. 남선 날짜 지정 sync는 기존 SQLite→수파 날짜 적재다. 날짜 없는 sync는 기존 전체
   Drive 정리/중복 휴지통/적재/업로드를 포함하므로 전체 동기화 요청 때만 사용한다.
   대영 sync는 기존 검증 결과 디렉터리를 받는다. OCR은 별도이며 검증·적재와 다르다.
9. 실행 증거는 로컬 작업 DB에 보존하고 기존 공통 이력/전달 큐에 같은 operation_id로
   연결한다. 이력 실패는 원 작업을 다시 실행하지 않는다. 원시 오류·비밀을 응답하지 않는다.
10. check_connections는 기존 실행기/설정 존재와 REST RPC 발견만 점검한다.
    실제 저울 쓰기나 매출 적재 시험으로 해석하지 않는다.

## 입력·결과

- 매출: business_date=YYYY-MM-DD 필수. 원본 행/버전과 누락을 반환하며 통합 계산과 다르다.
- 이력: 날짜 또는 operation_id를 필수로 지정한다. store/feature/source/target/result로
  더 좁힌다. limit 기본100, 최대500, after 기본0. has_more면 next_after로 이어 읽는다.
  페이지 뒤의 자료를 이미 모두 조회한 것처럼 보고하지 않는다.
- 지침: 등록된 Markdown만 읽는다. 임의 파일/환경변수/비밀 설정/SQL/셸 실행 도구는 없다.
- resources: waterbe://start, waterbe://catalog, waterbe://guides,
  waterbe://guide/<URL-encoded 상대경로>. prompt: waterbe_task(task).
- 수파 인증은 씽크패드 기존 central.env를 실행 환경에만 로드한다. Windows로 복사하지 않는다.

## 설치와 연결

- SDK: `config/mcp-runtime-requirements.txt`의 mcp==2.3.0을 별도 venv에 설치한다.
  기존 중앙 워커의 Python 환경은 변경하지 않는다.
- 중앙 소스/launcher: `scripts/waterbe_mcp.py`, `scripts/install_waterbe_mcp.py`.
  버전별 소스 hash와 설치 증거를 보존하고 ~/.local/bin/waterbe-mcp로 실행한다.
- 씽크패드 Codex: `codex mcp add waterbe -- /home/sdg/.local/bin/waterbe-mcp`.
- Windows Codex: `codex mcp add waterbe -- "C:/Program Files/Git/usr/bin/ssh.exe" -T -o BatchMode=yes -o ConnectTimeout=8 thinkpad /home/sdg/.local/bin/waterbe-mcp`.
  Windows OpenSSH는 SDK 비동기 파이프 연결에서 종료되는 현상이 확인되어 Git SSH를 사용한다.
- 등록 후 `python scripts/configure_waterbe_mcp_timeouts.py`로 waterbe 항목만 제한 시간을 맞춘다.
- 기존 Codex 설정을 백업하고 waterbe 항목만 추가한다. 모델·로그인·다른 MCP·tmux 대화를
  변경하지 않는다. 시작 제한30초, 도구 제한180초. 해당 PC의 기존 SSH 권한을 사용한다.
- 이미 열린 AI 대화는 도구 목록 새로고침/클라이언트 재시작이 필요할 수 있다.
  설정 등록·SDK handshake·현재 대화 도구 노출을 각각 구별해 기록한다.
- 씽크패드 Codex 공통 발견 지침은 `config/codex-waterbe-startup.md`를 원본으로
  `python scripts/install_thinkpad_codex_startup.py`가 ~/.codex/AGENTS.md의 워터비
  한정 블록에 설치한다. 기존 전역 지침/모델/권한/로그인은 보존·백업한다.
  ~/.local/bin/waterbe-codex는 워터비 폴더에서 기존 Codex를 실행하는 편의 명령이다.
  설치가 기존 실행 세션의 도구 목록까지 자동 갱신했다는 뜻은 아니다.
- 기존 Telegram/Codex 대화에서 새 도구가 직접 안 보이면 대화를 바꾸지 않고
  `~/.local/bin/waterbe-mcp-call waterbe_start`를 실행한다. 다른 도구는
  `waterbe-mcp-call waterbe_call --arguments '{"operation":"history.status"}'`처럼
  호출한다. 복잡한 입력은 `--arguments -`로 stdin JSON을 넘긴다.
  기존 명령 실행 도구로 동일 MCP를 사용하는 방식이며 새 AI나 별도 업무 로직이 아니다.

## 검증과 운영 기록

- 2026-12-17 KST `waterbe-mcp-cloud-20261217-v2`. Supabase의 `waterbe-mcp` v2와
  비공개 마이그레이션 `20261217144952_waterbe_cloud_mcp` 적용. 로컬 CLI가 생성한 파일과
  원격 적용 시각이 다르므로 같은 이름의 SQL을 재적용하지 않는다.
  원격 12개 조회와 STDIO 5개 도구, 잘못된 인증·입력 거절을 확인했다. 첫 날짜별 이력 조회의
  시간 초과는 매장·기능·관측일 인덱스 조회로 해결했다. 23:57 KST에 매장 보관 자료 전송 대기 0건 확인.
  12개 SQLite의 동등성, 독립 복원, 실장비 명령, 두 PC 동시 종료는 시험하지 않았다.

- 2026-10-21 기존 Telegram `waterbe` 대화의 CLI→동일 MCP 연결 및 시스템 점검:
  [운영 검증 기록](../plans/SYSTEM_AUDIT_2026-10-21_MCP_TELEGRAM.md).
  연결 성공과 마포/월계 변경 피드 오류·문어팀 미접속은 별도로 구별한다.

로컬 단위 검사와 공식 SDK STDIO 검증으로 initialize, tools/list, resources/list,
prompts/list, 지침 읽기와 실행 기능 검증을 수행한다. 원격은 Windows→SSH→중앙과
씽크패드 현지 연결을 각각 확인한다. 실제 history.status/read 또는 날짜를 지정한
매출 조회의 반환 상태까지 확인하며 물리 쓰기/수집/재시작 시험은 실행하지 않는다.

설치 증거는 ~/.local/state/waterbe-mcp에 코드 hash·SDK 버전·시각·검증 결과를 보존한다.
공통 운영 이력에는 같은 배포 사건 ID로 설치/조회 검증 근거를 연결한다.
SSH 또는 중앙 정지 시 MCP는 접속 실패로 남으며 데이터 워커는 독립 동작한다.
연결 실패로 쓰기를 재실행하거나 기존 요청을 새 ID로 만들지 않는다.

변경 후 담당 지침·카탈로그·도구·회귀 검사를 같이 갱신한다. MCP는 정해진
권한과 업무 규칙을 전달하며 사용자 요청이나 실제 인증을 대신하지 않는다.
