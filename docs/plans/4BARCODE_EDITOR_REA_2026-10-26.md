# 4Barcode 요소 편집 구조 REA 조사

조사일2026-10-26. 요청: 편집기 요소 표현 통일성 참고용으로4Barcode를 REA로 살펴보기.
reverse-engineer-anything 스킬과 REA/JADX 정적 분석 사용. 앱 설치·실행·프린터 통신 없음.
Waterbe fetch 성공, HEAD=origin/main4091c8d, 기존 미커밋 변경 보존.

## 분석 대상의 중요한 구별

- 로컬 다운로드/작업 경로에서 이름이 맞는 파일을 찾지 못했고 REA `list_adb_devices` 결과 기기0대.
- 공급사 지원 페이지 https://carcam.ru/support/firmwares/ 의4Barcode 링크로 APK 확보:
  https://xprinters.ru/documentation/firmwares/android/4Barcode.apk
- 분석 파일 `D:/codex-tmp/4barcode-20261026/4Barcode.apk`, 27,143,776 bytes.
  SHA256 `56afb5540a35375f7241adb3d1604e7b4bd7f5f837c1c5f37acb3ae65ca91cee`.
- APK 선언: package `com.sandu.edit4barcode`, versionName3.2.9/versionCode3209.
  현재 Google Play에서4BarCode로 소개하는 package `com.xinye.barcode4`와 다르다.
  따라서 이번 파일을 현재 Google Play판·사용자 폰 설치본과 같다고 판단하지 않는다.
  APK 서명 진위/공식 최신 여부 미검증. 공급사 배포본의 구조 참고 조사다.
- REA/JADX7436클래스·5482리소스 목록 확인. JADX0.7.1, 단일 worker.
  APK/원시 Evidence는 Git에 넣지 않음.

## 확인한 내용

### 1. 공통 요소 기반

`BaseControlView`가 위치/크기/회전/위치 잠금/출력 포함여부와 속성패널 연결을 담당.
`getJson`은 x/y/width/height를 공통 mm변환으로 직렬화하고 rotationAngle도 저장.
`setRotationAngle`은 변경 전후 JSON을 만들고 편집 사건을 발생시키며,
`updateView`는 실제 Android View의 `setRotation`을 호출한다.
바코드·이미지·선·도형에는 전용 속성패널이 별도로 존재한다.
모든 버튼이나 모든 요소 기능이 완전히 동일하다는 증거는 아니다.

### 2. 글자와 문장을 같은 글자 부품에서 처리

`XlabelTextView`의 `BaseTextView`가 글꼴·textSize·굵기·기울임·밑줄·취소선·
가로정렬·글자간격·줄간격·줄바꿈을 보관하고 그린다.
`setLineWrap`은 같은 글자 부품의 설정을 변경한다. 즉 이번 글자 경로에서는
별도 문장 요소로 바꾸지 않고 줄바꿈을 켜고 끈다.
`BaseTextView.onDraw`는 `StaticLayout`을 만들어 정렬·줄바꿈·폭 축소를 처리한다.
날짜 `XlabelTimeView`도 같은 타입의 `btv`에 글자 크기를 전달한다.

폰트 크기는 `textSize`를 보관하고 `ConvertUtil.pt2pxWithScale`에서
`size * 0.352 * ratio * scale`로 변환한다. 명칭·상수상 pt→mm→도트/화면 확대 변환으로
해석할 수 있지만 물리적 실측 정확도는 미확인이다.

### 3. 화면 요소를 다시 그려 출력 비트맵 생성

`TemplatePageView.getPrintBitmaps`는 출력 포함 요소만 `drawChild`로 캔버스에 그린 뒤
라벨 영역을 잘라 출력 크기로 변환한다. 요소별 영역은 이 합성 비트맵에서 잘라낸다.
전체/분할 bitmap 크기를 비교해 작은 쪽을 선택하며, 분할 폭은8점 경계로 올린다.
`TemplatePrintWorker.addBitmapForTscOrCpcl`의 TSC분기는 이 bitmap들을
`DataForSendToPrinterTSC.bitmap`으로 보내는 바이트 목록에 넣는다.
ZPL분기도 bitmap 경로가 있으나 모든 출력모드 전부를 조사하지 않았다.

이 경로는 같은 화면 요소 그리기를 재사용한다는 근거다. 화면 확대→출력 크기 리샘플링,
흑백화·분할·여백·프린터 DPI 오차는 별도이며 실물 완전 일치 증명이 아니다.
우리 앱도 이미 비트맵 출력이 있으므로 비트맵 사용 자체를 새로운 개선점으로 주장하지 않는다.

### 4. 저장·실행취소에 같은 요소 상태 사용

`getElementData`가 각 요소의 `getJson`을 수집한다.
글자 JSON은 공통 위치/회전에 글자 크기·글꼴·정렬·꾸밈·줄바꿈 등을 더한다.
`goBack`/`goForward`는 추가/삭제/변경을 나누고 변경이면 old/new JSON을 `recoverFromJson`으로 복원한다.
실제 저장→재열기/Undo UI 조작을 시험한 것은 아니다.

## 우리 앱에 적용할 수 있는 설계 참고

- 참고 가치가 큰 것은 비트맵 여부보다 공통 글자 부품·공통 좌표/변환·같은 상태를 쓰는 방식이다.
- 고정 글자/문장/가격/상품명은 내용 공급방식이 달라도 글자 크기/정렬/줄바꿈/꾸밈의
  표시와 배치 계산을 공유하도록 검토할 수 있다.
- 줄바꿈을 글자 요소의 옵션으로 통일하는 방안은 설계 후보이며 기존 JSON 타입 제거 승인 아님.
- 이동/크기/회전/선택 등 공통 조작과 바코드/성분표의 전용 기능을 분리해 재사용한다.
- 화면을 확대해서 그린 뒤 다시 줄이는4Barcode 경로를 그대로 복제하면 리샘플링 오차/메모리 부담이
  생길 수 있다. 우리 앱에 맞는 공통 논리 배치와 출력 도트 변환의 검증을 먼저 한다.
- 이번에는 시코드 소스·저장 형식·출력·배포를 변경하지 않았다.

## 핵심 Evidence

| 항목 | REA Evidence ID |
| --- | --- |
| APK identity 원본 | ev_254fb44c779580b28dd2268030c4418e11a8b74f52dc87cd58ec031015e4ea85 |
| 공통 요소 JSON | ev_267b23ef50d53f9f3f7b9990ea506273b08c123681b338fb2e22eceb585a220d |
| 회전 View 적용 | ev_66022f9f60f5b5d0eb7ea51c97b28454d4ea6e7530be556cd4dadacac66e267b |
| 글자 그리기 | ev_6ba48bc0b84a6653995d27cbd7079c42d7a83f7d1a5cbfffc256a2c8865853e4 |
| 같은 글자 부품의 줄바꿈 설정 | ev_adad0d69d7a672d2701aab6c83e659e37f60dcf7e929d2ff7a6fddddc2bd412a |
| 글자 크기 변환 | ev_13213443772881314536c868069bde974d487bd424d08b9b34609b26dba3ae88 |
| 출력 bitmap 생성 | ev_166a8a26156cd43665222c81640572c29599f0f57dd857a48f1aba4fb5d0628b |
| TSC/ZPL 바이트 생성 경로 | ev_76c565a950d603daf9bfc9776609fce31726fb9a41240922096f30d08342f82d |
| 실행취소 | ev_0ae6eeb6f532e2facf62f3696f142a3df81943fc681b31c528453d3e989074a2 |
| 다시실행 | ev_47b0d94e622bcdb1d5f6903ecf0bc8cddd560d5313df9b8eb7361f8d362110a8 |

원시 묶음 `D:/codex-tmp/4barcode-20261026/rea-evidence.json`, 32records/950033bytes.
정적 복원 코드에 JADX duplicated-block 경고가 있으며 원본 소스가 아니다.
관찰·복원 범위 내 결론과 구현 해석을 구분한다. 대상기기·UI 실행·실물 출력·모든 기능 검증은 없음.
