# 월계 저울 연결 이상 재발 확인

확인: 2026-11-13 13:27~13:30 KST. 사용자: 월계 저울 이상 알림 재발. Waterbe HEAD와 fetch 후 origin/main은 6f2eebda로 일치하며 기존 미커밋 변경은 보존했다.

## 실제 알림과 현재 응답

- 실제 Telegram 수락: 12:57:00 KST, `inc_6d656a73084c728f05047cbf60740d06e62f1227`. 월계 저울 연결 이상 알림. 이전 알림 재전송이 아니라 중앙 자동 전체 조회가 12:23:02, 12:56:37 두 번 실패해 새로 열린 사건이다.
- 중앙 worker는 active이며 13:21:52 heartbeat가 있다. 마지막 전체 조회 성공은 11:49:18, 76개. 최근 두 실패는 `controller backup exited with code 1` / `scale_refresh_connection_failed`다.
- 13:28:30 CASPi 정상 operation 입구 광고2 읽기 성공(BCC 확인), 앱 게시 성공. 실제 문구는 `* 포장재는 제거후 조리하세요.`로 바뀌어 있다. 이 점검에서 문구 쓰기는 하지 않았다. 작업 ID `aa62cdef-3d21-4fb1-a75f-c727c064a2ac`, receipt hash `2e3e1a0b619d34b515a6d3585c90b2caf50b3aebca3ce4eec1ea1bcd00d4ea13`.
- 동일 중앙 설치본 `scripts/cl5200.ps1 backup -Store wolgye2` 한 번으로 실제 실패를 재현했다. status 선행 검사 없이도 record sequence 1 읽기가 3회 모두 response timeout. 18.38초 뒤 exit1. 기존 전체 조회 경로의 실제 저수준 원인을 확인했으며 단순 상위 실패 코드만 보고 판단하지 않았다.
- 이어 CASPi 공통 `scale.product.read`로 같은 department1/record1을 읽어 13:30:17 성공(BCC/PLU1 확인), 앱 게시 성공. 읽기 elapsed_ms=16146.4라서 안정적인 저지연 정상 상태는 아니다. 작업 ID `aa62cdef-3d21-4fb1-a75f-c727c064a2ad`, receipt hash `ce09f6ec2d6420815c5cdd98f792b4da3884b54a1de7d58214f6ff6cdcdbc601`.
- Pi 서비스는 실행 중이며 폰 Bluetooth read_updates 응답과 누계 실제 수집 성공이 계속 있다. 다만 13:24~13:30 `read_feed_failed/ValueError`가 반복되며 13:30:15 누계 한 회 실패도 관측됐다. 기계 전체 불통 또는 완전 복구로 단정하지 않는다.

## 해석·미완료 범위

11:05~11:49 적용한 문구 실패 종료/새 시도/앱2321은 과거 실패 때문에 다음 수정을 막던 문제를 고쳤다. 전체 조회 연결 소유자 통합과 알림 회복 판정 개선은 설치 완료된 범위가 아니다. 여전히 중앙 controller TCP 조회와 CASPi 내부 조회 경로가 다르다.

이번 비교로 중앙 전체 조회의 첫 응답 timeout과 CASPi 개별 조회의 지연 성공을 확인했다. 동시에 연 동일 연결의 패킷 분석은 하지 않았으므로 두 경로 경합이나 펌웨어 세션 제한이 이번 두 알림의 확정 원인이라고 말하지 않는다. 전일 빠른 재연결 실패 실측과 함께 연결 수명/공유 잠금 경계를 조사해야 한다. 선행 status 제거만으로 해결된다는 가설은 이번 status 없는 backup 실패로 불충분하다.

필요 작업은 기존 연결 단일 관리 설계에 맞춘 중앙 전체 조회→CASPi 공통 실행기 통합, 조회/문구/누계/자동관측 연결 수명 통합, 저수준 오류 구분 보존, 단일 성공을 곧바로 안정 복구로 표시하지 않는 알림 판정이다. 이번 진단에서는 재시작·설정 변경·배포·알림 숨김·Telegram 발신·물리 쓰기를 하지 않았다. MCP 읽기 결과의 기존 앱 게시/작업 추적은 수행됐다.

## 원본

- 씽크패드 `/home/sdg/.local/state/waterbe-central/logs/worker-20261113.jsonl`
- 발신 증거 `/home/sdg/.local/state/waterbe-central/incident-handoff/pending/inc_6d656a73084c728f05047cbf60740d06e62f1227.json`
- 재현 stdout/stderr `/home/sdg/.local/state/waterbe-central/diagnostics/wolgye-alert-20261113/controller-read-test.json` (실패하여 전체 백업 생성 없음)
- CASPi systemd journal의 13:14~13:30 구간과 위 두 operation 영수증.
