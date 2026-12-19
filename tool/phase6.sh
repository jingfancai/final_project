#!/usr/bin/env bash
# Run from any directory. Test servers use temporary files and random loopback ports.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
logdir=$(mktemp -d "${TMPDIR:-/tmp}/booklet-phase6.XXXXXX") || exit 1
failed=0
check() {
  local name=$1
  shift
  if "$@" >"$logdir/$name.log" 2>&1; then
    echo "PASS $name"
    tail -1 "$logdir/$name.log"
  else
    echo "FAIL $name"
    tail -6 "$logdir/$name.log"
    failed=1
  fi
}
echo "로그 $logdir"
if [[ ! -d mock_server/node_modules/json-server ]]; then
  check npm npm ci --prefix mock_server
fi
check server node --test mock_server/test/*.js
check packages flutter pub get
check format dart format --output=none --set-exit-if-changed lib test tool
check analyze flutter analyze
check tests flutter test --reporter expanded
check integration flutter test tool/server_integration_test.dart --reporter expanded
check web flutter build web
check ios flutter build ios --release --no-codesign
exit "$failed"
