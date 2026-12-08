# CASPi 단절 복구 보강 적용

사건 `caspi-recovery-20261027-r1`. 사용자 요청: 통신 복구·저장 작업 재개·인터페이스 단순화.
앱 공개 배포는 보류, CASPi 공통 릴리스 보강은 적용 범위. 운영 저울 검증용 쓰기는 하지 않았다.
미아 상품명 실제 변경은 [별도 복구 기록](MIA_PLU29_RECOVERY_2026-10-27.md)을 따른다.

## 결과

다섯 매장 공통10파일 `caspi-20261027-resume-r1` 일치 및 설정 보존 확인.
실제 hello의 can_resume_not_found=true, 매장/장비 ID 확인. PLU1·성분1·광고1·저장 일누계
첫 페이지를 매장마다 조회하여 총20건의 실제 영수증 식별·해시와 해당 BCC/자료 증거를 검사했다.
전체 누계를 새로 수집한 결과나 모든 상품/문구 전수 검증은 아니다.

| 매장 | 적용 시각 KST | 코드/설정/feed 백업 |
| --- | --- | --- |
| 미아 |18:36:48| /var/backups/caspi/common-20261027T093424Z |
| 마포 |18:41:31| /var/backups/caspi/common-20261027T093925Z |
| 월계 |18:44:08| /var/backups/caspi/common-20261027T094225Z |
| 왕십리 |18:46:42| /var/backups/caspi/common-20261027T094423Z |
| 문어팀 |18:47:48| /var/backups/caspi/common-20261027T094716Z |

기존20261022-r1과 다른 공통 파일은 caspi_bluetooth.py hello 선택 capability 한 줄뿐이다.
SHA256 `09d73662235dcff4d9b11d4725becbe428a0b6b05b456ed2fdd09845f4e52040`.
기존 단일 실행자/영속 PK 선점/충돌·불명확 결과/원본 영수증/백업·ACK·재읽기는 보존한다.

## 설치 보호와 도구 보완

미아 첫 설치는3.8GiB 이력을 scale lock 안에서 검사해 장시간 대기했다.
서비스 정지·파일 교체 전에 해당 installer만 중단, 기존 CASPi active/시작시각 유지 확인.
그때 만든 백업 `/var/backups/caspi/common-20261027T093003Z`도 보존했다.
도구는 잠금 밖 SQLite snapshot으로 기존 미완료 쓰기를 검사하고 rowid watermark를 저장하도록 수정했다.
잠금 안에서는 이후 새 claim만5초 한도로 확인한다. 기존 이력 스캔180초/lock 대기30초 유한 제한,
active write 발견/검사 불명확 시 적용하지 않는다. 코드 원본은 CAS scripts/caspi_common_release.py,
추가 회귀2개 포함8개 테스트 통과. 운영은 r3 installer로 적용했다.

## 앱 소스와 호환

작업본 `D:/codex-tmp/seacode-caspi-changes-20261024`, 기준a828c26/origin main f881842 포함.
소스/담당 파일은 해당 작업본 docs/CASPI_RECOVERY_2026-10-27.md.

- stale 연결 해제, native dispatch 전후 증거, 재접속/조회3회와250/500ms backoff.
- 같은 장비·같은 ID·검증된 not_found·선택 capability에서만1회 재개.
- execution_device_id/resume_attempts 영속 저장. 즉시 재개/앱 재시작 뒤 큐 재개가 같은 예산 공유.
  전송 전 저장, 저장소3종의 불변 요청·장비·예산 감소 가드. 실패/완료 저장도 예산 보존.
- 자동 재확인 ID도 원 작업에 영속 연결해 needs_review 반복 조회가 새 재확인 작업을 계속 만들지 않음.
- 장비 ID 없는 구 작업/구 Pi/불명확·실패/소진 예산은 자동 쓰기 금지. 일반 재확인은 읽기 전용.
- Android 연결20초, 상태30초, 상품·문구180초, 전체 누계7200초 실제 socket 종료 제한.
  Activity 종료시 요청 executor와 timeout scheduler 모두 종료.
- 앱 공개 배포·설치·커밋/푸시 없음. 구 앱의 기존 요청/응답은 유지된다.

최종 CASPi Flutter140건 통과(문어팀 실제 성분/광고 영수증 소비자 검사 포함, skip0),
관련 분석 No issues, Android Kotlin 컴파일 성공. CAS Bluetooth21+경합1+installer8건 통과.
기존 공통 계약 fixture 동일 SHA e26d7e0c87adccc6dc4fee0024821e8f894fef3e623a5d00806f38963770c3c5.
UI는 별도 담당54개 회귀 및 위젯 렌더를 완료했다. [UI 통합 기록](SCALE_INTERFACE_RECOVERY_2026-10-27.md).

## 감시·중앙 연결

18:50:24KST 씽크패드 코드 감시:모두 version_status=matching,
runtime_status=expected_process_after_files, boot_enabled=true. 메모리 자체 증명/실폰 증명은 아니다.
기존 launcher를 백업하고 동일 검사 코드에 CASPi 기대 baseline만 바꾼 새 불변 검사본
`/home/sdg/.local/lib/waterbe-versions-e18d84fc38ecb577`으로 연결했다.
기존30분 timer/중앙 워커/네트워크 설정은 유지했다. 중앙 supervisor target-recovery-r2 교체 없음.
미아 PLU29 중앙 재읽기·게시도 성공(110b6d09-dc59-4010-a882-5d0811237d88), 실제 명태곤이 값 유지.

공통 이력:source deployment/event_id=operation_id `caspi-recovery-20261027-r1`,
서버 sequence249644 / received_at18:52:05KST. 기존 history.append 내구성 큐와 서버 재조회로 확인.
로컬 content hash `92fbd41f78cbc7226fd506db0867cf8a9afd48954dd775a19bb399c78c2fb525`.

## 원본 증거와 한계

배포 stage/사전 hash/읽기 영수증20건/감시 보고서:
`D:/codex-tmp/caspi-resume-20261027-r1`.
acceptance-summary.json에는20건의 원 작업 ID와 원 receipt_hash가 있다. 원본은 각 Pi ledger에도 보존된다.
대표 PLU 읽기 ID:미아 a983abd8-3095-4462-a250-ce5a973fa1b0,
마포318d40d8-1ccd-48bb-965f-bc6b156fdbaf,월계3e453117-6593-476a-99cb-9ccc18392130,
왕십리5d3943e9-82c7-4b99-aedd-e3e7182fb9c7,문어64dbfce7-2365-4d21-a572-7d9f769e96e9.

물리 휴대폰 단절/재접속/쓰기·두 폰의 화면 수신은 미검증이다. 앱을 배포하지 않아 기존 설치 폰에는
새 앱 복구/UI 변경이 적용되지 않았다. 문어팀 성분4 과거E95는 이번1번 표본 조회로 해결됐다고 하지 않는다.
Pi 코드 적용/표본 읽기/앱 소스 검증과 실폰 종단 검증을 구별한다.
