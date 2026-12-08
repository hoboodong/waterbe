# 저울 라벨폼 읽기·쓰기 가능 여부

확인: 2026-12-04 19:48~19:50 KST. 사용자 요청은 저울에 저장된 라벨파일의 읽기·쓰기 지원 확인이다. 실제 저울 접속·라벨 전송·운영 설정 변경·배포는 하지 않았다.

## 결론

- 설치된 CAS CL-Works Pro의 `Cl5k.Label`에는 저울 라벨폼 읽기, 수신 데이터의 LFM 재구성, LFM에서 저울로 보내기 구현이 있다. 제조사 프로그램의 기능·통신 경로를 정적으로 확인했다.
- 앱의 기존 `CAS 51 시험`은 PC의 특정 LFM을 앱 편집기 배치로 가져온 시험본이다. 저울에 저장된 51번을 실시간으로 읽은 결과나 저울 쓰기 기능이 아니다.
- 조사한 CASPi Bluetooth 명령 계약에는 상품·문구·누계 명령만 있고 라벨폼 송수신 명령이 없다. 최신 원격 소스에서도 별도 구현을 찾지 못했다. 앱에서 저울 폼을 직접 읽고 쓰려면 CASPi와 앱 계약의 추가 구현이 필요하다.
- 매장 실저울의 펌웨어별 읽기 성공·쓰기 성공·재읽기 일치는 이번 조사에서 검증하지 않았다. 가능한 제조사 경로와 현장 검증 완료를 구별한다.

## 확인 원본

- Windows Waterbe fetch 성공: HEAD `cbe8dda`, origin/main `7603504`, 1 ahead / 0 behind. 기존 수정·미추적 156건을 보존했다.
- ThinkPad `/home/sdg/cascl5200`: HEAD `55ab424`, fetch 후 origin/main `430833d`, 0 ahead / 12 behind. 기존 수정이 있어 갱신하지 않고 `git show` / `git grep origin/main`으로 최신 소스도 대조했다. 소스 체크아웃을 매장 설치 버전으로 간주하지 않았다.
- 앱 작업본 `D:/codex-tmp/seacode-product-content-20261129`, HEAD `3a4f58f`, 조사 시작 시 clean. `lib/features/labels/editor/SPEC.md`의 CAS 51 범위 및 `lib/features/caspi`를 확인했다. SPEC의 과거 미배포 제목은 현재 공개 배포 여부의 근거로 사용하지 않았다.

## 제조사 설치본 증거

REA `inspect_managed_artifact`와 `inspect_managed_members`로 실행 없이 확인:

- 파일: `C:/CAS/CL-Works Pro/Cl5k.dll`, 338,432 bytes, assembly `1.0.0.24537`.
- SHA-256: `a670399841389a3d093707bc74a1ded4e4540b0c9d942417bd49d54fb894c77a`.
- MVID: `0fef2cab-1282-48a9-a28c-dbd1a902ec53`.
- 식별 Evidence: `ev_f624cdef7ac6f37f8792dd5d7912025ccb9e9ccaf7605e8cb3ed90a197670fe6`.
- `Cl5k.Label` 선택 Evidence: `ev_94d2f97cf86cbb8973582f448411875a04d10d2a8b01f7d4dfdd27389adffce0`; 선택 메타데이터/CIL 및 문자열 coverage complete. 기존 보존 증거와 동일하다.
- 원시 증거 보존 위치: `D:/codex-tmp/clworks-label-form-20261024-evidence.json`. 이번 확인에서 바이너리 SHA/MVID와 선택 Evidence ID가 같음을 재확인했다.

| 경로 | 확인한 구현 |
| --- | --- |
| 저울 → PC | `Make4Upload` (0x060000c9), 모델/버전 분기 및 `R57F...` / `R56F...` 요청 생성 |
| 수신 해석 | `Interprete4Upload` (0x060000ce) → `CheckRecvPacket`, `ParseBlockData`, `MakeLabelFile` |
| LFM 생성 | `MakeLabelFile` (0x060000d3), `.lblheader.` / `CAS` / `PTO` 헤더, 메모리 버퍼와 파일 저장 |
| PC → 저울 | `Make4Download` (0x060000c8), 파일 읽기, `W06F...0101/0102` 및 이미지 `0201/0202`, BCC 처리 |

토큰은 위 SHA/MVID에만 유효하다. 명령 문자열만으로 임의 패킷을 운영 저울에 보내지 않았다. PC LFM 헤더와 저울 전송 블록은 그대로 같은 파일 복사가 아니며 재구성/분할 처리 경로가 있다. 제조사 코드 존재는 모든 펌웨어에서 성공했다는 증거가 아니다.

이전 [라벨폼 분석](../plans/CL_WORKS_PRO_LABEL_FORM_REA_2026-10-24.md)과 [전체 라벨 시스템 분석](../plans/CL_WORKS_PRO_LABEL_SYSTEM_REA_2026-10-26.md)에 편집기 보내기/받아오기 진입점과 해당 버전의 51~99 전체 선택 범위를 기록했다. 이번 확인은 전 매장 번호 지원 규칙을 확정하지 않는다.

## 우리 시스템의 현재 경계와 다음 검증

CASPi `scale-data/tools/caspi_bluetooth.py`의 `ALLOWED_COMMANDS`는 `status`, `read_plu`, `collect_aggregate`, `operation_status`, `write_plu`, `reconcile_write`, `aggregate_day`, `read_text`, `write_text`, `reconcile_text`이다. ThinkPad 현재 작업본과 origin/main에서 동일했다. 최신 소스 `scale-data/tools`, `scale-data/tests`, `docs` 범위에 `read_label`, `write_label`, `label_form`, `labelform`, `R57F`, `R56F`, `W06F`, `.lfm` 검색 일치가 없었다. 이는 조사 범위의 소스 결과이며 매장 설치본을 직접 조사한 결과는 아니다.

진행 시 순서는 현재 51번 읽기·원본 보존 → 편집 전후 형식 검증 → 승인된 대상에 전송 → 전체 폼 재읽기 비교다. 폼 읽기부터 기존 CASPi 단일 저울 연결·잠금을 사용해야 한다. 결과는 기존 작업 ID/영수증 경로에 연결하며, 전송 접수만으로 적용 완료로 표시하지 않는다. 실패는 종료·기록하고 이후 재시도를 막지 않는 현재 공통 계약을 따른다.

실제 쓰기는 별도 구현과 시험 범위 확정 후 수행한다. 기존 상품의 라벨 참조번호와 폼 자체는 별도이며, 용지에 미리 인쇄된 로고/선까지 LFM에 있다고 가정하지 않는다.
