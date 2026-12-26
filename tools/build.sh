#!/usr/bin/env bash
# Export from a clean staging directory so the Android manifest and project.binary
# agree even when the exporter looks up the literal ".mobile" project setting.
set -euo pipefail
cd "$(dirname "$0")/.."
root="$PWD"
mode="${AIMVECTOR_BUILD_TYPE:-debug}"
case "$mode" in
  debug) ;;
  release)
    : "${GODOT_ANDROID_KEYSTORE_RELEASE_PATH:?Set release keystore path}"
    : "${GODOT_ANDROID_KEYSTORE_RELEASE_USER:?Set release alias}"
    : "${GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD:?Set release password}"
    : "${AIMVECTOR_CERT_SHA256:?Set expected release certificate SHA-256}"
    test -s "$GODOT_ANDROID_KEYSTORE_RELEASE_PATH"
    expected_cert=${AIMVECTOR_CERT_SHA256//:/}
    expected_cert=${expected_cert,,}
    [[ $expected_cert =~ ^[0-9a-f]{64}$ ]] || { echo "Invalid expected certificate fingerprint" >&2; exit 2; }
    ;;
  *) echo "Unsupported build type: $mode" >&2; exit 2 ;;
esac
mkdir -p build
engine="${GODOT:-godot}"
stage="$(mktemp -d "$root/build/.stage.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT
cp -R project.godot export_presets.cfg main.tscn core ui training assets "$stage/"
bash tools/android_template.sh "$stage/.mobile" "$mode"
sed -i '/^\[preset\.[01]\.options\]/a custom_template/'"$mode"'="res://.mobile/template.apk"' "$stage/export_presets.cfg"
sed -i 's/^custom_features=""/custom_features="aimbridge_refresh"/' "$stage/export_presets.cfg"
renderers=(Mobile Compatibility)
if [[ ${1:-} == Mobile ]]; then renderers=(Mobile); fi
for renderer in "${renderers[@]}"; do
    if [[ $renderer == Compatibility ]]; then
        sed -i 's/^renderer\/rendering_method\(\.mobile\)\?="mobile"/renderer\/rendering_method\1="gl_compatibility"/; s/"Mobile"/"GL Compatibility"/' "$stage/project.godot"
    fi
    apk="$root/build/AimVector-$renderer-$mode.apk"
    "$engine" --headless --path "$stage" --editor --import
    "$engine" --headless --path "$stage" "--export-$mode" "Android $renderer" "$apk"
    test -s "$apk"
    apksigner verify "$apk"
    if [[ $mode == release ]]; then
        report=$(LC_ALL=C apksigner verify --print-certs "$apk")
        got=$(awk '/^Signer #[0-9]+ certificate SHA-256 digest: / {print tolower($NF)}' <<<"$report")
        [[ "$got" == "$expected_cert" ]] || { echo "Release certificate mismatch" >&2; exit 1; }
        badging=$(aapt2 dump badging "$apk")
        if grep -q '^application-debuggable' <<<"$badging"; then
            echo "Release APK is debuggable" >&2; exit 1
        fi
    fi
    zipalign -c -P 16 4 "$apk"
    tree="$(aapt2 dump xmltree "$apk" --file AndroidManifest.xml)"
    grep -F "org.aimbridge.trainer" <<<"$tree" > /dev/null
    grep -F "android:screenOrientation" <<<"$tree" | grep -Eq "=(0x0+|0)( |$)"
    if grep -q 'E: uses-permission' <<<"$tree"; then
        echo "Unexpected permission request" >&2
        exit 1
    fi
    expected=mobile
    if [[ $renderer == Compatibility ]]; then expected=gl_compatibility; fi
    grep -A2 'org.godotengine.rendering.method' <<<"$tree" | grep -F "\"$expected\""
    test "$(unzip -Z1 "$apk" | awk -F/ '/^lib\// {print $2}' | sort -u)" = arm64-v8a
    python3 - "$apk" <<'PY'
from zipfile import ZipFile
import sys
with ZipFile(sys.argv[1]) as apk:
    dex = [f for f in apk.namelist() if f.startswith("classes") and f.endswith(".dex")]
    assert any(b"Lorg/aimbridge/display/Refresh;" in apk.read(f) for f in dex)
    assert b"aimbridge_refresh" in apk.read("assets/project.binary")
    assert not any(f.endswith((".apk", ".java", ".class")) for f in apk.namelist())
PY
    sha256sum "$apk"
done
