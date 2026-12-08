# 중앙 반복 조회 저장 축소 — 2026-10-27

사용자 기준: 변화 없는 반복 조회 전체를 이력으로 쌓지 않는다.

- 19:19 KST 중앙 receipt-state.sqlite3 약 8.26GB, free pages 0.
  백업이 아니라 원본 관측 이력이다. 디스크 여유139GiB.
- 자동 상품/성분/광고 관측은 매장+대상+내용 해시로 최초 값과 직전 값에서
  달라진 이력만 저장한다. A→B→A 모두 보존한다.
- 작은 retained_observation으로 최신 커서를 갱신한다. 이력·해시·수신
  커서는 같은 트랜잭션이다. 수파 게시와 로컬 보존을 분리하며 게시 실패 시
  커서는 전진하지 않는다.
- 실패/불완전/격리, 명시적 앱 작업과 누계 원본은 보존한다.
  누계 관측 및 Pi 자체 ledger의 중복 축소는 이번에 변경하지 않았다.
- 중앙 실행본 /home/sdg/.local/lib/cas-receipt-change-history-20261027,
  zzz-change-history.conf로 다음 oneshot부터 적용. 기존 작업 중단 없음.
- 회귀16개 통과. 중앙 실제 실행 succeeded, backlog/failures 없음.
- 설치 감시 기준은 기존 유효한 설치 baseline에서 해당 컴포넌트만 갱신.
  ThinkPad canonical config/program_versions.json은 JSON 파싱 실패 상태로
  발견했으며 덮어쓰지 않았다. 설치 기준과 구별한다.
- 기존 8.26GB 과거 기록은 아직 정리하지 않았다. 과거 중복 제거와
  디스크 반환은 보존 증거 검증을 포함하는 별도 작업이다.
- 코드 작업본 D:/codex-tmp/cas-central-retry-20261027,
  기준0ee77e256c01ad4d03345570959629c1dfc89db0. 커밋/푸시 없음.
