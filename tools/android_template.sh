#!/usr/bin/env bash
# Build against public SDK 36. The stock template stays untouched.
set -euo pipefail
dir="$1"
mode="${2:-debug}"
case "$mode" in debug|release) ;; *) echo "Unsupported template type" >&2; exit 2 ;; esac
sdk="${ANDROID_HOME:?Set ANDROID_HOME}/platforms/android-36/android.jar"
stock="${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates/4.7.2.stable/android_${mode}.apk"
if [[ $mode == debug ]]; then stock="${GODOT_ANDROID_TEMPLATE:-$stock}"; fi

mkdir -p "$dir"/{classes,test,dex}
compiler=(java -m jdk.compiler/com.sun.tools.javac.Main -source 8 -target 8 -Xlint:-options)
"${compiler[@]}" -cp "$sdk" -d "$dir/classes" platform/mobile/Refresh.java
"${compiler[@]}" -cp "$sdk:$dir/classes" -d "$dir/test" tests/RefreshTest.java
java -cp "$sdk:$dir/classes:$dir/test" org.aimbridge.display.RefreshTest
d8 --min-api 24 --lib "$sdk" --output "$dir/dex" "$dir"/classes/org/aimbridge/display/*.class
cp "$stock" "$dir/template.apk"
python3 - "$dir" <<'PY'
from pathlib import Path
from zipfile import ZipFile
import sys
root = Path(sys.argv[1])
with ZipFile(root / "template.apk", "a") as apk:
    assert "classes.dex" in apk.namelist()
    n = 2
    while f"classes{n}.dex" in apk.namelist():
        n += 1
    apk.write(root / "dex/classes.dex", f"classes{n}.dex")
PY
