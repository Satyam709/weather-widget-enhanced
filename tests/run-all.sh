#!/bin/sh
# Runs every automated test.
#   tests/run-all.sh          unit (Node) + UI (qmltestrunner, offscreen)
#   tests/run-all.sh --e2e    also the end-to-end smoke test (needs network,
#                             kwin_wayland and spectacle; runs invisibly)
set -u
cd "$(dirname "$0")/.."
status=0
echo "== Unit tests (node --test)"
node --test tests/unit/*.test.js || status=1
echo
echo "== UI tests (qmltestrunner)"
tests/run-qml-tests.sh 2>&1 | grep -E "^(PASS|FAIL|Totals)|Actual|Expected|Loc:" || true
tests/run-qml-tests.sh >/dev/null 2>&1 || status=1
if [ "${1:-}" = "--e2e" ]; then
    echo
    echo "== End-to-end smoke test"
    tests/e2e/smoke.sh || status=1
fi
echo
[ $status -eq 0 ] && echo "ALL TESTS PASSED" || echo "SOME TESTS FAILED"
exit $status
