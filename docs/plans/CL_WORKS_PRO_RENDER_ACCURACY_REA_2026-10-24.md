# CL Works Pro 편집·출력 정확도 내부 분석

조사일: 2026-10-24. 요청 범위는 설치 프로그램의 읽기 전용 분석이다.
앱 수정, 프로그램 실행에 의한 저울 통신, 폼 전송, 배포는 하지 않았다.

## 결론

Works Pro는 화면에 일반 글자를 배치한 뒤 그대로 캡처해 보내는 편집기가 아니다.
같은 요소 속성을 바탕으로 CAS 전용 렌더러가 미리보기 이미지를 만들고,
별도 직렬화 경로가 위치·크기·글꼴 등의 설정을 저울 전송 형식으로 만든다.
이 구조는 출력 특성을 모사하는 근거지만 실제 저울과 완전 일치를 입증하지는 않는다.

## 조사 대상과 근거

- `C:/CAS/CL-Works Pro/LabelEditor.exe`: .NET Framework 4.5, x86 CIL,
  어셈블리 1.2.54.24541.
  SHA256 `7914336dfd54bd6611ca02c2fc83959faaf823e1ab373c2b78bb6d1011b08dcb`
- `Cl5k.dll`: SHA256 `a670399841389a3d093707bc74a1ded4e4540b0c9d942417bd49d54fb894c77a`
- `CasPrtRender.dll`: 네이티브 x86, 579,584바이트.
  SHA256 `c5aefde2da8b0c310af85de6e47267cdcc196438c3044f006889183c7084f64a`
- REA 정적 분석과 보충 CIL 판독을 사용했다. 네이티브 의사 코드는 복원 결과이며
  원본 소스나 실행 실측이 아니다. 일부 함수명은 분석기가 부여했다.
- 증거 묶음: `D:/codex-tmp/clworks-render-accuracy-20261024-evidence.json`
  (72 records, 16,426,081바이트). 저장소에는 바이너리 묶음을 넣지 않는다.

## 1. 하나의 설정에서 두 경로로 갈라진다

```text
요소 속성: 위치 / 크기 / 글꼴 / 배율 / 줄바꿈 / 축소 / 정렬
 ├─ 화면: CPRString → CasPrtRender.SetString → 흑백 이미지 → 캔버스
 └─ 저장·전송: GenerateItem → GenItemString → LFM 데이터 → Cl5k.Label
```

`CPRString.GetPropertyData`(0x060007d5), `SetPropertyData`(0x060007d6)는
요소 속성을 보관한다. `LabelForm.GenerateItem`(0x0600093f)은 요소 속성을 받아
문자·바코드·이미지·선에 맞는 생성 함수를 선택한다.
`GenItemString`(0x06000940)은 Left/Top/Width/Height/Rotation/Wordwrap,
글꼴·배율·간격·정렬·AutoShrink 등을 직렬화한다.

즉 화면 이미지 자체와 저울로 보내는 데이터는 다르지만, 출발하는 설정이 같다.
미리보기 렌더러와 저울 펌웨어가 같은 구현이라는 증거는 확보하지 않았다.

## 2. 좌표는 화면 픽셀이 아니라 인쇄용 점을 기준으로 다룬다

`LabelForm.ResizeForm`(0x0600092d)은 폼 크기에 8.0을 곱해 정수로 변환한다.
mm 기준이라면 8 dots/mm, 약 203 dpi에 해당한다. 예를 들어 60mm는 480점이다.
요소 좌표·크기는 정수이며, `Shapes.DrawUnselected`(0x06000798)의 PageScale과
마우스 좌표의 zoom 나눗셈은 화면 확대와 저장 좌표를 분리하는 경로다.

이는 확인된 변환 경로의 해석이다. 모든 모델의 단위·반올림·원점과
실물 여백 보정까지 검증한 것은 아니다.

## 3. CAS 글꼴로 흑백 점 이미지를 만든다

`CPRString.GetRenderImage`(0x060007db)는 256,000바이트 버퍼를 할당하고,
현재 요소의 속성·좌표를 넘겨 네이티브 `SetString`을 호출한다.
`CommonFunc.ConvertByteArrayToBitmap`(0x0600073c)은 640×3200의 1비트 버퍼를
읽어 요청 크기의 흑백 이미지를 만든다. 640×3200÷8 = 256,000바이트다.
`CPRString.Draw`(0x060007da)는 이를 DrawImage로 캔버스에 그린다.

이 버퍼 크기를 저울의 최대 용지 크기라고 단정하면 안 된다.
화면 확대 시 보간과 실제 프린터의 물리적 오차도 별도다.
전체 버퍼를 순회하는 PC 구현을 휴대폰에 그대로 복제하는 것은 성능상 부적절하다.

### 기본 글꼴과 TTF는 별도 처리

- 한국어 경로는 `Fonts/FNT-1252-0949-KOR.ROM`을 선택한다.
  `frmMain.GetFontFilePath`(0x06000876), `LabelForm.LoadFontFile`(0x0600092b).
- `SetFontFilePath` → `FUN_10064030` → `FUN_10050cc0`에서 ROM 파일의
  헤더·메트릭·글자 데이터를 읽는다. OS 글꼴 이름만 지정하는 방식이 아니다.
- `FUN_100512d0`에는 TTF 경로도 있다. 선택 경로에서 글꼴 ID 101~109가
  9개 슬롯에 대응하고, `FUN_10065e90`이 `Fonts/TTFFont` 파일을 찾는다.
- 오류 문자열과 글리프 처리에서 FreeType 계열 사용이 추론된다. 정확한 버전은 미확인.
  `FUN_100666e0`은 글리프 폭·간격·줄 높이를 사용한다.
- TTF 경로에는 Windows ACP 기반 MultiByteToWideChar 호출이 있다.
  같은 글꼴 이름이어도 실제 파일·문자 인코딩이 다르면 결과가 달라질 수 있다.

폰에 같은 렌더링을 옮기려면 글꼴 파일·메트릭·인코딩·라이선스·기기 지원을 확인해야 한다.
Windows x86 DLL을 Android에서 그대로 사용할 수 있는 것은 아니다.

## 4. 줄바꿈과 자동 축소는 배치 계산의 일부다

PropertyString에는 Wordwrap, AutoShrink, MagnitudeX/Y, Interspacing,
LineSpacing, SingleFontID/DoubleFontID, AlignHorizontal/Vertical 등이 있다.
네이티브 `FUN_100641b0`이 이를 렌더러 상태로 복사한다.

- ROM 경로 `FUN_100512d0`은 개행·공백·글자 폭과 영역 폭·높이를 검사한다.
  확인한 높이 초과 분기에서는 AutoShrink가 켜져 있고 배율이 1보다 크면
  배율을 한 단계 낮춰 다시 배치한다.
- TTF 경로 `FUN_100666e0`도 글리프 폭으로 줄을 계산한다.
  Wordwrap에 따라 다음 줄로 이동하고, 확인한 높이 초과 분기에서는
  크기를 한 단계 줄여 배치 시작 지점으로 돌아간다.

따라서 완성된 글자 이미지를 그냥 비율 축소하는 것과는 다르다.
다만 모든 글꼴·폭 초과·회전 조합의 분기를 검증한 것은 아니다.
폼에 넣은 예시 글자와 실제 상품의 긴 성분 글자는 배치 결과가 달라질 수 있다.

## 5. 바코드도 종류에 따라 렌더러가 다르다

일반 바코드는 `CPRBarcode.GetRenderImage` → `CasPrtRender.SetBarcode` 경로다.
`FUN_10063bd0`은 유형·크기 등의 속성을 복사하고 계산된 폭을 돌려주는 경로가 있다.
QR은 `CPRBarcode.DrawQRCode`(0x060007e5)에서 ZintNet의
CreateBarcode/DrawBarcode를 사용하는 별도 경로다.
모든 바코드가 하나의 CAS 렌더러로 그려진다고 설명하면 틀린다.
실물 스캔성·여백·펌웨어 지원은 추가 검증 대상이다.

## 6. 저장과 전송

LFM은 폼 헤더·요소 속성·이미지를 구분한다. `Cl5k.Label.Make4Download`
(0x060000c8)는 모델·버전·전송 크기를 참고해 헤더/본문/이미지를 나눠 보낸다.
관측 문자열에는 `W06F...0101...`, `0102`, `0201`, `0202` 등이 있다.
이는 완성 프로토콜 명세가 아니며 그대로 운영에 투입하면 안 된다.
응답 처리는 있지만 폼 전체 재읽기와 원본 일치를 보장하는지는 미확인이다.
더 넓은 기능·통신 분석은 [라벨폼 분석](CL_WORKS_PRO_LABEL_FORM_REA_2026-10-24.md)을 참고한다.

## 우리 편집기와 비교할 때 주의할 점

우리 앱도 이미 TextPainter 기반 글자 비트맵 출력과 공유 배치 계산이 있다.
따라서 “우리 앱은 글자 명령만 보내서 틀린다”는 진단은 맞지 않는다.
확인한 소스는 `D:/codex-tmp/seacode-performance-20261021`의
`label_canvas.dart`, `text_bitmap_renderer.dart`, `text_layout_metrics.dart`,
`tspl_generator.dart`다. 운영 중 모든 폰의 빌드와 동일하다는 뜻은 아니다.

개선 검토의 핵심은 다음과 같다. 아직 수정한 내용이 아니다.

1. 편집 미리보기와 출력이 동일한 최종 도트 배치·글꼴 파일을 쓰는지 대조한다.
2. 글자 폭·높이·줄바꿈·축소·회전의 각 경로에서 반올림 차이를 검사한다.
3. 동일 폼의 미리보기 이미지와 실제 출력물을 비교해 원점·여백·배율을 보정한다.
4. 요소별 변경 시에만 다시 그리는 제한된 캐시로 휴대폰 부하를 억제한다.

## 핵심 증거 ID

| 범위 | REA evidence |
| --- | --- |
| 관리 코드 렌더·좌표 보조 타입 | ev_d40b74c774fa21287faef41427d4bb82a79bfa7dc1060fbced213f225d541dc1 |
| 관리→네이티브 선언 | ev_58c7084527251bec0a1fc018c8f7a288a502b1c5cf52e9a828169fdf864487e0 |
| SetString 0x10044d00 | ev_98525a5c21a2a8d15bbca7767ae0d36174a8ae0bb50ac5fa31b88dad4c4e1f78 |
| 속성 해석 0x100641b0 | ev_1fec4221a4aa5008788ae1245bf38670e38a165239a053a13981bd9ecfcbe2a6 |
| ROM 로더 0x10050cc0 | ev_03289196305b2cbb248300d582711789a2e975316d5b8eca31aa208cfe1dc1f1 |
| ROM 배치 0x100512d0 | ev_62085a574fbe3482c90de91e4b7e72596549f3cf88a7b22a59e6a8ebaab4da4c |
| TTF 로더 0x10065e90 | ev_b8e1a5e2c3b51aab03caeb1096776ae12a229cc5065e90116af4f232d0e8c71d |
| TTF 배치 0x100666e0 | ev_ac501c702d31bde3933fa4fbdc2f09be3d124bfeb49a81707e2db5e9575aa356 |
| 바코드 속성·호출 | ev_f39023f1722e41950a403bfa05ce8b2294a5652b40c7f9f6f25e0bacdc73d8f5 |

## 완료와 미확인

완료: 설치 바이너리 식별, 관리 코드의 미리보기/직렬화 분리,
네이티브 흑백 버퍼, ROM/TTF 분기, 일부 줄바꿈·축소 경로 정적 확인.
증거 내보내기 후 네이티브 분석 대상을 닫았다.

미확인: 실제 출력 일치, 저울 펌웨어 내부 구현, 모든 폰트·필드 유형,
전송 왕복 무손실, 실제 매장 폼의 단위·원점 보정, 글꼴 배포 권리.
따라서 이번 분석만으로 우리 앱의 출력 오차 원인을 확정하지 않는다.
