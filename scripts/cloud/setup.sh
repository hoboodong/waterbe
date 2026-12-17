#!/usr/bin/env bash
# Restore the development toolchain only. No workers, credentials or publishing.
set -euo pipefail
umask 077
here=$(cd "$(dirname "$0")" && pwd -P)
source "$here/env.sh"
case "${1:-}" in
    --check) check_only=1 ;;
    '') check_only=0 ;;
    *) echo 'Usage: bash scripts/cloud/setup.sh [--check]' >&2; exit 2 ;;
esac

for tool in python3 uv git curl tar xz unzip sha256sum node npm tesseract; do
    command -v "$tool" >/dev/null || { echo "Missing system tool: $tool" >&2; exit 1; }
done
[[ -r /usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc ]] || { echo 'Missing Noto CJK' >&2; exit 1; }

# The two companion repositories may be absent in a Waterbe-only chat.
requirements=()
modules=()
if [[ -d "$WORKSPACE/seacode_new" ]]; then
    requirements+=(-r "$WORKSPACE/seacode_new/scripts/requirements.txt"
                   -r "$WORKSPACE/seacode_new/scripts/requirements-miniapp-release.txt")
    modules+=(yaml requests cryptography)
else
    echo 'SeaCode checkout absent. APK verification unavailable.' >&2
fi
if [[ -d "$WORKSPACE/cascl5200" ]]; then
    requirements+=(-r "$WORKSPACE/cascl5200/scale-data/requirements-worker.txt")
    modules+=(supabase)
else
    echo 'CAS checkout absent. CAS tests unavailable.' >&2
fi

python_env() {
    local dir=$1 imports=$2
    shift 2
    if (( ! check_only )); then
        if [[ ! -x "$dir/bin/python" ]]; then
            uv venv --python 3.11 "$dir"
        fi
        uv pip install --python "$dir/bin/python" "$@"
    fi
    [[ -x "$dir/bin/python" ]] || { echo "Missing venv: $dir" >&2; return 1; }
    uv pip check --python "$dir/bin/python"
    "$dir/bin/python" -B - "$imports" <<'PY'
import importlib.util
import sys

if sys.version_info[:2] != (3, 11):
    sys.exit('Expected Python 3.11 in ' + sys.prefix)
for module in sys.argv[1].split():
    if importlib.util.find_spec(module) is None:
        sys.exit('Missing Python module: ' + module)
PY
}

python_env "$WATERBE_DIR/.venv" 'mcp yaml requests openpyxl' \
    PyYAML requests openpyxl==3.1.5 -r "$WATERBE_DIR/config/mcp-runtime-requirements.txt"
if (( ${#requirements[@]} )); then
    python_env "$WORKSPACE/.waterbe-tools" "${modules[*]}" "${requirements[@]}"
fi
python_env "$WORKSPACE/.waterbe-ocr" 'paddle paddleocr cv2' \
    -r "$WATERBE_DIR/config/central-runtime-requirements.txt"

# Keep incomplete downloads outside the final install locations.
if (( ! check_only )); then
    mkdir -p "$TOOLS" "$ANDROID_USER_HOME" "$TOOLS/ocr-home"
    stage=$(mktemp -d "$TOOLS/.install.XXXXXXXX")
    trap 'python3 -c "import shutil,sys; shutil.rmtree(sys.argv[1])" "$stage"' EXIT
fi
cd "$TOOLS"
download() {
    local filename=$1 checksum=$2 url=$3
    if [[ -s $filename ]] && echo "$checksum  $filename" | sha256sum -c --status; then
        return
    fi
    if (( check_only )); then
        echo "Missing or corrupt: $filename" >&2
        return 1
    fi
    curl --retry 2 -fsSL "$url" -o "$stage/$filename"
    echo "$checksum  $stage/$filename" | sha256sum -c -
    mv "$stage/$filename" "$filename"
}

download kor.traineddata 6b85e11d9bbf07863b97b3523b1b112844c43e713df8b66418a081fd1060b3b2 \
    https://raw.githubusercontent.com/tesseract-ocr/tessdata_fast/4.1.0/kor.traineddata
if (( ! check_only )); then
    HOME="$TOOLS/ocr-home" "$WORKSPACE/.waterbe-ocr/bin/python" -B "$here/check_ocr.py"
fi
for model in PP-OCRv5_mobile_det korean_PP-OCRv5_mobile_rec; do
    test -s "$TOOLS/ocr-home/.paddlex/official_models/$model/inference.pdiparams" || {
        echo "Missing OCR model: $model" >&2; exit 1;
    }
done

if (( ! check_only )) && [[ ! -x jdk/bin/javac ]]; then
    download jdk.tar.gz 0b0ac5eab6db6abaec68c9913bcddb31321e5da411c45073d520d9c125e6f7b4 \
        'https://github.com/adoptium/temurin17-binaries/releases/download/jdk-17.0.21.1%2B2/OpenJDK17U-jdk_x64_linux_hotspot_17.0.21.1_2.tar.gz'
    mkdir "$stage/jdk"
    tar -xzf jdk.tar.gz -C "$stage/jdk" --strip-components=1
    mv -T "$stage/jdk" jdk
fi
"$JAVA_HOME/bin/javac" -version | grep '^javac 17\.'
download gradle.zip 61ad310d3c7d3e5da131b76bbf22b5a4c0786e9d892dae8c1658d4b484de3caa \
    https://services.gradle.org/distributions/gradle-8.14-bin.zip
if (( ! check_only )) && [[ ! -x gradle-8.14/bin/gradle ]]; then
    unzip -q gradle.zip -d "$stage"
    mv -T "$stage/gradle-8.14" gradle-8.14
fi
test -x gradle-8.14/bin/gradle

sdkmanager="$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager"
if (( ! check_only )) && [[ ! -x $sdkmanager ]]; then
    download tools.zip 7ec965280a073311c339e571cd5de778b9975026cfcbe79f2b1cdcb1e15317ee \
        https://dl.google.com/android/repository/commandlinetools-linux-13114758_latest.zip
    unzip -q tools.zip -d "$stage"
    mkdir -p "$ANDROID_HOME/cmdline-tools"
    mv -T "$stage/cmdline-tools" "$ANDROID_HOME/cmdline-tools/latest"
fi
if (( ! check_only )); then
    if [[ ${ACCEPT_ANDROID_SDK_LICENSES:-0} == 1 ]]; then
        # Only valid after the user has accepted the Android SDK terms.
        (set +o pipefail; yes | "$sdkmanager" --sdk_root="$ANDROID_HOME" --licenses)
    elif [[ ! -s "$ANDROID_HOME/licenses/android-sdk-license" ]]; then
        echo 'Android SDK license consent required. Review the terms before setting ACCEPT_ANDROID_SDK_LICENSES=1.' >&2
        exit 1
    fi
    "$sdkmanager" --sdk_root="$ANDROID_HOME" platform-tools 'platforms;android-'{33,34,35,36} \
        'build-tools;35.0.0' 'build-tools;36.0.0' 'ndk;28.2.13676358' 'cmake;3.22.1' </dev/null
fi
test -x "$sdkmanager" && test -s "$ANDROID_HOME/licenses/android-sdk-license" || {
    echo 'Android SDK tools or license missing' >&2; exit 1;
}
for api in 33 34 35 36; do test -s "$ANDROID_HOME/platforms/android-$api/android.jar"; done
for item in build-tools/{35,36}.0.0/{aapt,apksigner} ndk/28.2.13676358/ndk-build cmake/3.22.1/bin/cmake platform-tools/adb; do
    test -x "$ANDROID_HOME/$item" || { echo "Missing Android component: $item" >&2; exit 1; }
done

if (( ! check_only )) && [[ ! -x flutter/bin/flutter ]]; then
    download flutter.tar.xz 503b3e6b7d352fca5d21b6474eca95ad544d8fc3b053782eab63a360c7fc7569 \
        https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_3.41.6-stable.tar.xz
    tar -xf flutter.tar.xz -C "$stage"
    mv -T "$stage/flutter" flutter
fi
[[ -x flutter/bin/flutter && $(git -C flutter rev-parse HEAD) == db50e20168db8fee486b9abf32fc912de3bc5b6a ]] || {
    echo 'Expected Flutter 3.41.6 in .devtools/flutter' >&2; exit 1;
}
if (( ! check_only )); then
    flutter --version
    flutter precache --android
fi
for arch in arm arm64 x64; do
    test -s "flutter/bin/cache/artifacts/engine/android-$arch/flutter.jar"
done
echo 'Waterbe Cloud tools OK'
