#!/usr/bin/env bash
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
. "$HERE/lib.sh"

tmp="$(make_tmp)"
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp/home"
export TMPDIR="$tmp/tmp"
mkdir -p "$HOME/.config/opencode" "$TMPDIR"

launcher="$tmp/opencode"
render_launcher "$launcher"
bash -n "$launcher" || fail "rendered launcher has syntax errors"
pass "rendered launcher syntax"

cfg="$HOME/.config/opencode/opencode.jsonc"
printf '%s\n' \
    '{' \
    '  // comment' \
    '  "permission": {"*": "allow",},' \
    '  "list": [1, 2,],' \
    '}' > "$cfg"

out="$(bash "$launcher" config path)"
assert_eq "$out" "$cfg" "config path prints opencode.jsonc"
out="$(bash "$launcher" config validate)"
assert_contains "$out" "VALID: $cfg" "config validate accepts JSONC comments and trailing commas"

printf '%s\n' '{"broken": }' > "$cfg"
set +e
out="$(bash "$launcher" config validate 2>&1)"
status=$?
set -e
assert_status 2 "$status" "config validate exits 2 for invalid JSONC"
assert_contains "$out" "INVALID:" "config validate reports invalid JSONC"

printf '%s\n' '{"model":"v1"}' > "$cfg"
bash "$launcher" backup create --no-db first >/dev/null
backups="$HOME/.opencode-proot/backups"
b1="$(ls -1d "$backups"/backup-*-first | head -n1)"
[ -n "$b1" ] || fail "first backup dir not created"
assert_file "$b1/opencode.jsonc" "backup includes opencode.jsonc"
assert_file "$b1/version.txt" "backup includes version.txt"
assert_eq "$(cat "$b1/version.txt")" "$(read_version_var INSTALLER_VERSION)" "backup records installer version"
if [ -e "$b1/opencode.db" ]; then
    fail "--no-db should skip database snapshot"
fi
pass "--no-db skips database snapshot"

printf '%s\n' '{"model":"v2"}' > "$cfg"
bash "$launcher" backup create --no-db second >/dev/null
b2="$(ls -1d "$backups"/backup-*-second | head -n1)"
[ -n "$b2" ] || fail "second backup dir not created"
touch -d '2020-01-01 00:00:00' "$b1"
touch "$b2"

out="$(bash "$launcher" backup list --all)"
assert_contains "$out" "KIND" "backup list shows KIND column"
assert_contains "$out" "manual" "backup list includes manual backups"

bash "$launcher" backup restore latest >/dev/null
assert_eq "$(cat "$cfg")" '{"model":"v2"}' "backup restore latest picks newest manual backup"
bash "$launcher" backup restore "$(basename "$b1")" >/dev/null
assert_eq "$(cat "$cfg")" '{"model":"v1"}' "backup restore <name> restores specific backup"

rm -rf "$backups"
mkdir -p "$backups"
for i in 1 2 3 4 5; do
    d="$backups/backup-20260101-00000$i-m"
    mkdir -p "$d"
    touch -d "2026-01-0$i 00:00:00" "$d"
done
for i in 1 2 3 4; do
    d="$backups/20260101-00000$i"
    mkdir -p "$d"
    touch -d "2026-02-0$i 00:00:00" "$d"
done

out="$(bash "$launcher" backup prune 3)"
assert_contains "$out" "Pruned" "backup prune reports removals"
manual_count="$(ls -1d "$backups"/backup-* | wc -l | tr -d ' ')"
assert_eq "$manual_count" "3" "backup prune keeps newest 3 manual backups"
[ ! -d "$backups/backup-20260101-000001-m" ] || fail "oldest manual backup should be pruned"
[ -d "$backups/backup-20260101-000005-m" ] || fail "newest manual backup should remain"
pass "manual backup prune keeps newest entries"
update_count="$(ls -1d "$backups"/2026* | wc -l | tr -d ' ')"
assert_eq "$update_count" "2" "backup prune keeps newest 2 update backups"
[ ! -d "$backups/20260101-000001" ] || fail "oldest update backup should be pruned"
[ -d "$backups/20260101-000004" ] || fail "newest update backup should remain"
pass "update backup prune keeps newest entries"

dbdir="$HOME/.local/share/opencode"
mkdir -p "$dbdir"
db="$dbdir/opencode.db"
python3 - "$db" <<'PY'
import sqlite3, sys, time
db = sys.argv[1]
c = sqlite3.connect(db)
c.executescript("""
create table session(id text primary key, title text, time_updated integer);
create table message(id text primary key, session_id text);
create table part(id text primary key, session_id text);
create table todo(session_id text, content text);
create table event(id text primary key, aggregate_id text);
create table event_sequence(aggregate_id text);
""")
now = int(time.time() * 1000)
old = now - 40 * 86400 * 1000
c.execute("insert into session values('old', 'Old session', ?)", (old,))
c.execute("insert into session values('new', 'New session', ?)", (now,))
c.execute("insert into message values('m-old', 'old')")
c.execute("insert into message values('m-new', 'new')")
c.execute("insert into part values('p-old', 'old')")
c.execute("insert into todo values('old', 'todo-old')")
c.execute("insert into event values('e-old', 'old')")
c.execute("insert into event_sequence values('old')")
c.commit()
c.close()
PY

out="$(bash "$launcher" db info)"
assert_contains "$out" "Integrity: ok" "db info reports quick_check ok"
assert_contains "$out" "Sessions : 2" "db info counts sessions"

dry="$(bash "$launcher" db prune --days 30 --dry-run)"
assert_contains "$dry" "[dry-run] 1 session(s)" "db prune --dry-run reports old session"
dry_count="$(python3 - "$db" <<'PY'
import sqlite3, sys
c = sqlite3.connect(sys.argv[1])
print(c.execute("select count(*) from session").fetchone()[0])
PY
)"
assert_eq "$dry_count" "2" "db prune --dry-run leaves rows untouched"

out="$(bash "$launcher" db prune --days 30)"
assert_contains "$out" "Pruned 1 session(s)" "db prune removes old session"
left="$(python3 - "$db" <<'PY'
import sqlite3, sys
c = sqlite3.connect(sys.argv[1])
old_session = c.execute("select count(*) from session where id='old'").fetchone()[0]
new_session = c.execute("select count(*) from session where id='new'").fetchone()[0]
orphans = {
    "message": c.execute("select count(*) from message where session_id='old'").fetchone()[0],
    "part": c.execute("select count(*) from part where session_id='old'").fetchone()[0],
    "todo": c.execute("select count(*) from todo where session_id='old'").fetchone()[0],
    "event": c.execute("select count(*) from event where aggregate_id='old'").fetchone()[0],
    "event_sequence": c.execute("select count(*) from event_sequence where aggregate_id='old'").fetchone()[0],
}
print(old_session, new_session, max(orphans.values()))
PY
)"
assert_eq "$left" "0 1 0" "db prune cascades old session rows and keeps new session"

out="$(bash "$launcher" db vacuum)"
assert_contains "$out" "Database vacuumed" "db vacuum completes"
