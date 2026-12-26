#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
engine="${GODOT:-godot}"
mkdir -p build
"$engine" --headless --editor --import 2>&1 | tee build/import.log
for suite in run gridshot v13 v14 v20 v21 kite kite_lab_ui; do
    log="build/tests-$suite.log"
    timeout 120 "$engine" --headless --script "tests/$suite.gd" 2>&1 | tee "$log"
    grep -Eq '^[[:alpha:]]+: [0-9]+ checks, 0 failures$' "$log"
    if grep -E 'SCRIPT ERROR|^ERROR:' build/import.log "$log"; then exit 1; fi
done
