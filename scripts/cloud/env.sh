# Source this in the current Bash session. Do not edit global shell profiles.
WATERBE_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)
WORKSPACE=$(dirname "$WATERBE_DIR")
if [[ "$WORKSPACE/" != /workspace/* || $(uname -sm) != 'Linux x86_64' ]]; then
    echo 'Waterbe Cloud requires Linux x86_64 under /workspace.' >&2
    return 1
fi
TOOLS="$WORKSPACE/.devtools"
export JAVA_HOME="$TOOLS/jdk" ANDROID_HOME="$TOOLS/android"
export GRADLE_USER_HOME="$TOOLS/gradle-home" ANDROID_USER_HOME="$TOOLS/android-user"
export PUB_CACHE="$TOOLS/pub-cache" UV_SYSTEM_CERTS=true
export UV_CACHE_DIR="$WORKSPACE/.uv-cache" UV_PYTHON_INSTALL_DIR="$WORKSPACE/.uv-python"
export PATH="$JAVA_HOME/bin:$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$TOOLS/gradle-8.14/bin:$TOOLS/flutter/bin:$PATH"
export PADDLE_PDX_MODEL_SOURCE=BOS PADDLE_PDX_DISABLE_MODEL_SOURCE_CHECK=True FLAGS_use_mkldnn=0
export CI=true FLUTTER_SUPPRESS_ANALYTICS=true
# Java does not pick up the Cloud HTTP proxy automatically. Never copy credentials.
if [[ ${WATERBE_JAVA_ENV:-} != 1 ]]; then
    proxy_options=$(python3 - <<'PY'
import os
from urllib.parse import urlsplit

for scheme in ('http', 'https'):
    proxy = urlsplit(os.getenv(scheme + '_proxy') or os.getenv(scheme.upper() + '_PROXY', ''))
    if proxy.hostname and proxy.port:
        print(f'-D{scheme}.proxyHost={proxy.hostname} -D{scheme}.proxyPort={proxy.port}', end=' ')
PY
)
    export JAVA_TOOL_OPTIONS="-Djavax.net.ssl.trustStore=/etc/ssl/certs/java/cacerts ${JAVA_TOOL_OPTIONS:-} $proxy_options"
    export WATERBE_JAVA_ENV=1
    unset proxy_options
fi
