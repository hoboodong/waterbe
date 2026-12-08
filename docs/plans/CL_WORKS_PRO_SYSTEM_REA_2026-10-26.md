# CL Works Pro 전체 시스템 구조 분석

2026-10-26. 사용자 요청: 라벨 편집기에 한정하지 않고 전체 시스템 분석.
설치 배포 바이너리를 REA 관리 코드/CIL 분석기로 조사했다. 이전 동일 해시의 증거도 재사용했다.
분석 대상 프로그램·저울 통신은 실행하지 않았고 운영 DB/설정/저울값은 변경하지 않았다.
상시 워커·배포·커밋·푸시 없음. Waterbe fetch 성공, HEAD=origin/main4091c8d, 기존 dirty 보존.

## 전체 시스템의 성격

CL Works Pro는 PC의 상품/공통자료 DB와 개별 파일을 편집하고,
여러 모델의 저울에 전송하거나 저울의 자료·누계를 받아오는 Windows 관리 프로그램 묶음이다.
상품관리, 참조자료관리, 키패드/이미지, 장비설정, 누계/거래, 라벨폼이 공통 통신 관리층을 사용한다.
확인한 주요 경로는 작업 화면·PC 저장·장비 전송이 분리돼 있다.
모든 기능이 자동 실시간 동기화되는 시스템이라고 판단할 근거는 확보하지 않았다.

```mermaid
flowchart TD
    L[CLLauncher: DB 버전 확인·업데이트] --> A[CL Works Pro 메인]
    C[AppSetting: DB·필드·장비·표시 기준] --> A
    DB[(PC 상품·설정·누계 DB)] <--> M[DBManager]
    M <--> A
    X[Excel·CSV·텍스트 입출력 / 구 DB 변환] <--> A
    A --> W[상품·문구·키패드·설정·누계 작업 화면]
    W <--> T[CommManager: 대상·진행·결과·다음 작업]
    E[LabelEditor: LFM 라벨폼] <--> T
    T <--> CC[CasComm: 공통 장비 통신 입구]
    CC <--> P[Cl5k·Cl5kJr·Cl5k2·Cl8k: 모델별 데이터/프로토콜]
    CC <--> IO[CasEth·CasRs·CasFTP·CasHTTP: 전송 수단]
    IO <--> S[저울]
```

이 그림은 정적으로 확인한 책임 관계의 요약이다. 모델/데이터 종류에 따라 경로가 달라지며,
모든 통신이 동일한 프로토콜과 전송 수단 조합을 사용하는 것은 아니다.

## 구성 요소별 책임과 확인 수준

| 영역 | 구성 | 확인한 책임 | 확인 한계 |
| --- | --- | --- | --- |
| 시작/환경 | CLLauncher.exe, AppSetting.dll | DB 버전 확인, 업데이트, 메인 시작, 설정·필드·저울목록 준비 | 현재 사용자 설정으로 실제 시작하지 않음 |
| 업무 화면 | CL-Works Pro.exe | 상품, 공통자료, 매장자료, 키패드, 장비설정, 누계와 전송 진입 | 선택 타입 조사, 모든 화면/분기 완전 분석 아님 |
| PC 저장 | DBManager.dll | OLE DB/ODBC 열기·조회·갱신·트랜잭션 API | 실제 선택 DB/전체 쿼리/모든 저장 원자성 미검증 |
| 구 자료 변환 | DBConverter.dll | 구DB/누계DB 필드 매칭, 형 변환, 신규 DataRow 구성, DB 저장 | 전체 변환 정확도·예외 케이스 미시험 |
| 파일 입출력 | ExcelManager.dll, 메인 CSV/Text 처리 | 열 매칭·자료 변환·가져오기/내보내기 | Excel COM/OLE DB 경로 존재, 실제 설치환경 호환 미시험 |
| 전송 작업 관리 | CommManager.dll | 전송 자료 구성, 대상/진행률, 수신·상태 callback, 다음 작업 | 내구성 큐·재시작 복구·실패 격리 전체 미확인 |
| 모델 공통 입구 | CasComm.dll | 저울정보/송수신 버퍼 관리, 모델 해석기 호출 | 모든 모델의 실행 지원 미검증 |
| 모델별 규칙 | Cl5k/Cl5kJr/Cl5k2/Cl8k.dll, CasLib.dll | PLU·문구·설정·누계·거래 자료형, 패킷 생성/해석 | Cl5k 중심 기존 심층 조사. 모든 모델 모든 필드 미해석 |
| 통신 수단 | CasEth/CasRs/CasFTP/CasHTTP.dll | 소켓·시리얼·파일전송·HTTP 요청/응답 | 설치됐다는 사실과 현장 특정 모델 사용을 구별 |
| 라벨 모양 | LabelEditor.exe, CasPrtRender.dll, 글꼴/이미지, LFM | 편집/저장, CAS 렌더 미리보기, 폼 전송 | 실물 정확도·전송 왕복 전체 미검증 |
| 별도 네이티브 | CLReporter.exe, CASSERVER.dll | PE/x86·비관리 바이너리라는 점 식별 | 이름만으로 보고/서버의 상세 역할·상시 실행 단정 안 함 |

## 시스템이 관리하는 자료

1. 상품 PLU: 상품명·유형·가격·단위·라벨/문구 참조 등.
2. 공통 참조자료: 부문·그룹·세금·성분문구·광고문구·원산지·용기무게·할인·바코드·영양·이력 관련자료.
3. 매장자료: 매장/점원/고객, 스크롤문구·스캐너 매핑, 이미지/동영상 등 모델별 자료.
4. 키패드: 상품 단축키·기능키·페이지·카테고리·키 모양/이미지. 모델별 키패드 구성이 다름.
5. 장비설정: 파라미터와 날짜/시간 동기화. 상품 자료와 별도 작업.
6. 누계/거래: 저울/상품/점원/부문/그룹/시간/세금 구분 및 버전별 거래 자료형.
7. 라벨폼: 상품 내용과 별도로 저장·전송하는 배치 양식.

기능별 UI/타입/호출이 있다는 사실과 현장 CL-5200의 지원 범위는 다르다.

## 자료 흐름

### 시작과 DB 업데이트

CLLauncher `DoUpdates → DBUpdate`는 AppSetting의 환경과 DB 정보를 읽고
`IsUpdateRequired → DoUpdateDB`로 이어진다. `UpdateDBProcess`에는
`BackupMDBFile → ApplyQuery → SetDBVersion` 및 `RestoreBackupMDBFile` 호출이 있다.
백업/복원 메서드의 File.Copy/Delete/Move도 CIL에서 확인했다.
이는 복구 구현 경로가 있다는 근거이며 모든 실패에서 복구가 성공한다는 증명은 아니다.
`RunMainApplication`은 Process.Start를 사용해 메인 프로그램을 시작한다.
자동 소프트웨어 다운로드·온라인 업데이트를 이 경로만으로 주장하지 않는다.

### 상품을 편집하고 보내는 과정

```text
PC DB 읽기 → 화면 DataTable/DataRow 편집 → PC 저장
                                 └→ 보낼 자료 생성 → 대상 저울 선택/전송
```

기존 조사에서 `frmPLU.ProcSavePLUData`는 DataRow의 추가/수정/삭제를 DB에 반영하고,
`ProcStartPLUDownload`는 `MakeDownloadPLUData/MakePLUData → SendTransDataToScale`로 간다.
PC 저장 성공은 실제 저울 저장·재읽기 일치가 아니다.

`frmMultiDown.MakeDownloadData`는 DB에서 선택된 종류를 읽어 PLU/부문/그룹/세금/문구/
원산지/영양/매장/점원 등 각각의 Make*Data로 구성한다. 이 일괄 전송이
참조 무결성·일괄 트랜잭션·불명확한 쓰기의 안전한 재전송을 보장하는지는 미확인이다.

### 저울에서 자료를 받는 과정

```text
읽기 요청 → 모델별 응답 해석 → CommManager callback
 → 메인 화면 분배 → 업무 화면의 수신값 반영 → PC 저장은 별도
```

수신 선택창의 update/replace 경로와 DataRow 갱신/추가/삭제 분기가 있다.
조건 전체를 해석하기 전에는 항상 병합이라거나 항상 덮어쓰기라고 하지 않는다.

### 키패드·이미지·파라미터

- 키패드는 상품 DB를 조회해 키와 연결하지만 편집/파일 저장/장비 전송은 별도 경로다.
  `SaveKeyPadFile → SerializeKeyPadDataFile`, `LoadKeyPadFile → DeserializeKeyPadDataFile` 확인.
  `TransmitKeypadV2`는 카테고리/페이지 상태를 반영하고 이미지 전송자료를 만든 뒤 공통 전송으로 보낸다.
- `frmParameter`는 파일에서 설정목록/값을 읽고, `SaveValueFile`은 INI 쓰기,
  `StartParameterDownload/Upload`는 공통 전송을 사용한다.
- `frmDateTimeSynchronization`의 `StartDateTimeSyncDownload/UploadAll`도 같은 전송 입구를 사용한다.
- 동영상 `frmStoreMovie`도 DB 저장과 `MakeMovieData → SendTransDataToScale`이 분리된다.

### 통신 경로

- CasEth: 비동기 소켓·수신 callback. 기본 생성자3초/3회 재시도와 백업 바이트 재송신 확인.
  외부 인자로 설정하는 생성자도 있어 현재 설정을3초/3회라고 단정하지 않는다.
- CasFTP `SendDataToScale`: 자료의 파일명·도착 폴더를 정하고 Put/Get/Delete 경로 호출.
- CasHTTP `ProcUpload`: GET 경로, `ProcDownloadData`: POST/PUT 및 데이터종류별 분기.
  multipart 전송은 WebRequest의 요청 스트림·응답 코드를 사용한다. CL8000LoginInfo가 있지만
  이 이름만으로 모든 모델이 HTTP 또는 특정 인증방식을 사용한다고 하지 않는다.
- 모델별 어댑터가 있어 PC쪽 업무를 저울별 패킷·파일·HTTP 자료로 바꾼다.

### 누계와 거래

누계는 화면 조회·PC 이력 저장·PC 자료 삭제·저울 초기화가 각각 다르다.
상품 누계의 판매/라벨/사전포장 및 횟수/낱개수/중량/금액도 분리돼 있다.
시간별 누계에는 조사한 경로상 PLU번호가 없어 상품별 시간표와 같지 않다.
거래 V1/V3/V4/V9 자료형은 있으나 현장 펌웨어의 실시간 전송/소급 복구는 미검증이다.
자세한 필드/배율 한계는 기존 전체 프로그램 분석을 따른다.

## 설계에서 보이는 특징과 한계

- 공통 전송 입구와 모델별 변환/전송 수단 분리가 명확하다.
- 상품과 참조문구, 상품이 가리키는 라벨번호와 실제 라벨폼은 별도 원본이다.
- 작업 화면은 DataTable/DataRow 중심이며 저장/가져오기/변환 작업은 PC 로컬 처리 비중이 크다.
- 로그인/사용자/메뉴사용정보 화면과 DB경로가 있으나 인증 강도·권한 우회 가능성은 평가하지 않았다.
- 재시도/진행창이 있는 것과 사건별 내구성 큐·재시작 복구·ACK/전필드 재읽기 보장은 다르다.
- 이 구조를 그대로 시코드에 복제한다는 제안은 아니다. 모바일 성능과 CASPi의 검증 계약은 유지한다.

## 분석 범위와 남은 질문

| 질문 | 상태 |
| --- | --- |
| 프로그램 구성/핵심 자료 흐름/저장·전송 책임 | 기존+이번 CIL 호출로 확인 |
| 시작/DB 갱신/구DB 변환/Excel·키패드·파라미터 연결 | 이번에 보강 |
| 라벨폼·렌더 경로 | 10/24 기존 증거 재사용, 파일 해시 일치 |
| 모든 장비모델·옵션·실제 UI 조합 | 미완료 |
| 모든 DB테이블/쿼리·덮어쓰기/복원 원자성 | 미완료, 운영 DB 미조회 |
| CASSERVER/CLReporter 네이티브 내부 상세 | 미완료. CLReporter native overview 도중 도구 세션 갱신으로 결과 미확보, 재연결 후 native session은 닫힌 상태 확인 |
| 자동화·실시간 수집·재시작 후 복구 전체 | 미완료. 존재/부재 단정 안 함 |
| 실제 장비 ACK/재읽기/통신 실패 격리 | 이번에 실행하지 않음 |

따라서 전체 **구성/작동 지도 분석**이며 모든 함수·바이트 규격과 현장 동작의 완전 분석은 아니다.

## 증거와 재현

- 설치 위치 `C:/CAS/CL-Works Pro/`, 메인1.2.54.24540/x86/.NET Framework4.5,
  SHA256 `195381f463d29eff93b7867c7062a07da64ee4fbe47b956f7cdc2343c65ce49d`.
- 기존 상품/문구/DB/누계/통신: [전체 프로그램 분석](CL_WORKS_PRO_REA_2026-10-21.md).
- 기존 라벨: [라벨폼](CL_WORKS_PRO_LABEL_FORM_REA_2026-10-24.md),
  [렌더 정확도](CL_WORKS_PRO_RENDER_ACCURACY_REA_2026-10-24.md).
- 이번 원시 묶음 `D:/codex-tmp/clworks-system-20261026-stage2.json`, 60records/13,677,209bytes.
  같은 세션의4Barcode 증거도 포함. 원본 REA bundle을 편집하지 않고 보존했다.
  핵심 신규 parent Evidence는 다음과 같다.

| 범위 | Evidence ID |
| --- | --- |
| 추가 메인11타입/645메서드 | ev_e15be83f0db87e07b1e5962a838f249fadbf87163f57449b04b19834cd9732ad |
| CLLauncher/DBUpdate 전체 | ev_c42d22b86fb4bc21d8bac1286a9af5dc4c80e50a325e64af056f8c713ac0e2c7 |
| DBConverter 전체 | ev_14f233bb174969b71bf6c093d10cf228433a2301cd1832c5b65e92ff125dc6d3 |
| ExcelManager 전체 | ev_bf9b5b07da0da5e69a17eca6c07cb93ddb82bc1a618d5b046ebaf98ec44ceb43 |
| CasFTP 전체 | ev_eb02131ea453eedb13490613cf3bf7e4fada796e2ee6ff95fb4ce9787ede374c |
| CasHTTP 전체 | ev_b8161d69fedea0c68663ada66d13c128acf30f23c02071dce6fc239a23b889d3 |
| CLReporter 비관리 식별 | ev_e83de758cd658404b1bbca6bc1ab17867e9f5d2fee4afdbbdf1c056c3883ef6e |
| CASSERVER 비관리 식별 | ev_570a51d22f66b684c27dee39876e01d6732a6694bcc4006221e8ff344005414e |

원시 묶음에서 각 모듈 SHA256/MVID·메타데이터 토큰을 대조한다.
ExcelManager의 user_strings 두 항목은 ECMA terminal flag 차이로 partial이며 읽힌 문자열은 보존됨.
선택 타입 CIL coverage complete는 전체 프로그램/런타임 완전성을 뜻하지 않는다.
정적 관찰을 실제 실행 성공으로 바꾸어 보고하지 않는다.
