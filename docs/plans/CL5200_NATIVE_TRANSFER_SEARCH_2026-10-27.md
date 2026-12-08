# 저울 내부 복사·이동 원격 호출 확장 조사

사용자가 기존 읽기/쓰기 조합으로 우회하기 전에 저울 자체 기능 호출 방법을 찾도록 요청했다.
전체 값 복원 추적은 범위 밖이며, 앱 후속 구현은 이번 조사 동안 멈췄다.

## 조사에서 추가 확보한 것

1. 현재 설치된 CL-Works Pro의 PLU 타입 밖까지 추적했다.
   CommManager.AppCommManager의 GetRemoteControlData를 발견했지만 실제 호출은
   GetSendDataFromSourceData의 종류2032이고 AppSetting의 STORE_SLIDESHOW에 대응한다.
   내용은 파일/슬라이드쇼 자료 수집이며 PLU 복사·이동이나 키 입력 실행의 증거가 아니다.
   REA Evidence `ev_e9c6223291ac3c7739406db6f0038fcf97a6a3720a7e971eb4869d462980f14f`.
2. CAS 작성 CL5000 Network Manual을 확보했다. 공식 구 URL은404이며
   [유통사에 보존된 제조사 PDF](https://www.gousapos.com/pdf/CL5000%20Network%20Manual.pdf)를
   확인했다. 2005-07-12,74쪽으로 CL5200 현 펌웨어와 동일 규격을 보증하지 않는다.
   PDF26쪽은 개별/부서/전체 삭제를 설명한다. 복사/이동 명령 항목은 발견하지 못했다.
   일반 명령 C 및 debug 경로가 언급되지만 완전한 명령표가 없어 임의 명령을 만들지 않는다.
   공개 문서에 없음은 장비에 없음과 다르다.
3. [CAS 공식 지원](https://www.cas-usa.com/pages/support-1-manuals)의 CL-Works2.63.2
   ZIP을 다운로드했다. 설치/실행하지 않았다. MSI File 테이블을 읽기 전용으로 열고,
   CAB에서 CLInterpreter.dll,code02.dll,Code43.dll만 임시 폴더에 추출했다.
4. 구형 네이티브 CLInterpreter의 RunCommand export를 Ghidra/REA로 역분석했다.
   주소0x10001fb0은 내부0x1000a3b0을 호출하며, 내부는 `XOR EAX,EAX; RET 8`로
   상수0을 반환한다. 이 빌드의 이 진입점은 복사·이동 호출 경로로 쓸 근거가 없다.
   Evidence `ev_af6b516bfb63bb31c758f18f27c610f69d37a70060bcff55e24cb759b38fa494`,
   `ev_4d13e3602b888dec4e4d7d30dc4baa72c3b9e178cfb840e0d04a37b29e1e3c9d`.
5. 네이티브 문자열·참조를 추가 추적했다. C43F13 개별삭제는 재확인됐다.
   C41F09는 부서+PLU 단일 식별자를 넣는 경로이나 의미가 확정되지 않았다.
   원본·대상을 가진 복사 명령으로 추정하지 않는다. Code43.dll이라는 파일 이름도
   C43 명령 또는 내부 복사 지원의 증거가 아니다.
6. CAS 공식 지원 페이지는 펌웨어 다운로드를 인증된 딜러 계정에 한정한다고 안내한다.
   이번에 사용할 수 있는 인증된 펌웨어 원본은 확보하지 못했다. 인증 우회·장비 덤프·
   debug 모드 진입·저울 쓰기·삭제·재부팅·키 입력은 수행하지 않았다.

## 현재 판정과 남은 진입점

찾아야 할 기능은 여전히 **미확인**이다. 제조사 프로그램을 두 세대까지 확대해 분석했으나
PLU 내부 복사/이동의 원격 호출을 실제로 확인하지 못했다. 읽기/쓰기 조합으로 방향을
임의 확정하거나 저울 자체 기능 조사를 완료로 처리하지 않는다.

남은 유효 진입점은 해당 CL5200 펌웨어의 완전한 C/debug 명령표, 정식 SDK 또는
정당하게 확보된 해당 펌웨어의 명령 디스패처다. 원격 복사·이동을 수행하는 제조사 도구가
확보되면 비운영 대상에서 그 실행 패킷을 수집할 수 있지만 현재 그 도구도 미확보다.
지금 가진 문서·DLL만으로 임의 바이트를 실장비에 보내 확인하는 단계로 넘어가지 않는다.
제조사 문의는 발송하지 않았다.

로컬 증거 폴더: `D:/codex-tmp/plu-capabilities-20261027/`.
추가 파일: expanded-operation-candidates.json,remote-control-cil.txt,
CL5000-CAS-network-manual-2005.pdf,CL-Works-official-v2.63.2.zip,
clworks-legacy-static/file-map.json 및 modules/.
CLInterpreter SHA256 `6a18e04feee8b18b5cfccde58d240a078916e4f892561bc96f89fbccf19cd3ac`.
Network Manual SHA256 `a36aef22db5de65cba63d021bef196fbe3cd5578d2d0f12993c7d9b7bc149c0c`.

관련 범위·기존 기능: [PLU 사전 점검](PLU_TRANSFER_PRECHECK_2026-10-27.md).
