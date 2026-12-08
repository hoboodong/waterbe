# CL Works Pro 라벨폼 기능 REA 분석

2026-10-26 요소 추가부터 편집·이력·미리보기·저장·장비 송수신까지의 연결 구조는
[라벨 시스템 전체 분석](CL_WORKS_PRO_LABEL_SYSTEM_REA_2026-10-26.md)을 따른다.

## 결론

라벨폼은 저울에 저장할 **배치 양식**이다. 상품 내용, 상품의 라벨 번호,
그 번호의 양식 파일은 서로 다른 데이터다. 파일 저장과 저울 전송도 별도다.

설치된 실행 파일의 관리 코드·CIL·필드 접근을 정적으로 조사했다.
프로그램 실행·저울 접속·파일 저장 메뉴 실행·전송·운영 설정 변경은 하지 않았다.
실제 인쇄 결과나 모든 모델의 지원을 검증했다는 뜻이 아니다.

## 대상·버전·원본 증거

- Waterbe: fetch 성공 후 HEAD=origin/main `4091c8d02f0f085e42c1eb663057827a4665fc71`.
  기존 미커밋 변경은 보존했다.
- `C:/CAS/CL-Works Pro/LabelEditor.exe`, 1,819,648바이트,
  어셈블리 버전 `1.2.54.24541`, x86 CIL/.NET Framework 4.5.
- SHA256 `7914336dfd54bd6611ca02c2fc83959faaf823e1ab373c2b78bb6d1011b08dcb`.
- MVID `64ee1ab7-b318-40bc-9547-628d4a6206f7`.
- Cl5k SHA256 `a670399841389a3d093707bc74a1ded4e4540b0c9d942417bd49d54fb894c77a`,
  MVID `0fef2cab-1282-48a9-a28c-dbd1a902ec53`인 기존 설치본을 대상으로 추가 조사했다.
  메타데이터 토큰은 해당 바이너리 빌드 안에서만 유효하다.
- 완전 원시 Evidence: `D:/codex-tmp/clworks-label-form-20261024-evidence.json`,
  14,611,068바이트/53 records. Git에 대용량 원시 증거를 넣지 않는다.

| 조사 범위 | REA 원본 Evidence ID |
| --- | --- |
| LabelEditor 어셈블리 식별 | ev_98c391b09cc62b41cd55ac62ec17ffea37a9c735be7d1ee4da4973b7fbc9fc48 |
| 편집기·파일·송수신·속성 창 선택9타입 | ev_fbd646d5ee6a3cde891159f30121a1b235ecec70a2193e03124dc72070ef2a63 |
| 속성·렌더러·Undo 등 선택11타입 | ev_b5b21779195fa061c1e82cc9cbff4fb336916a30a8db3719782bc92455541bdd |
| Cl5k.Label 패킷 생성·수신·파일 재구성 | ev_94d2f97cf86cbb8973582f448411875a04d10d2a8b01f7d4dfdd27389adffce0 |
| CasLib 라벨 자료형 | ev_a18752de6779439e46daf3837d76ec62e3a23862a4bf33de6fb438c8413ea129 |
| Cl5k.Plu 라벨 참조 접근 | ev_30bf1a61f7568301b92078ed4f6a389c54c30483086b2f3e86a447afcfd40588 |
| CasLib Plu 선택 | ev_2b9fcdbad4f741491adca38cc71b7a373721fac5c465c3385d7ee724cf0f861f |

## 기능별 확인

| 기능 | 확인한 구현 | 확인 수준·경계 |
| --- | --- | --- |
| 폼 생성 | 번호·이름·폭·높이를 CLabelHeader에 저장 | 정적 확인. 실제 허용 범위·단위 배율 전체는 미확인 |
| 글자·자료 필드 | 고정 글자와 FieldType을 가진 항목, 좌표·크기·폰트·정렬 | UI 저장 및 파일 생성 경로 확인. 전체 필드 ID 사전은 미완료 |
| 긴 문장 | Wordwrap, AutoShrink, Interspacing, LineSpacing, FixedWidth | 속성 창 OK에서 실제 필드 저장 확인. 저울 렌더링 결과는 미검증 |
| 글자 꾸밈 | 굵게·기울임·밑줄·취소선·반전·회전·가로/세로 배율 | 속성 및 설정 경로 확인. 모델별 지원 차이는 미확인 |
| 바코드 | 종류·폭·높이·숫자 표시(HRI)·체크섬 등 별도 속성 | 자료형·속성 창 확인. 모든 종류의 현장 지원은 미검증 |
| 이미지·도형 | 이미지 좌표·크기·회전·ID, 선·사각형 추가 경로 | 파일 생성·이미지 정보 저장 경로 확인 |
| 편집 보조 | Undo/Redo, 정렬, 동일 폭/높이, 앞뒤 순서, 그리드·눈금자 | 메뉴와 대응 메서드 호출 존재. 실제 UI 조작은 안 함 |
| 폼 밖 항목 | CheckOverLabelform과 경고 대화상자 | 경고 경로 확인. 모든 잘림을 방지한다고 보장할 수 없음 |
| PC 저장 | CAS 라벨 파일 `.lfm` | 파일 저장과 저울 전송을 구별 |
| 저울 보내기 | 임시 전송 파일 생성 → 공통 통신 | 전송 진입점·모델 계층 확인. 실제 전송하지 않음 |
| 저울 받아오기 | 전체/한 개/범위 선택 → Upload 폴더 `.lfm` 생성 경로 | 이 버전의 전체 선택은 51~99번 |

### 1. 상품 내용과 라벨폼 연결

`Cl5k.Plu.Make4Download`(0x060001a7)는 `Plu.nLabel1`과 `nLabel2`를 읽고,
`Cl5k.Plu.SetField`(0x060001b4)는 같은 필드에 값을 저장한다.
라벨폼 자체는 `Cl5k.Label`의 별도 데이터·전송 경로다.

따라서 상품명·가격·성분이 같아도, 참조 라벨 번호 또는 그 번호의 폼 데이터가
달라지면 출력 모양이 달라질 수 있다는 것이 구조상 추론이다.
이번 분석은 과거 매장의 폼 변경 원인을 특정한 것이 아니다.

### 2. 파일 읽기·저장

- `LabelForm.LoadLabelFile` 0x06000929:
  File.OpenRead → 헤더 해석 → PrtInterpreter → 폼 범위 검사·redraw.
- `SaveLabelFile` 0x0600093a:
  FileStream/BinaryWriter → WriteLabelHeader → 기본 문자열/바코드 →
  GenerateItem → 이미지·항목 정보 → 헤더 위치 재기록.
- `WriteLabelHeader` 0x0600093d는 1024바이트 배열을 만들며,
  헤더에 번호·폭·높이·이름·본문 크기·항목 주소/개수와 이미지 정보를 기록한다.
- 저장 경로의 문자열에 `.lblheader.`, `CAS`, `PTO`가 있다.
- `GenItemString` 0x06000940에는 언어 설정에 따른 UTF8/기본 인코딩 분기가 있다.
  파일 형식 전체를 확정하거나 SeaCode JSON/TSPL과 호환된다고 결론내리지 않는다.

### 3. 보내기와 받아오기

`frmMain.btnDownload_Click` 0x060008c6:

```text
MakeTransferFile → SaveLabelFile(임시 파일)
→ 폼 헤더 id를 Label_info.nNo에 대입
→ CommManager.InitCommLibrary
→ LoadAllDataToTransFormAndShow(1000, 1003, ...)
```

`btnUpload_Click` 0x060008c7:

```text
번호 선택 대화상자 → 번호별 Label_info 생성
→ Label/Upload/Label_{번호:D2}.lfm 경로 준비
→ 공통 통신(2000, 1003, ...)
→ Upload 폴더 열기
```

`frmSelectUploadLabel.btnOK_Click` 0x060008ec의 전체 선택 분기에서
IL14 `ldc.i4.s 51` → set_From, IL22 `ldc.i4.s 99` → set_To를 확인했다.
즉 이 빌드의 '전체'는 이 선택창에서 51~99번을 뜻한다.
1~50번이 고정 내장 폼인지, 개별 요청/다른 모델에서 지원하는지까지는 미확인이다.

### 4. 저울 통신 계층에서 확인한 것

- `Cl5k.Label.Make4Download` 0x060000c8은 모델·버전·전송 크기를 참조한다.
  폼 헤더/본문, 이미지 헤더/본문이 구분된 전송 패턴을 가진다.
- 관측 문자열: `W06F{0:X4},0101L{1:X3}:{2}`, `...0102...`,
  `...0201...`, `...0202...`, 크기/폭/높이/이름 정보.
- `Make4Upload` 0x060000c9에는 `R57F...`와 `R56F...` 경로가 공존한다.
  어떤 매장 펌웨어에 어느 분기를 써야 하는지 이번에 확정하지 않았다.
- `Interprete4Upload` 0x060000ce는 수신 버퍼·블록을 해석하고 MakeLabelFile을 호출한다.
- `MakeLabelFile` 0x060000d3은 `.lfm` 계열 헤더·본문을 파일로 재구성하는 경로다.
- `Interprete4Download` 0x060000cd는 CheckRecvPacket 등으로 응답을 처리하지만,
  폼 전체를 다시 읽어 원본과 비교하는 보장이 이번 선택 경로에서 입증되지는 않았다.

이 문자열들은 관측 증거이지 바로 운영에 투입할 완성 프로토콜 명세가 아니다.

## 우리 시스템에 대한 의미

편집 미리보기·좌표·ROM/TTF·줄바꿈·자동 축소의 추가 내부 분석은
[편집·출력 정확도 분석](CL_WORKS_PRO_RENDER_ACCURACY_REA_2026-10-24.md)에 정리했다.

1. 저울 라벨폼 기능은 앱 프린터용 라벨 편집기와 별도다.
2. 도입하려면 폼 번호/버전/해시/저울 읽기 시각을 관리하고,
   상품이 참조하는 라벨1·2 번호와 연결해야 한다.
3. 'PC 파일 저장', '전송 접수', '저울 응답', '폼 재읽기 일치'를 따로 표시해야 한다.
4. 향후 CASPi 지원 가능성을 검토할 근거는 확보했지만, 현재 지원 여부와
   실제 CL-5200 호환성·전송 안전성을 이 조사로 완료했다고 하지 않는다.

위 항목은 설계 후보이며 앱·CASPi 변경이나 배포 승인이 아니다.

## 남은 확인

- 실제 `.lfm` 샘플과 저장→재열기 왕복 검증, 항목별 전체 바이트 규격.
- 모든 FieldType 번호와 상품명·성분·광고·날짜·가격 필드의 정확한 매핑.
- 좌표·폰트 배율, 한글 줄바꿈/축소의 실제 출력 결과.
- 번호 범위·이미지 수/용량·기기 메모리·모델/펌웨어별 제약.
- 현장 폼 읽기·백업·전송·재읽기 비교와 실패 복원.

REA 멤버 선택은 complete였으나 일부 #US 문자열 두 개에서 terminal flag 차이가
보고되어 user_strings coverage는 partial이다. 읽힌 문자열은 보존됐으며,
문자열 검색의 미검출을 기능 부재로 해석하지 않았다.
