#!/usr/bin/env bash
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
for t in "$HERE"/launcher-smoke-test.sh "$HERE"/update-resolver-test.sh "$HERE"/update-apply-test.sh; do
    echo "=== $(basename "$t") ==="
    bash "$t"
done
echo "ALL RUNTIME TESTS PASSED"
