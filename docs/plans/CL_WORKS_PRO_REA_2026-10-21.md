# CL Works Pro REA 정적 분석 — 2026-10-21

2026-10-26 전체 프로그램 구성·시작/DB업데이트·파일입출력·키패드/설정·통신수단 보강은
[전체 시스템 구조 분석](CL_WORKS_PRO_SYSTEM_REA_2026-10-26.md)을 따른다.

2026-10-24 라벨폼 후속 조사는 [라벨폼 기능 분석](CL_WORKS_PRO_LABEL_FORM_REA_2026-10-24.md)을 따른다.

## 범위

사용자 요청으로 설치된 배포 바이너리를 REA 6.5.0의 관리 코드 정적 분석기로 조사했다.
프로그램 실행, 저울 접속, 패킷 송신, 운영 데이터 수정은 하지 않았다.
원본 C# 복원이나 모든 기능 분석 완료가 아니라 구조·통신 경계의 1차 분석이다.

## 대상과 증거

설치 경로 `C:/CAS/CL-Works Pro/`.

| 대상 | 관찰 | REA Evidence |
| --- | --- | --- |
| CL-Works Pro.exe | 버전 1.2.54.24540, x86 CIL, .NET Framework 4.5, 376 TypeDef/5538 MethodDef | ev_a2637a36e3c9bdd4ff84450c5a03429089241896aea8f7f2844384a099ac21ec |
| CommManager.dll | 전송 단계·송수신 처리·상품/문구 데이터 변환 메서드 | ev_b5f14f3ec32733eafb09de0e25d8fb9bda0472ffc7fafd2452348523aafac84b |
| Cl5k.dll | 모델 계열별 데이터 해석, 54형식/695메서드 | ev_42e4ab5b7819ca1c5ec058406ffc87d7e1402b410886faecc73a5357c93b93eb |
| CasComm.dll | Scales.SendDataToScale에서 LibCl5k.GenerateSendData 호출 관찰 | ev_22fbaf146130ff8afea9ad08c64b170efff29c2bac17e5b738493ef0a90c57ef |
| CasEth.dll | 비동기 소켓, 타임아웃·재전송 경로 | ev_951a3fd761cfda5b8b0a1718d7b4c65a49e86bf42a93ba53d695c7d99a08c911 |
| Cl5k 선택 형식 | PLU/성분/광고/누계/거래 메서드와 CIL 앵커 | ev_16deb4f74074743286e263c4f7f564fe8ac176f88fc87f9da9946bf63baae163 |

EXE SHA256 `195381f463d29eff93b7867c7062a07da64ee4fbe47b956f7cdc2343c65ce49d`.
Cl5k SHA256 `a670399841389a3d093707bc74a1ded4e4540b0c9d942417bd49d54fb894c77a`,
MVID `0fef2cab-1282-48a9-a28c-dbd1a902ec53`.
메타데이터 토큰은 이 빌드에 한정된 좌표이며 다른 버전과의 동일성을 의미하지 않는다.

## 확인한 구조

- UI/전송 관리: CommManager.AppCommManager에 MakePLUData, MakeIngredientData,
  MakeSaleMsgData, CheckRecvPLUDataFromScale, CheckRecvReportDataFromScale 존재.
- 통신 중개: CasComm.Scales가 저울 작업·송수신 상태와 버퍼를 관리하고
  LibCl5k.GenerateSendData 또는 다른 모델 해석기를 부르는 호출 경로를 관찰했다.
- 모델 데이터: Cl5k.Plu, Ingredient, SaleMsg에 MakePacket/RecvPacket/
  CheckRecvPacket과 개별/전체 upload/download 메서드가 있다.
  명칭만으로 upload/download의 물리 방향을 확정하지 않았다.
- 누계: Cl5k.Report에는 scale/plu/clerk/dept/group/hourly/tax별 해석기가 있다.
  PLU별과 시간별 해석기가 있다는 사실은 관찰했으나,
  시간×PLU 교차 자료 또는 개별 매장 펌웨어 지원은 아직 미검증이다.
- 거래: Cl5k.SaleTransaction에는 V1/V3/V4/V9 헤더·데이터 해석 및 생성 메서드가 있다.
  이 사실만으로 현장 CL-5200에서 모든 버전이 동작한다고 단정할 수 없다.
- 재시도: CasEth.AsycSock.RetryTimer_Tick이 경과 시간·Timeout·Retry를 읽고
  RetrySendData로 이어지는 호출을 관찰했다. RetrySendData는 Socket.BeginSend를 호출한다.
  기본 시간/횟수·조건의 전체 제어 흐름·중복 쓰기 안전성은 미확정이다.

## 카스파이에 대한 판단

관찰된 층 분리는 기존 CASPi의 프로토콜/전송/업무 상태 구분을 검토하는 참고 근거다.
Windows/.NET 4.5 DLL을 Linux CASPi에 그대로 설치하는 방안은 이번 조사에서 검증하지 않았다.
필요한 필드와 규칙을 기존 CASPi 구현·기록된 패킷과 대조하는 것이 후속 분석 대상이다.
이번 조사로 기존 운영 프로토콜이나 쓰기 경로를 교체하지 않는다.

## 미확인과 다음 분석

1. PLU SetField/Make4Download/CheckRecvPacket의 정확한 필드·인코딩·검증 규칙.
2. Report의 실제 인쇄수/중량/금액 및 hourly 응답 레이아웃과 보존 범위.
3. 거래 V1/V3/V4/V9의 포맷 차이와 현장 펌웨어 지원.
4. 기본 타임아웃·재시도 상수, 부분 수신 버퍼 처리, ACK와 재읽기 보장의 구별.
5. DBManager/LabelEditor/메인 UI와 데이터 저장 전체 구조는 아직 분석하지 않았다.

REA Evidence는 현재 도구 세션에 보존된다. 이 문서는 재현용 대상 식별자와 요약이며
완전한 원시 Evidence 내보내기 파일을 대체하지 않는다. 네이티브 세션은 열지 않았다.

## 2차 심층 조사

동일 빌드의 메서드 본문 CIL 앵커·필드 참조를 대조했다. 런타임 실행 없이 확인한
결과이며 원본 C# 디컴파일이나 현장 기기 지원 검증은 아니다.

### 1. PLU 누계 필드: 출력 횟수와 낱개 수량은 다르다

`Cl5k.Report.Interprete4Upload_plu`, token `0x060001e7`에서 ASCII 키 비교,
16진수 변환, 대상 필드 저장 앵커를 순서대로 확인했다.

| 응답 키 | CL Works 필드 | 확인한 의미/제약 |
| --- | --- | --- |
| P / D / T | nPluNo / nDeptNo / nPluType | PLU·부문·상품 유형 |
| n | nTotalCount, 이후 nSaleCount에 복사 | 원래 수신된 총횟수; 뒤 C1 파싱 시 nSaleCount를 다시 저장 |
| V1 / W1 / Q1 / C1 | nSalePrice / nSaleWeight / nSalePCS / nSaleCount | 판매 금액·중량·낱개수·횟수를 분리 |
| V2 / W2 / Q2 / C2 | nLabelPrice / nLabelWeight / nLabelPCS / nLabelCount | 라벨 금액·중량·낱개수·출력 횟수를 분리 |
| V3 / W3 / Q3 / C3 | nPrepackPrice / nPrepackWeight / nPrepackPCS / nPrepackCount | 사전포장 항목을 별도 관리 |
| X | nTax | 세금 필드 |

숫자 필드 이름만으로 단위 배율·취소 반영·실제 매출 일치를 단정하지 않는다.
특히 nTotalCount/nSaleCount/C2를 같은 수량으로 합치면 안 된다.
재설정 일시 arrResetDate/arrResetTime 필드와 해석 경로가 있어 누계 감소를
단순 음수 생산으로 처리하기 전에 초기화 여부를 분리할 필요가 있다.

### 2. 현재 CASPi 코드와의 차이

읽은 소스는 Windows CAS 저장소의 `scale-data/tools/pi_aggregate_collector.py`다.
실행 중인 각 Pi 배포본과 동일함을 이번에 재검증한 것은 아니다.

- make_request는 period=1, part=3만 허용한다.
  요청 형식 `R43F{period:02X}{part:02X},{sequence:06X}\n`.
- CL Works Report.Make4Upload의 문자열은 `R43F{0:X2}{1:X2},{2:X4}`다.
  마지막 순번의 최소 표시폭 4와 CASPi의 6이 다르다. 실제 호환 문제라는 뜻이 아니며
  기존 응답·프로토콜과 대조할 대상이다. 운영 코드는 변경하지 않았다.
- CASPi는 V1/W1/Q1/V2/C2/V3/W3/X를 정규화하고, 파싱된 fields와 raw_hex도 반환한다.
  로컬 DB 저장 SQL에 raw_hex가 포함되는 것까지 소스에서 확인했다.
- 따라서 C1, W2, Q2, Q3, C3와 n 등은 위 정규화 저장 항목에 없다.
  과거 응답에 해당 키가 실제 있었다면 raw_hex로 복원할 가능성은 있지만,
  모든 응답에 있었다거나 중앙·수파에 원본이 전부 남았다고 단정하지 않는다.
- 기존 label_count=int(C2,16) 매핑은 CL Works의 nLabelCount와 일치한다.
  이는 사용자가 정한 생산 수량의 업무 정의를 자동 변경하는 근거가 아니다.

### 3. 시간별 누계는 상품별 시간표가 아니다

`Interprete4Upload_hourly`, token `0x060001eb`는 nHour,
nAmountCount/nAmount/nAmountWeight/nAmountQty와 초기화 일시를 저장한다.
CasLib의 Report_hourly 필드 전체에는 PLU 번호 필드가 없다.
Report_plu와 Report_hourly는 다른 형식이다.

따라서 이번에 확인한 이 경로만으로 '14시의 PLU 37 출력수'를 직접 조회한다고
설명할 수 없다. 상품별 시각 자료는 누계 스냅샷 간 증가분 또는 개별 거래 기록을
사용하는 별도 설계가 필요하다. 시간별 전체 합계와 상품별 증가분은 구별해야 한다.
Report_hourly에 nPrepack 계열 필드는 있으나, 선택된 hourly 수신 메서드에서
그 필드 저장은 관찰되지 않았다. 클래스 필드 존재와 수신 지원은 다르다.

### 4. 거래 기록의 활용 가능성과 한계

CasLib TransactionRecordV01/03/04/09에는 공통으로 PLU, 부문, 중량, Qty, PCS,
단가, 금액(nVolume), 할인금액 이름의 필드(nDiscountVolume), 거래 카운터와
Negative/Return/Void/Prepack/Label/Override 등 상태 필드가 있다.
V03에는 이름·판매일·가격 덮어쓰기 필드, V04/V09에는 추가 이름·바코드·판매일·
시스템 날짜 배열 필드가 있다. V09에는 bTicketSaleOrder, V04에는
bSlaughterHouseNo 등 차이가 있다.

이 구조는 출력 시각·취소·할인 정제를 더 세밀하게 할 후보 근거다.
하지만 날짜 배열의 정확한 포맷, 필드 배율, 기기의 실시간 전송 가능 여부,
끊겼을 때 소급 복구 지원은 아직 확인하지 않았다.

### 5. 재시도는 기본 3초·3회 설정 경로를 확인

CasEth.AsycSock의 기본 생성자 token `0x06000017`:

- IL offset 18의 `ldc.i4 3000` → set_Timeout.
- offset 29의 짧은 명령 `ldc.i4.3` → offset30 set_Retry.
  REA 앵커가 생략한 짧은 상수는 파일 offset865부터43바이트를 읽어 대조했다.
- 다른 생성자는 Timeout/Retry를 외부 인자로 받는다. 따라서 실제 GUI의 현재 설정이
  무조건 3초·3회라고 말할 수 없다.
- RetryTimer_Tick(token 0x0600002e)은 timeout 플래그와 경과 밀리초를 검사한다.
  m_nRetriedCount와 Retry를 비교해 미달이면 RetrySendData를 호출하고 횟수를 증가시킨다.
  한도 도달 시 상태 콜백에 -22 또는 -79 코드를 보내는 분기를 확인했다.
- RetrySendData는 m_arrBackupData를 Socket.BeginSend에 넘긴다.
  즉 백업한 바이트를 재전송하는 경로다. 불확실한 쓰기를 안전하게 재전송할 수 있다는
  증거가 아니므로 기존 CASPi의 작업 ID/ACK/재읽기 규칙을 대체하면 안 된다.

### 6. PLU의 문구·필드·인코딩

SetField(token 0x060001b4)은 nIngredient와 nSaleMSG를 다른 필드로 저장한다.
strName1~8, 날짜·시간 표시 플래그, 라벨·바코드 번호도 각각 분리돼 있다.
문자열 필드는 GetUnicodStringOfBuffer 또는 GetStringOfBuffer를 구분해 호출한다.
함수 이름에 Unicode가 있다고 UTF-8 또는 UTF-16이라고 단정하지 않는다.
Cas.Scale.Language에는 국가 코드페이지 선택·Encoding.Default 경로가 공존하고,
초기화 테이블에는 한국어 코드페이지949가 포함된다.

동봉 Config/CasConfig.ini(한국어 코드페이지949로 읽음)에서 확인한 설정:

| 필드 코드(10진/16진) | DBField | 설정 크기/표시길이 |
| --- | --- | --- |
| 6 / 06 | UnitPrice | 4 / 6 |
| 10 / 0A | Name1 | 100 / 40 |
| 11 / 0B | ItemCode | 4 / 6 |
| 25 / 19 | IngredientNo | 2 / 3 |
| 30 / 1E | Name2 | 100 / 40 |
| 31 / 1F | Name3 | 100 / 40 |
| 90 / 5A | SaleMsgNo | 2 / 2 |
| 92 / 5C | Name4 | 100 / 40 |
| 93 / 5D | Name5 | 100 / 40 |

설정에는 Size/Length/Level과 필드별 자료형이 따로 있다. 위 숫자를 그대로
펌웨어 패킷의 최대 바이트·한글 글자수라고 해석하지 않는다.
Config 파일 SHA256 `cde7e6b48b4f7ba2878a0138065153f968e1cd53c40f7d0b3946eac975c9c8da`.

### 7. 성공 판정과 빈 함수 — 1차 판단 보정

Ingredient/SaleMsg/Report의 Make4UploadOne과 Make4Delete는 선택된 구현에서
실제 CIL이 `ldnull; ret`뿐이다. 이름이 존재한다고 독립 기능이 구현됐다고 할 수 없다.
다른 Make4Upload/Make4DeleteOne 등의 경로 사용 가능성은 별도다.

Plu.Interprete4Download의 필드 참조에는 부문·PLU·유형·가격·상품명1이 관찰되지만
모든 변경 필드의 재읽기를 보장하는 증거는 확인하지 못했다.
CheckRecvPacket은 수신 크기·기대 크기와 프레임 경계를 다루며,
이 선택 메서드에서 XOR 명령은 관찰되지 않았다. 다른 계층을 모두 분석한 것은
아니므로 프로그램 전체에 BCC 검증이 없다고 단정하지 않는다.
CL Works의 성공 표시를 CASPi의 전체 필드 재읽기 성공과 동일하게 취급하면 안 된다.

### 증거 보존과 남은 범위

- CasLib 전체: ev_ce6eb3811cd24890e68673c8323e302b7c9279088f217906e643704b118ea5cb.
- 선택 누계/거래형식: ev_654c581071a8e67ba6cb614e6eeeb85989c796a539d3332f302e5f5dc7fd327e.
- 전체 REA Evidence 40개를 `D:/codex-tmp/clworks-pro-rea-20261021-evidence.json`에
  내보냈다(28,268,560바이트). 저장 후 추가로 만든 뷰는 이 내보내기 범위 밖일 수 있다.
- 바이너리·문서·설정과 CASPi 소스만 읽었고 운영 코드·DB·저울값은 변경하지 않았다.
- 완료: 누계 필드 분리, 시간별 구조 경계, 기본 재시도 경로, PLU 필드/인코딩 경계,
  빈 함수 구분과 CASPi 저장 항목 차이.
- 부분: 전체 필드의 바이트 단위 레이아웃·단위배율, ACK/오류 전체 해석.
- 미확인: 현장 펌웨어별 거래 지원, 실시간/소급 복구, DBManager·LabelEditor 전체.

## 3차: 프로그램 작동 지도와 함께 살펴볼 순서

### 목적·분석 범위

사용자 요청: 프로그램 자체가 어떻게 작동하는지 먼저 정리하고, 이후 항목별로
검토한다. 이번에는 보강 구현을 진행하지 않고 기존 분석에 UI→저장→전송 흐름을
추가했다. 원본 EXE 해시는 앞선 분석과 일치한다.

REA의 정적 CIL 호출·필드·문자열 분석이다. 프로그램 실행·화면 클릭·저울 연결·
통신 송신·운영 DB 조회/수정은 하지 않았다. 따라서 아래 흐름은 실제 실행 녹화가
아니라 파일에서 확인한 호출 경로다. 메뉴 이름만으로 기능 구현을 단정하지 않는다.

Waterbe 기준 HEAD/origin/main `1a933453f8d6a09fdecc84bb37a53c7ca922472e`
일치를 fetch 후 확인했다. 다른 업무의 미커밋 변경은 보존했다.

### 한눈에 보는 구조

```text
설정·DB 연결 정보·PLU 필드 규칙·등록 저울 정보
                      ↓
                 CL Works Pro 화면
                      ↕
              화면 작업용 자료(DataTable)
                ↙                 ↘
       PC DB 저장/다시 읽기       저울 전송 작업 만들기
                                      ↓
                               CommManager
                         대상 저울·작업·진행률 관리
                                      ↓
                       CasComm / 모델별 Cl5k 등
                             패킷 생성·응답 해석
                                      ↓
                         CasEth 등 전송 계층 → 저울
                                      ↓
                          수신 callback → 화면 자료
                                      ↓
                             PC 저장은 별도 단계
```

화면 자료 편집, PC DB 저장, 저울 송수신, 응답 수신, 전체 변경값의 실제 적용 확인은
서로 다른 사건이다. 확인한 상품 저장 경로에서 통신 호출은 보이지 않았고,
저울 전송 진입점은 따로 확인했다. 이 사실을 모든 메뉴/자동화에 대한
‘자동 전송 절대 없음’으로 일반화하지 않는다.

### 1. 실행과 설정 읽기

- `Program.Main`(0x06000eb6)은 Mutex/WaitOne을 이용한 중복 실행 검사 경로,
  프로그램 경로 설정, `LoadAppConfiguration`, 로그인 설정 확인,
  `Application.Run(frmMain)` 호출을 가진다. 분기별 실제 실행은 관측하지 않았다.
- `AppInitialize.LoadAppConfiguration`은 `GetMainDBInfo`, `AppLoadPLUField`,
  `ScaleManager.InitScaleInfo`를 호출한다. 즉 설정에서 DB·필드·저울 목록을 준비한다.
- `GetMainDBInfo`는 설정 DB를 열고 연결 정보를 읽는다. 상대 DB 경로를
  자료 폴더 경로와 결합하는 경로와 OLE DB/ODBC 연결 정보 형식이 있다.
- `AppPath` 문자열에서 `Config.cfg`, `CfgDB.mdb`, `CasConfig.ini`, `MainData.mdb`,
  Label/Config 폴더 이름을 확인했다. 설정값·비밀번호·접속 주소는 문서에 복사하지 않는다.
- 보조 파일 목록 조사에서 Config/CfgDB.mdb, Data/MAINDATA.mdb, REPORT.mdb와
  .ldb 파일이 존재했다. 이는 파일 존재 증거일 뿐 현재 선택 DB나 안전한 일관 스냅샷의
  증거가 아니다. DB 내용을 열거나 live DB를 복제하지 않았다.

**쉽게:** 프로그램이 먼저 작업 환경과 자료 연결을 준비한 뒤 화면을 연다.

### 2. PC 상품 자료 불러오기·편집·저장

- `frmPLU.LoadPLUDataFromDB` → `CDBManager.SelectCmd`로 자료를 읽는다.
  그리드/세로 편집기와 DataRow 수정·검사 경로가 별도다.
- `ProcSavePLUData`(0x06000e13)는 `CommitCurrentEdit`, 삭제 행 처리,
  `DataRow.RowState`, 동적 쿼리 생성, `ExcuteCmdByDynamicQuery`,
  `AcceptChanges`, 저장 표시 호출을 가진다.
- 해당 메서드의 관측 호출에는 저울 전송 호출이 없다. 따라서 이 저장 표시는
  PC 저장 결과이며 물리 저울 적용 완료의 증거로 사용할 수 없다.
- `CDBManager`에는 OLE DB/ODBC 연결, 쿼리 실행, Begin/Commit/Rollback 경로가 있다.
  실제 설치의 선택 DB 종류와 모든 저장 작업의 원자성은 별도 확인 대상이다.
- Excel/CSV/Text/PRN/PLU 가져오기 및 Excel 내보내기 진입점도 존재한다.
  전체 파일 형식의 호환성/덮어쓰기 정책은 아직 상세 검증하지 않았다.

**쉽게:** PC에 있는 상품 장부를 편집하고 저장하는 기능이다.

### 3. 상품을 저울로 보내기

확인한 호출 경로:

```text
frmPLU.ProcStartPLUDownload (0x06000e51)
  → CommitCurrentEdit / MakeDownloadPLUData
  → CommManager.MakePLUData
  → frmMain.SendTransDataToScale (0x06000d91)
  → InitCommLibrary / LoadAllDataToTransFormAndShow
  → ProcStartSendDataToScale / ProcMakeSendData / ProcSendDataToScale
  → Cas.CasIOLib.Scales.SendData
```

- CommManager는 전송 대상 목록·진행 화면·작업 자료를 준비한다.
  수신 처리에는 `IncreaseProgress`, `ProcNextSendDataToScale`, 결과 표시 호출이 있다.
- 모델별 패킷 생성·해석 및 CasEth 소켓 전송은 앞선 분석과 연결된다.
- 이 호출 경로에서는 Download가 PC→저울 쓰기 방향이다.
  다른 기능의 Upload/Download 명칭까지 동일하다고 무조건 확장하지 않는다.
- 선택 필드 전체의 실제 재읽기 검증, 실패 후 다른 저울을 계속 처리하는 조건,
  중복 쓰기 안전성은 이 조사로 확인하지 못했다.

**쉽게:** 장부에 저장하는 것과 별도로, 보낼 자료와 저울을 정해 전송한다.

### 4. 저울 상품을 PC로 받아오기

```text
frmPLU.ProcStartPLUUploadAll (0x06000e5d)
  → frmMain.SendTransDataToScale → 공통 통신
  → CommManager.OnDataRecvFromClient
  → frmMain.OnReceiveDataFromScale (0x06000d90)
  → 화면의 ReceiveDataFromMain
  → frmPLU.ProcUpdateRecvData (0x06000e20)
  → 수신 자료 변환·DataRow 추가/갱신·수정 상태 표시
```

- `ReceiveDataFromMain`에는 수신 선택 대화상자와 갱신 호출 분기가 있다.
  각 선택의 정확한 문구·조건은 아직 확인하지 않았다.
- `ProcUpdateRecvData`에는 행 삭제/추가/갱신과 `SetModified` 호출이 공존한다.
  어떤 모드가 전체 교체/병합인지 조건을 더 읽어야 하며, 무조건 병합이라고 하지 않는다.
- 화면에 수신값이 보임과 영구 저장은 구별해야 한다.

**쉽게:** 저울의 내용을 PC 작업 화면으로 가져온 뒤, 처리 방식에 따라 장부에 반영한다.

### 5. 성분문구·광고문구

- `frmDataIngredient`와 `frmDataSaleMsg`는 각각 별도 화면/저장 경로를 가진다.
- `ProcSaveData`는 DB 조회·추가/수정·저장 표시를 호출한다.
- 저울 전송은 별도 `ProcStartDownload`/`MakeDownloadData`에서
  `MakeIngredientData` 또는 `MakeSaleMsgData`를 호출한다.
- 앞선 PLU 분석의 `nIngredient`/`nSaleMSG`는 본문과 별도로 관리되는 참조 번호다.
  문구 본문과 상품의 참조 번호를 함께 살펴봐야 출력 내용을 설명할 수 있다.
- CL Works가 참조 문구를 자동 선행 전송하거나 참조 무결성을 항상 보장하는지는 미확인이다.

**쉽게:** 상품 안의 문구 번호와 그 번호에 들어 있는 실제 문장은 서로 다른 자료다.

### 6. 누계 조회·표시·저장·초기화

- `frmReport.ReceiveDataFromMain`은 수신 자료를 scale/plu/group/dept/hourly/tax/clerk
  형식으로 나눠 Insert 메서드와 `ShowData`를 호출한다.
- `btnStoreData_Click`은 각 임시 자료의 행 수를 보고 `SavePluData`,
  `SaveHourlyData` 등의 저장 메서드를 호출한 뒤 임시 자료를 정리하고 다시 표시한다.
  저장 메서드에서 `CDBManager.ExcuteCmd` 호출을 확인했다.
- 기간별 표시/차트/Excel 내보내기와 PC 자료 삭제(`ResetDataPC`),
  저울 초기화 요청(`ResetDataScale` → `SendTransDataToScale`)은 별도 경로다.
  어떤 경로도 실행하지 않았다. 초기화는 우리 시스템에 도입하자는 제안이 아니다.
- 라벨 횟수/낱개수/중량/금액 분리와 hourly의 PLU 부재는 앞선 2차 결과를 따른다.
  CL Works 보고서의 ‘판매’ 명칭을 실제 POS 매출과 같다고 해석하지 않는다.

**쉽게:** 저울에서 받은 합계를 화면에서 보고, 원하면 PC 이력으로 저장하는 구조다.

### 7. 라벨 모양 편집기

- `LabelEditor.exe`는 메인 EXE와 별도 프로그램이며 같은 설정/CommManager를 사용한다.
- `LabelForm.LoadLabelFile`은 파일을 읽고 헤더 해석, `PrtInterpreter`, 폼 검사와
  다시 그리기 호출을 가진다.
- `LabelForm.SaveLabelFile`은 FileStream/BinaryWriter로 헤더·기본 문자열/바코드·
  이미지·항목 정보를 기록한다. SeaCode JSON/TSPL과 동일 형식이라는 뜻이 아니다.
- `frmMain.btnDownload_Click`/`btnUpload_Click`에 공통 통신 초기화/전송 화면 호출이 있다.
  라벨 파일 전체 바이트 규격·좌표/폰트 규칙·현장 장비 호환성은 미완료다.
- 메인 프로그램 `frmPLU.btnLabelPreview_Click`(0x06000e8c)은 이 빌드에서
  CIL `ret`만 있다. 해당 핸들러로 미리보기가 된다고 말할 수 없으며,
  프로그램 전체에 미리보기가 없다는 의미도 아니다.

**쉽게:** 상품 내용과 라벨의 배치/모양은 별도 편집 대상이다.

### 8. 통신 오류·성공 표시

- `OnDataRecvFromClient`는 수신 결과·진행률·다음 자료 처리·상태 표시를 담당하고,
  `OnStateRecvFromClient`는 별도 통신 상태 callback을 처리한다.
- CasEth에는 기본 3초/3회 생성 경로와 백업 바이트 재전송이 있다(2차 분석 참조).
- 통신 성공·저울 저장 성공·모든 필드 재읽기 일치·PC 자료 저장은 같은 판정이 아니다.
  CL Works 성공 표시를 우리 CASPi의 검증 완료와 그대로 같다고 두지 않는다.
- 장시간 단절, 부분 수신, 복수 저울 실패 격리, 프로그램 재시작 후 미완료 복구의
  전체 제어 흐름은 아직 검증하지 않았다.

### 확인 수준과 함께 살펴볼 순서

| 순서 | 주제 | 현재 확인 수준 | 다음에 볼 질문 |
| --- | --- | --- | --- |
| 1 | PC 장부·저울 실제값·저장/전송 구분 | 주요 호출 경로 확인 | 우리 앱에서 각각 무엇을 원본으로 삼을까? |
| 2 | 상품 필드와 편집 | 주요 읽기/저장/전송 경로 확인 | 어떤 필드를 나누고 함께 보여줄까? |
| 3 | 성분·광고 참조 | 본문/참조 번호 분리 확인 | 본문과 번호가 다를 때 어떻게 알릴까? |
| 4 | 저울 읽기·쓰기 진행 | 공통 통신 경로 확인 | 실제값/요청값/완료 증거를 어떻게 보여줄까? |
| 5 | 누계·시간·초기화 | 필드/표시/저장 경로 확인 | 추가 저장 항목과 시간별 증가분은? |
| 6 | 라벨폼 | 파일 읽기/저장/통신 진입 확인 | 번호·양식·상품의 연결을 어디까지 관리할까? |
| 7 | 오류·다중 저울·복구 | 부분 확인 | 실패 대상 격리와 재시작 복구는 실제로 어떻게 되나? |
| 8 | 개별 거래 | 자료형 일부 확인 | 현장 펌웨어에서 읽기·소급 복구가 가능한가? |

이 표의 다음 질문은 검토 순서이지 구현 승인이나 새 운영 규칙이 아니다.
사용자가 첫 항목부터 함께 검토한 뒤 보강 범위를 결정한다. 앱에 CL Works의
대규모 로컬 처리 구조를 그대로 가져오는 제안이 아니며, 앱 경량화 원칙을 유지한다.

### 재현 증거와 남은 경계

| 범위 | REA 원본 Evidence |
| --- | --- |
| 메인/PLU/자료/저울/Program 선택5형식 | ev_a5b5cdb08453dc086f51c3b0f26bc7b2c80d3326e6daf64c6d732da8f8dbecae |
| AppSetting 전체 | ev_766e2a206960ea1f4b0df185e82fef761a90257892cb309d67fa0d85a1b29d4a |
| DBManager 전체 | ev_c26ea8c2257d008b6168c7a94bd7fd6eaeeefc48937e8f7a5aee8b102c824d86 |
| 성분/광고/보고서 선택3형식 | ev_f3356361f3491a25d281bf626a8b4d59fc8cf449b42e5e1bfe65f2a919af0474 |
| LabelEditor 선택4형식 | ev_6eff98e6e2d98ec8eee3257cba237f03db7a6415ffce348722a8f8e17a4fce66 |
| CommManager | ev_b5f14f3ec32733eafb09de0e25d8fb9bda0472ffc7fafd2452348523aafac84b |

- 메인 EXE 전체 member 분석은 64MiB 표현 한도로 unavailable이었다.
  필요한 타입만 선택해 위 범위를 complete로 다시 조사했다. 전체 기능 완전 분석이 아니다.
- 보조 `dnfile` 메타데이터 조사는 정확한 선택 타입 이름을 찾는 데만 사용했다.
  파일 목록/해시는 일반 PowerShell 관측이며 REA 실행 증거로 혼동하지 않는다.
- 새 증거 묶음: `D:/codex-tmp/clworks-pro-rea-workflow-20261021-evidence.json`,
  60,311,629 bytes/68 records. 기존 40개 증거 파일은 덮어쓰지 않았다.
- 설치 파일 버전/해시·각 MVID와 metadata token을 함께 보존한다.
  특정 메서드 호출 관측은 그 분기가 현장에서 실행됐다는 증거가 아니다.
- 미완료: 실제 UI 시나리오, 수신 선택 분기, 누계 저장 쿼리 전체 키/단위,
  자동화/실시간 감시, 개별 거래 호환성, 라벨 전체 규격, 복구 전체 경로.
- 이번 결과는 분석 문서와 증거 보존만이다. 코드/프로그램 설정/저울값/DB 변경과
  배포·커밋·푸시는 수행하지 않았다.
