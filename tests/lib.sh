#!/usr/bin/env bash
# Shared helpers for runtime tests. Every test runs against a temp HOME and never
# touches the real Termux install.
set -u

ROOT="${ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"

fail() { echo "FAIL: $*" >&2; exit 1; }
pass() { echo "ok - $*"; }

assert_eq() {
    local got="$1" want="$2" msg="$3"
    [ "$got" = "$want" ] || fail "$msg (got '$got', want '$want')"
    pass "$msg"
}

assert_contains() {
    case "$1" in
        *"$2"*) pass "$3" ;;
        *) fail "$3 (missing '$2' in output: $1)" ;;
    esac
}

assert_file() {
    [ -f "$1" ] || fail "${2:-expected file: $1}"
    pass "${2:-file exists: $1}"
}

assert_status() {
    local want="$1" got="$2" msg="$3"
    [ "$got" -eq "$want" ] || fail "$msg (status $got, want $want)"
    pass "$msg"
}

make_tmp() { mktemp -d "${TMPDIR:-/tmp}/tu-test.XXXXXX"; }

read_version_var() {
    grep -m1 "^$1=" "$ROOT/VERSION" | cut -d= -f2- | tr -d '\r'
}

render_launcher() {
    local out="$1" iver cliver
    iver="$(read_version_var INSTALLER_VERSION)"
    cliver="$(read_version_var OPENCODE_CLI_VERSION)"
    awk '/^cat << '\''EOF'\'' > "\$LOCAL_BIN\/opencode"$/{f=1;next} f&&/^EOF$/{exit} f' "$ROOT/install.sh" \
        | sed "s/__INSTALLER_VERSION__/$iver/g; s/__OPENCODE_CLI_VERSION__/$cliver/g" > "$out"
    [ -s "$out" ] || fail "failed to render launcher from install.sh"
}

render_launcher_functions() {
    local out="$1" cut
    render_launcher "$out"
    cut="$(grep -n '^if \[ "\${1:-}" = "config" \]; then$' "$out" | head -n1 | cut -d: -f1)"
    [ -n "$cut" ] || fail "could not find launcher dispatch marker"
    sed -n "1,$((cut - 1))p" "$out" | sed '/^set -euo pipefail$/d' > "${out}.funcs"
    printf '%s\n' "${out}.funcs"
}
