#!/usr/bin/env bash
# Verify SeaCode HEAD in a disposable directory. Only debug signing is used.
set -euo pipefail
umask 077
source "$(dirname "$0")/env.sh"
repo="$WORKSPACE/seacode_new"
commit=$(git -C "$repo" rev-parse HEAD)
echo "SeaCode $commit"
mkdir -p "$WORKSPACE/scratch"
build=$(mktemp -d "$WORKSPACE/scratch/waterbe-build.XXXXXXXX")
trap 'python3 -c "import shutil,sys; shutil.rmtree(sys.argv[1])" "$build"' EXIT
export ANDROID_USER_HOME="$build/android-user"
unset ANDROID_SDK_HOME
mkdir -p "$build/app" "$ANDROID_USER_HOME"
git -C "$repo" archive "$commit" -- android assets lib pubspec.lock pubspec.yaml .metadata \
    ':!*.env' ':!*.jks' ':!*.keystore' ':!*.pem' ':!*.p12' ':!*.key' \
    ':!**/key.properties' ':!**/google-services.json' | tar -xf - -C "$build/app"
cd "$build/app"
python3 - <<'PY'
from pathlib import Path
import re
provider=Path("lib/core/supabase_provider.dart")
if provider.is_symlink() or not provider.resolve().is_relative_to(Path.cwd()):
    raise SystemExit('Unexpected backend path')
s=provider.read_text()
for name,value in [('supabaseUrl','https://offline.invalid'),('supabaseAnonKey','offline-test')]:
    s,n=re.subn(r"(const "+name+r"\s*=\s*)'[^']+';",r"\g<1>'"+value+"';",s)
    if n!=1: raise SystemExit('Check backend constants before continuing')
provider.write_text(s)
for f in Path('.').rglob('*'):
    if f.is_symlink(): raise SystemExit("Unexpected symlink in build input")
    if not f.is_file(): continue
    if f.name.startswith('.env') or re.search(rb'-----BEGIN [A-Z ]*PRIVATE KEY-----|sb_secret_|eyJ[\w-]{20,}\.[\w-]+\.|\.supabase\.co\b|AIza[\w-]{35}',f.read_bytes()):
        raise SystemExit("Review build input: "+str(f))
PY
wrapper=android/gradle/wrapper/gradle-wrapper.properties
sed -i "s#^distributionUrl=.*#distributionUrl=file://$TOOLS/gradle.zip#" "$wrapper"
echo 'distributionSha256Sum=61ad310d3c7d3e5da131b76bbf22b5a4c0786e9d892dae8c1658d4b484de3caa' >> "$wrapper"
# Pass verified upstream binaries to the sqlite3 hook through its local-file mode.
sqlite_dir="$TOOLS/sqlite3-3.3.1"
mkdir -p "$sqlite_dir"
while read -r hash arch; do
  name=libsqlite3.$arch.android.so
  if [ ! -s "$sqlite_dir/$name" ]; then
    curl --retry 2 -fsSL "https://github.com/simolus3/sqlite3.dart/releases/download/sqlite3-3.3.1/$name" -o "$build/$name"
    echo "$hash  $build/$name" | sha256sum -c -
    mv "$build/$name" "$sqlite_dir/$name"
  fi
  echo "$hash  $sqlite_dir/$name" | sha256sum -c -
done <<'HASHES'
72d43c7c7119947ce2a7525bd63c4795b3cea250c09dba98c4fb9e52c7dbec82 arm
cf2378ec6fa20479184d6c44b03c332343d2e0f5c648591f5302dca27ed41a94 arm64
2f235dff75b348ee62e5ae01177ea77ce1b1c9ebae7cb1a499319e7c82ec1358 x64
HASHES
mkdir sqlite-native
cp "$sqlite_dir"/libsqlite3.*.android.so sqlite-native/
cat >>pubspec.yaml <<'HOOK'

hooks:
  user_defines:
    sqlite3:
      source: test-sqlite3
      directory: sqlite-native/
HOOK
flutter pub get --enforce-lockfile
flutter build apk --debug --split-per-abi --no-pub
git -C "$repo" show "$commit:pubspec.lock" | cmp - pubspec.lock
tools="$ANDROID_HOME/build-tools/36.0.0"
for abi in armeabi-v7a arm64-v8a x86_64; do
  apk="build/app/outputs/flutter-apk/app-$abi-debug.apk"
  test -s "$apk"
  "$tools/apksigner" verify --verbose --print-certs "$apk" > "$build/signature"
  grep -F 'Verified using v2 scheme (APK Signature Scheme v2): true' "$build/signature"
  grep -q 'CN=Android Debug' "$build/signature"
  unzip -tq "$apk"
  "$tools/aapt" dump badging "$apk" > "$build/info"
  grep -E '^(package:|native-code:|application-debuggable)' "$build/info"
  grep -q '^application-debuggable' "$build/info"
  grep -q "^package: name='com.sdg.seacode.seacode_new'" "$build/info"
  python3 -I - "$apk" "$abi" <<'PY'
import re,sys,zipfile
with zipfile.ZipFile(sys.argv[1]) as z:
    libs={p.split('/')[1] for p in z.namelist() if p.startswith('lib/') and p.endswith('.so')}
    assert libs=={sys.argv[2]},libs
    assert 'lib/'+sys.argv[2]+'/libflutter.so' in z.namelist()
    assert 'lib/'+sys.argv[2]+'/libsqlite3.so' in z.namelist()
    kernel=z.read('assets/flutter_assets/kernel_blob.bin')
    assert b'https://offline.invalid' in kernel and b'offline-test' in kernel
    del kernel
    for p in z.namelist():
        if re.search(r'(?i)(^|/)(key\.properties|google-services\.json|\.env(\..*)?|[^/]*\.(env|key|pem|p12|jks|keystore))$',p):
            raise SystemExit("Unexpected file in APK")
        data=z.read(p)
        # Flutter debug kernels include SDK comments and PEM parser delimiters.
        if p=='assets/flutter_assets/kernel_blob.bin':
            for example in (b'<ref>.storage.supabase.co', b'project-ref.supabase.co', b'project-ref.storage.supabase.co'):
                data=data.replace(example,b'')
        if re.search(rb'-----BEGIN [A-Z ]*PRIVATE KEY-----\s*[a-zA-Z0-9+/]{24}|sb_secret_|eyJ[\w-]{20,}\.[\w-]+\.|\.supabase\.co\b|AIza[\w-]{35}',data):
            raise SystemExit("Review APK configuration: "+p)
PY
  stat -c '%s bytes' "$apk"
  sha256sum "$apk"
done
