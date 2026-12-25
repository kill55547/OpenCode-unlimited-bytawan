#!/usr/bin/env bash
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
. "$HERE/lib.sh"

tmp="$(make_tmp)"
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp/home"
export TMPDIR="$tmp/tmp"
mkdir -p "$HOME/.config/opencode" "$HOME/.local/bin" \
    "$HOME/.local/share/opencode/storage" "$TMPDIR" "$tmp/bin" "$tmp/serve"

cfg="$HOME/.config/opencode/opencode.jsonc"
printf '%s\n' '{"model":"before"}' > "$cfg"
printf '%s\n' 'bin-before' > "$HOME/.local/bin/opencode-bin"
printf '%s\n' 'session-data' > "$HOME/.local/share/opencode/storage/file.json"
python3 - "$HOME/.local/share/opencode/opencode.db" <<'PY'
import sqlite3, sys
c = sqlite3.connect(sys.argv[1])
c.execute("create table t(x)")
c.execute("insert into t values (42)")
c.commit()
c.close()
PY

launcher="$tmp/opencode"
funcs="$(render_launcher_functions "$launcher")"
# shellcheck disable=SC1090
source "$funcs"

cat > "$tmp/serve/install.sh" <<'STUB'
#!/usr/bin/env bash
printf 'installed\n' >> "$STUB_MARKER"
exit 0
STUB
sha256sum "$tmp/serve/install.sh" | awk '{print $1"  install.sh"}' > "$tmp/serve/install.sh.sha256"

cat > "$tmp/bin/curl" <<'STUB'
#!/usr/bin/env bash
out=""
url=""
while [ $# -gt 0 ]; do
    case "$1" in
        -o)
            out="${2:-}"
            if [ $# -ge 2 ]; then shift 2; else shift; fi
            ;;
        --retry|--retry-delay|--connect-timeout|--max-time)
            if [ $# -ge 2 ]; then shift 2; else shift; fi
            ;;
        -*)
            shift
            ;;
        *)
            url="$1"
            shift
            ;;
    esac
done
[ -n "$out" ] || { echo "stub curl: missing -o" >&2; exit 2; }
case "$url" in
    */install.sh.sha256) cp "$STUB_SERVE/install.sh.sha256" "$out" ;;
    */install.sh) cp "$STUB_SERVE/install.sh" "$out" ;;
    *) exit 22 ;;
esac
STUB
chmod +x "$tmp/bin/curl"
export PATH="$tmp/bin:$PATH"
export STUB_SERVE="$tmp/serve"
export STUB_MARKER="$tmp/installer-ran"

if out="$(do_update_apply "proot-9.9.9" 2>&1)"; then
    pass "update apply succeeds with verified installer"
else
    fail "update apply failed: $out"
fi
assert_contains "$out" "Update installer sha256 verified" "update apply verifies sha256"
assert_contains "$out" "Update complete" "update apply reports completion"
assert_eq "$(cat "$STUB_MARKER")" "installed" "update apply runs downloaded installer"

bak="$(ls -1dt "$HOME/.opencode-proot/backups"/* | head -n1)"
[ -n "$bak" ] || fail "update apply did not create backup"
assert_file "$bak/opencode.jsonc" "backup contains opencode.jsonc"
assert_eq "$(cat "$bak/opencode.jsonc")" '{"model":"before"}' "backup keeps previous config"
assert_file "$bak/version.txt" "backup contains version.txt"
assert_eq "$(cat "$bak/version.txt")" "$(read_version_var INSTALLER_VERSION)" "backup records current version"
assert_file "$bak/opencode-bin" "backup contains opencode-bin"
assert_eq "$(cat "$bak/opencode-bin")" "bin-before" "backup keeps previous binary"
assert_file "$bak/opencode.db" "backup contains sqlite snapshot"
db_val="$(python3 - "$bak/opencode.db" <<'PY'
import sqlite3, sys
c = sqlite3.connect(sys.argv[1])
print(c.execute("select x from t").fetchone()[0])
PY
)"
assert_eq "$db_val" "42" "backup database snapshot preserves rows"

printf '%s\n' '{"model":"second"}' > "$cfg"
rm -f "$STUB_MARKER"
printf '%064d  install.sh\n' 0 > "$tmp/serve/install.sh.sha256"
set +e
out="$(do_update_apply "proot-9.9.8" 2>&1)"
status=$?
set -e
assert_status 1 "$status" "checksum mismatch aborts update"
assert_contains "$out" "checksum mismatch" "checksum mismatch is reported"
if [ -e "$STUB_MARKER" ]; then
    fail "installer must not run after checksum mismatch"
fi
pass "checksum mismatch prevents installer execution"
assert_eq "$(cat "$cfg")" '{"model":"second"}' "config unchanged after checksum mismatch"
