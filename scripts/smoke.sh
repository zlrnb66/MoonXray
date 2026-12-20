#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

out="$(mktemp)"
trap 'rm -f "$out"' EXIT

# 1. Normal report on the recorded real trace.
moon run cmd/main -- report fixtures/sample-native-build.trace.json --top 4 >"$out"
grep -q '^Build total   1222.73 ms$' "$out"
grep -q '^Phase root    run_build_rr (1221.52 ms)$' "$out"
grep -q '^Events 2639 | spans 1072 | threads 36 | n2 tasks 8$' "$out"
grep -q 'execute_build' "$out"
grep -q 'n2.task time (sum) 2397.07 ms | peak concurrency 3' "$out"

# 2. Same trace twice: the gate must pass with exit code 0.
moon run cmd/main -- diff fixtures/sample-native-build.trace.json fixtures/sample-native-build.trace.json --max-regression-ms 1 >"$out"
grep -q 'REGRESSION GATE: PASS' "$out"

# 3. Warm -> cold trace: +279.06 ms must fail a 200 ms budget with exit code 1.
set +e
moon run cmd/main -- diff fixtures/demo-warm.trace.json fixtures/demo-cold.trace.json --max-regression-ms 200 --top 3 >"$out"
code=$?
set -e
if [ "$code" -ne 1 ]; then
  echo "expected gate exit 1, got $code" >&2
  cat "$out" >&2
  exit 1
fi
grep -q 'REGRESSION GATE: FAIL' "$out"

# 4. JSON baseline round trip: report -> JSON file -> diff should be valid and green.
moon run cmd/main -- report fixtures/sample-native-build.trace.json --format json >"$out"
moon run cmd/main -- diff "$out" fixtures/sample-native-build.trace.json >/dev/null

echo "smoke tests passed"
