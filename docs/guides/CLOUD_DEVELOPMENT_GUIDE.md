# 워터비 클라우드 개발 환경

Codex Cloud의 Linux x86_64 개발 작업에 사용한다. 운영 워커와 매장 연결은
[운영 실행 기준](OPERATING_EXECUTION_GUIDE.md)을 따른다. 이 절차는 운영 접속·동기화·서명키 사용·앱 게시를 수행하지 않는다.

## 새 채팅에서 시작하기

1. [최신 커밋 확인](GUIDE_MAINTENANCE_GUIDE.md#세션-시작-최신-커밋-확인) 후 워터비 저장소에서 실행한다.
   GitHub 연동만으로 설치 명령이 실행되지는 않는다. 이 지침을 읽는 에이전트가 상태를 확인하고 필요할 때 설치한다.
2. 기본 위치는 `/workspace/waterbe`다. 같은 상위 폴더에 `seacode_new`, `cascl5200`이 있으면 해당 Python 의존성도 준비한다.
   필요한 저장소가 없으면 연결 범위에서 해당 저장소를 준비하고 다시 검사한다. 기존 작업본과 미커밋 변경은 보존한다.
   시코드와 CAS가 없는 경우에는 검사 결과에 해당 프로젝트가 제외됐다고 명시한다.
3. 매 세션의 첫 개발 작업 전에 [설치 스크립트](../../scripts/cloud/setup.sh)의 검사 모드를 실행한다.

```bash
bash scripts/cloud/setup.sh --check
```

`Waterbe Cloud tools OK`가 나오면 설치를 건너뛴다. 실패하면 출력에서 누락된 구성 요소를 확인한다.
이미지에 Bash, Git, Python 3, uv, curl, xz, tar, unzip, Node.js, npm, Tesseract와 Noto CJK가 필요하다.
패키지 관리자 기본 허용 목록과 `storage.googleapis.com`, `paddle-model-ecology.bj.bcebos.com` 접근이 필요하다.
허용 범위를 임의로 넓히거나 인증 정보를 복사하지 않는다.

## 설치와 재사용

개발 환경 복원이 필요하면 다음 명령을 실행한다. Android SDK 라이선스 동의가 해당 사용자와 환경에 대해 확인됐을 때만
아래 동의 옵션을 사용한다. 기존 라이선스가 있으면 옵션 없이도 설치할 수 있다. 동의 여부가 불명확하면 자동 수락하지 않는다.

```bash
ACCEPT_ANDROID_SDK_LICENSES=1 bash scripts/cloud/setup.sh
bash scripts/cloud/setup.sh --check
```

셸이 바뀔 때마다 [환경 설정](../../scripts/cloud/env.sh)을 불러온다.

```bash
source scripts/cloud/env.sh
flutter --version
sdkmanager --list_installed
```

- 워터비 Python은 `.venv/bin/python`, 보조 프로젝트는 `$WORKSPACE/.waterbe-tools/bin/python`,
  OCR은 `$WORKSPACE/.waterbe-ocr/bin/python`을 쓴다. OCR 모델 홈은 `$TOOLS/ocr-home`이다.
  설치 시 [한글 OCR 검사](../../scripts/cloud/check_ocr.py)가 생성한 테스트 이미지로 두 엔진을 검증한다.
- 도구는 저장소 밖 `$WORKSPACE/.devtools`에 있다. Flutter 3.41.6, JDK 17, Gradle 8.14,
  Android API 33~36, Build Tools 35·36, NDK 28.2.13676358, CMake 3.22.1을 사용한다.
  다운로드 해시나 Flutter 커밋이 다르면 중단하고 출처와 버전을 확인한다. 기존 설치를 강제로 지우지 않는다.
- 같은 작업 공간의 캐시는 재사용한다. 새 작업 공간에서는 최초 설치 시간이 걸리며 네트워크 정책과 저장소 권한에 따라 복원 범위가 달라진다.
  GitHub 푸시로 클라우드 환경 스냅샷이 게시되지는 않는다.

## 요청별 검증

[로컬 지침 검색](../../scripts/cloud/guides.py)은 기존 [워터비 MCP](WATERBE_MCP_GUIDE.md)에서
시작 정보, 지침 검색, 지침 읽기만 제공한다. `--stdio`는 클라이언트가 필요할 때 실행한다.

```bash
.venv/bin/python -B scripts/cloud/guides.py --check
.venv/bin/python -B scripts/cloud/guides.py --find 저울
.venv/bin/python -m unittest discover -s tests
.venv/bin/python -m unittest discover -s scripts/tests
```

시코드 디버그 빌드 검증 요청이 있을 때만 시코드의 AGENTS.md를 읽고
[디버그 검사](../../scripts/cloud/verify-apk.sh)를 실행한다.

```bash
bash scripts/cloud/verify-apk.sh
```

이 검사는 시코드 HEAD의 임시 사본만 사용한다. 미커밋 코드는 포함하지 않는다.
백엔드 주소와 공개 키는 테스트 값으로 바꾸고 pubspec.lock을 유지한다.
ARMv7, ARM64, x86_64 각각의 디버그 서명, 압축 무결성, ABI와 테스트 설정을 확인한다.
결과에는 검증 커밋과 성공·실패 범위를 기록한다. 종료할 때 임시 키와 APK를 정리한다.
실기기 동작과 운영 상태는 별도 확인 사항이다.
