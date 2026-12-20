#!/usr/bin/env bash
# Single local gate before tagging/pushing. Mirrors CI runtime tests.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT" || exit 1
rc=0
step() {
    echo "=== $* ==="
    "$@" || { echo "FAILED: $*"; rc=1; }
}

step bash -n install.sh uninstall.sh diagnose.sh
step bash -n core/provision-ubuntu.sh
step bash -n scripts/check-versions.sh scripts/preflight.sh scripts/release.sh
step bash -n device-fixes/unbound-variable.sh device-fixes/EXAMPLE.sh
step python3 scripts/check-jsonc.py opencode.example.jsonc config.example.json
step bash scripts/check-versions.sh

if command -v shellcheck >/dev/null 2>&1; then
    step shellcheck -S error install.sh uninstall.sh diagnose.sh core/provision-ubuntu.sh
    step shellcheck -S warning scripts/preflight.sh scripts/release.sh
else
    echo "=== shellcheck skipped (not installed) ==="
fi

if [ "$rc" -eq 0 ]; then
    echo "PREFLIGHT PASSED"
else
    echo "PREFLIGHT FAILED"
fi
exit "$rc"
