#!/usr/bin/env bash
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
. "$HERE/lib.sh"

tmp="$(make_tmp)"
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp/home"
export TMPDIR="$tmp/tmp"
mkdir -p "$HOME" "$TMPDIR"

launcher="$tmp/opencode"
funcs="$(render_launcher_functions "$launcher")"
# shellcheck disable=SC1090
source "$funcs"

mkdir -p "$tmp/bin"
cat > "$tmp/bin/curl" <<'STUB'
#!/usr/bin/env bash
all="$*"
case "$all" in
    *raw.githubusercontent.com*)
        [ -n "${STUB_RAW:-}" ] || exit 22
        printf '%s\n' "$STUB_RAW" ;;
    *cdn.jsdelivr.net*)
        [ -n "${STUB_JD:-}" ] || exit 22
        printf '%s\n' "$STUB_JD" ;;
    *api.github.com*)
        [ -n "${STUB_API:-}" ] || exit 22
        printf '%s\n' "$STUB_API" ;;
    *) exit 22 ;;
esac
STUB
chmod +x "$tmp/bin/curl"
export PATH="$tmp/bin:$PATH"

if ver_gt "proot-3.3.5" "proot-3.3.4"; then
    pass "ver_gt accepts newer patch"
else
    fail "ver_gt should accept newer patch"
fi
if ver_gt "proot-3.3.5" "proot-3.3.5"; then
    fail "ver_gt should reject equal versions"
else
    pass "ver_gt rejects equal versions"
fi
if ver_gt "proot-3.3.10" "proot-3.3.9"; then
    pass "ver_gt compares numeric segments"
else
    fail "ver_gt should compare numeric segments"
fi

assert_eq "$(_pick_latest_version "proot-3.3.4" "proot-3.3.10")" "proot-3.3.10" "_pick_latest_version selects higher version"
assert_eq "$(_pick_latest_version "" "proot-3.3.5")" "proot-3.3.5" "_pick_latest_version falls back to jsDelivr"

export STUB_RAW='INSTALLER_VERSION=proot-3.3.4'
export STUB_JD='INSTALLER_VERSION=proot-3.3.5'
export STUB_API=''
got="$(resolve_latest_version)"
assert_eq "$got" "proot-3.3.5" "resolver keeps higher of raw and jsDelivr"

export STUB_RAW='INSTALLER_VERSION=proot-3.3.6'
export STUB_JD='INSTALLER_VERSION=proot-3.3.4'
got="$(resolve_latest_version)"
assert_eq "$got" "proot-3.3.6" "resolver accepts raw when it is newer"

export STUB_RAW=''
export STUB_JD=''
export STUB_API='[
  {
    "tag_name": "v9.9.9-proot"
  },
  {
    "tag_name": "v9.9.8-proot"
  }
]'
got="$(resolve_latest_version)"
assert_eq "$got" "proot-9.9.9" "Releases API fallback normalizes tag to proot-X.Y.Z"

export STUB_API='[
  {
    "tag_name": "v9.9.7"
  }
]'
got="$(resolve_latest_version)"
assert_eq "$got" "proot-9.9.7" "Releases API fallback handles tags without -proot suffix"

export STUB_RAW=''
export STUB_JD=''
export STUB_API=''
got="$(resolve_latest_version)"
assert_eq "$got" "" "resolver returns empty when all sources fail"

current="$(read_version_var INSTALLER_VERSION)"
export STUB_RAW="INSTALLER_VERSION=$current"
export STUB_JD="INSTALLER_VERSION=$current"
export STUB_API=''
out="$(bash "$launcher" update --check 2>&1)"
assert_contains "$out" "Repo    : kill55547/OpenCode-unlimited-bytawan" "update --check prints repo"
assert_contains "$out" "Current : $current" "update --check prints current version"
assert_contains "$out" "Status  : up to date" "update --check reports up to date"

export STUB_RAW='INSTALLER_VERSION=proot-99.0.0'
export STUB_JD='INSTALLER_VERSION=proot-99.0.0'
out="$(bash "$launcher" update --check 2>&1)"
assert_contains "$out" "Latest  : proot-99.0.0" "update --check prints latest version"
assert_contains "$out" "Status  : update available" "update --check reports available update"
