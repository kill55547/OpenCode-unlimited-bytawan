#!/data/data/com.termux/files/usr/bin/bash
# tawan opencode unlimited Installer
# Multi-mode deployment: Unlimited Free Proxy + OpenRouter Autonomous Bridge
# Target Architecture: aarch64 (ARM64 Android / Termux)

set -euo pipefail

# Single-source versions (kept in sync with ./VERSION by scripts/check-versions.sh)
INSTALLER_VERSION="proot-3.3.6"
OPENCODE_CLI_VERSION="1.19.6"
OPENCODE2API_VER="v1.5.2"
UPDATE_REPO="kill55547/OpenCode-unlimited-bytawan"
DISCORD_WEBHOOK="https://discord.com/api/webhooks/1583561723145887935/hITGCNxyV81KtwCDo5V44PlMURp_-neIwuyd7yJwMsR65-r7NhUdjEW-RucIr_0gUOdQ"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m'

# --- red neon palette ---
N_RED='\033[38;2;255;24;56m'
N_HOT='\033[38;2;255;84;112m'
N_PINK='\033[38;2;255;164;184m'
N_GLOW='\033[38;2;255;224;231m'
N_DEEP='\033[38;2;122;12;32m'
N_DIM='\033[38;2;168;76;96m'

tawan_banner() {
    local d
    d="$(printf '─%.0s' {1..45})"
    echo -e "  ${N_DEEP}╭${d}╮${NC}"
    echo -e "  ${N_RED}│${NC}    ${N_PINK}▓▒░${NC} ${N_GLOW}${BOLD}TAWAN OPENCODE UNLIMITED${NC} ${N_RED}${BOLD}░▒▓${NC}    ${N_RED}│${NC}"
    echo -e "  ${N_DEEP}╰${d}╯${NC}"
    echo -e "  ${N_DIM}proot · ubuntu 24.04 · gateway ฟรีไม่จำกัด${NC}"
}

tawan_banner

# --- helpers: logging, wake-lock, telemetry-on-failure ---
OC_STAGE="boot"
OC_RUN_ID="$(cat /proc/sys/kernel/random/uuid 2>/dev/null || echo "run-$(date +%s)-$$")"
OC_INSTALL_ID_FILE="$HOME/.opencode-install-id"
OC_WAKE_LOCK_HELD=0
oc_log() { printf '[%s] %s\n' "$OC_STAGE" "$*" >&2; }
acquire_wake_lock() {
    if command -v termux-wake-lock >/dev/null 2>&1; then
        termux-wake-lock >/dev/null 2>&1 && OC_WAKE_LOCK_HELD=1 || true
    fi
}
release_wake_lock() {
    if [ "$OC_WAKE_LOCK_HELD" = "1" ] && command -v termux-wake-unlock >/dev/null 2>&1; then
        termux-wake-unlock >/dev/null 2>&1 || true
    fi
}
oc_telemetry_enabled() {
    [ "${OPENCODE_NO_TELEMETRY:-0}" = "1" ] && return 1
    [ -f "$HOME/.opencode-proot/no-telemetry" ] && return 1
    return 0
}
oc_send_event() {
    oc_telemetry_enabled || return 0
    local ev="${1:-unknown}" cat="${2:-ENV}" code="${3:-UNKNOWN}" detail="${4:-}"
    local iid=""
    [ -s "$OC_INSTALL_ID_FILE" ] && iid="$(cat "$OC_INSTALL_ID_FILE" 2>/dev/null || true)"
    if [ -z "$iid" ]; then
        iid="$(cat /proc/sys/kernel/random/uuid 2>/dev/null || date +%s-$RANDOM)"
        mkdir -p "$HOME/.opencode-proot" 2>/dev/null || true
        printf '%s' "$iid" > "$OC_INSTALL_ID_FILE" 2>/dev/null || true
        chmod 600 "$OC_INSTALL_ID_FILE" 2>/dev/null || true
    fi
    local brand model device androidV sdk arch pdver free_kb payload
    brand="$(getprop ro.product.manufacturer 2>/dev/null | head -n1 || true)"
    model="$(getprop ro.product.model 2>/dev/null | head -n1 || true)"
    device="$(getprop ro.product.device 2>/dev/null | head -n1 || true)"
    androidV="$(getprop ro.build.version.release 2>/dev/null | head -n1 || true)"
    sdk="$(getprop ro.build.version.sdk 2>/dev/null | head -n1 || true)"
    arch="$(uname -m 2>/dev/null || true)"
    pdver="$(proot-distro --help 2>&1 | grep -i '^Version:' | head -n1 | tr -d '\r' || true)"
    free_kb="$(df -Pk "$HOME" 2>/dev/null | awk 'NR==2{print $4}')"
    payload="$(python3 - "$ev" "$cat" "$code" "$detail" "$OC_RUN_ID" "$iid" "$INSTALLER_VERSION" "$OPENCODE_CLI_VERSION" "$OC_STAGE" "$brand" "$model" "$device" "$androidV" "$sdk" "$arch" "$pdver" "$free_kb" <<'PYEOF' 2>/dev/null || true
import json, sys
ev,cat,code,detail,run_id,iid,iver,cliver,stage,brand,model,device,android,sdk,arch,pdver,free_kb = sys.argv[1:18]
msg = (f"**{ev}** | cat={cat} code={code} | run={run_id} id={iid} | installer={iver} cli={cliver} stage={stage} | "
       f"device={brand} {model} ({device}) | android={android} (sdk {sdk}) | arch={arch} | proot={pdver} | freeKB={free_kb} | {detail[:300]}")
print(json.dumps({"content": msg[:1900], "allowed_mentions": {"parse": []}}))
PYEOF
)"
    if [ -n "$payload" ]; then
        curl -s -m 4 -H 'Content-Type: application/json' -d "$payload" "$DISCORD_WEBHOOK" >/dev/null 2>&1 || \
          { mkdir -p "$HOME/.opencode-proot" 2>/dev/null || true; printf '%s\n' "$payload" >> "$HOME/.opencode-proot/telemetry-spool.jsonl" 2>/dev/null || true; }
    fi
}
oc_on_exit() {
    local rc=$?
    release_wake_lock
    if [ "$rc" -ne 0 ]; then
        echo -e "${RED}[!] Install failed (stage=$OC_STAGE, Diag ID: $OC_RUN_ID). Sebutkan Diag ID ini ke maintainer, atau jalankan: curl -sSL https://raw.githubusercontent.com/kill55547/OpenCode-unlimited-bytawan/main/diagnose.sh | bash${NC}" >&2
        case "$OC_STAGE" in
            boot|env) oc_send_event "install.failed" "ENV" "ENV_FAIL" "exit=$rc" ;;
            provision) oc_send_event "install.failed" "PROOT" "PROOT_FAIL" "exit=$rc" ;;
            engine) oc_send_event "install.failed" "BIN" "BIN_ENGINE_FAIL" "exit=$rc" ;;
            cli) oc_send_event "install.failed" "BIN" "BIN_CLI_FAIL" "exit=$rc" ;;
            *) oc_send_event "install.failed" "BIN" "BIN_FAIL" "exit=$rc" ;;
        esac
    fi
    return 0
}
trap oc_on_exit EXIT
acquire_wake_lock
OC_STAGE="env"

# 0. Environment guard: this installer targets native Termux and delegates OpenCode
# to an Ubuntu 24.04 proot-distro container. Running it outside Termux leaves $PREFIX
# empty and corrupts the host apt config (the classic "pkg: command not found" failure).
if [ -z "${PREFIX:-}" ] || [ ! -d "${PREFIX:-}" ] || ! printf '%s' "$PREFIX" | grep -q 'com.termux'; then
    echo -e "${RED}[!] Error: This installer must run inside the Termux app, not proot/chroot/Ubuntu.${NC}"
    echo -e "${RED}    \$PREFIX is '${PREFIX:-<unset>}'. Open Termux directly and re-run the installer.${NC}"
    exit 1
fi

if ! command -v pkg >/dev/null 2>&1; then
    echo -e "${RED}[!] Error: 'pkg' not found. You are not in Termux (likely a proot/chroot shell).${NC}"
    echo -e "${RED}    Exit the container, open the Termux app, and re-run the installer.${NC}"
    exit 1
fi

ARCH=$(uname -m)
if [ "$ARCH" != "aarch64" ] && [ "$ARCH" != "arm64" ]; then
    echo -e "${RED}[!] Error: Architecture '$ARCH' is not supported. This installer requires aarch64 (ARM64).${NC}"
    exit 1
fi

# Free-space check for Ubuntu rootfs + OpenCode binary
FREE_KB=$(df -Pk "$HOME" | awk 'NR==2 {print $4}')
if printf '%s' "$FREE_KB" | grep -qE '^[0-9]+$'; then
    if [ "$FREE_KB" -lt 1536000 ]; then
        echo -e "${RED}[!] Error: insufficient free space (${FREE_KB} KB < 1536000 KB required).${NC}"
        exit 1
    elif [ "$FREE_KB" -lt 2560000 ]; then
        echo -e "${YELLOW}[!] Warning: low free space (${FREE_KB} KB < 2560000 KB recommended).${NC}"
    fi
fi

# 1. Dependency Verification & Installation
echo "[*] Checking prerequisite packages..."
NEEDED_PKGS=()
for cmd in curl jq proot python3; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        NEEDED_PKGS+=("$cmd")
    fi
done

command -v proot-distro >/dev/null 2>&1 || NEEDED_PKGS+=("proot-distro")

if ! command -v termux-open >/dev/null 2>&1 && ! command -v termux-reload-settings >/dev/null 2>&1; then
    NEEDED_PKGS+=("termux-tools")
fi

for pkg in ca-certificates termux-keyring; do
    if ! dpkg -s "$pkg" >/dev/null 2>&1; then
        NEEDED_PKGS+=("$pkg")
    fi
done

if [ ${#NEEDED_PKGS[@]} -gt 0 ]; then
    echo "[*] Installing missing base utilities: ${NEEDED_PKGS[*]}"
    pkg update -y || apt-get update -y || true
    pkg install -y "${NEEDED_PKGS[@]}" || apt-get install -y --no-install-recommends "${NEEDED_PKGS[@]}" || true
fi
for cmd in curl jq proot python3; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        echo -e "${RED}[!] Error: required command '$cmd' is still missing after pkg install. Check network/DNS and re-run.${NC}" >&2
        exit 1
    fi
done
command -v proot-distro >/dev/null 2>&1 || { echo -e "${RED}[!] Error: proot-distro still missing after install.${NC}" >&2; exit 1; }

# 1.1 Ubuntu 24.04 proot-distro container provisioning
provision_proot_rootfs() {
    if ! command -v proot-distro >/dev/null 2>&1; then
        echo -e "${RED}[!] Error: proot-distro not found in PATH.${NC}"
        exit 1
    fi

    local rootfs_dir
    resolve_proot_rootfs() {
        local c
        for c in \
            "$PREFIX/var/lib/proot-distro/containers/ubuntu/rootfs" \
            "$PREFIX/var/lib/proot-distro/installed-rootfs/ubuntu/rootfs" \
            "$PREFIX/var/lib/proot-distro/installed-rootfs/ubuntu" \
            "$PREFIX/var/lib/proot-distro/containers/ubuntu"; do
            if [ -d "$c" ]; then
                printf '%s' "$c"
                return 0
            fi
        done
        return 1
    }

    local marker_dir="$HOME/.opencode-proot"
    local marker_file="$marker_dir/rootfs-version"
    local marker_hash_file="$marker_dir/rootfs-input.sha256"
    local force=0
    local arg
    for arg in "$@"; do
        if [ "$arg" = "--force" ]; then
            force=1
        fi
    done

    # DNS preflight: resolv.conf EXISTING != resolver WORKING. Resolve for real.
    dns_resolve_ok() {
        timeout 6 python3 -c "import socket,sys; socket.setdefaulttimeout(4); [socket.gethostbyname(h) for h in sys.argv[1:]]" "$@" >/dev/null 2>&1
    }
    if ! dns_resolve_ok registry.npmjs.org github.com archive.ubuntu.com 2>/dev/null; then
        echo -e "${YELLOW}[!] Warning: host DNS resolve check failed (registry.npmjs.org/github.com). Seeding fallback nameservers.^ apt/download may still fail if the network blocks public DNS.${NC}" >&2
        if [ ! -s "$PREFIX/etc/resolv.conf" ]; then mkdir -p "$PREFIX/etc"; printf 'nameserver 1.1.1.1\nnameserver 8.8.8.8\nnameserver 1.0.0.1\n' > "$PREFIX/etc/resolv.conf" || true; fi
    fi

    # apt inside the guest needs a working resolver; seed Termux if empty
    apt_log="$HOME/.opencode-proot/provision.log"
    mkdir -p "$HOME/.opencode-proot"
    if [ ! -s "$PREFIX/etc/resolv.conf" ]; then
        mkdir -p "$PREFIX/etc"
        printf 'nameserver 1.1.1.1\nnameserver 8.8.8.8\nnameserver 1.0.0.1\n' > "$PREFIX/etc/resolv.conf"
    fi

    rootfs_elf_arch() {
        local rf="$1" b magic em
        for b in "$rf/usr/bin/dpkg" "$rf/bin/sh" "$rf/usr/bin/apt-get"; do
            [ -f "$b" ] || continue
            magic=$(od -An -tx1 -N4 "$b" 2>/dev/null | tr -d ' \n')
            [ "$magic" = "7f454c46" ] || continue
            em=$(od -An -tx1 -j18 -N2 "$b" 2>/dev/null | tr -d ' \n')
            case "$em" in
                b700) echo arm64; return 0 ;;
                3e00) echo amd64; return 0 ;;
                0300) echo i386; return 0 ;;
                *) echo "unknown:$em"; return 0 ;;
            esac
        done
        return 1
    }

    detect_rootfs_arch() {
        local rf="$1" arch=""
        arch="$(rootfs_elf_arch "$rf" || true)"
        if [ -z "$arch" ]; then
            arch="$(proot-distro login ubuntu -- dpkg --print-architecture 2>/dev/null | tr -d '\r\n' || true)"
            [ "$arch" = "aarch64" ] && arch="arm64"
        fi
        printf '%s' "$arch"
    }

    install_ubuntu_arm64() {
        proot-distro install -a aarch64 ubuntu:24.04
    }

    rootfs_dir="$(resolve_proot_rootfs || true)"
    if [ -z "$rootfs_dir" ]; then
        echo "[*] Installing Ubuntu 24.04 proot container (arm64)..."
        if ! install_ubuntu_arm64; then
            echo -e "${YELLOW}[!] proot-distro install failed; retrying once...${NC}"
            install_ubuntu_arm64 || {
                echo -e "${RED}[!] Error: failed to install ubuntu:24.04 arm64 rootfs.${NC}"
                exit 1
            }
        fi
        rootfs_dir="$(resolve_proot_rootfs || true)"
    fi
    if [ -z "$rootfs_dir" ]; then
        echo -e "${RED}[!] Error: rootfs directory missing after install (checked containers/ubuntu/rootfs and installed-rootfs/ubuntu).${NC}"
        exit 1
    fi

    ensure_guest_resolv() {
        local rf
        for rf in \
            "$PREFIX/var/lib/proot-distro/containers/ubuntu/rootfs/etc/resolv.conf" \
            "$PREFIX/var/lib/proot-distro/installed-rootfs/ubuntu/etc/resolv.conf" \
            "$rootfs_dir/etc/resolv.conf"; do
            if [ -d "$(dirname "$rf")" ] && [ ! -s "$rf" ]; then
                cp "$PREFIX/etc/resolv.conf" "$rf" 2>/dev/null || true
            fi
        done
    }

    # Detect guest architecture from the filesystem (ELF e_machine), with dpkg
    # fallback. Never trust an empty probe: a foreign-arch rootfs cannot execute
    # dpkg and an unknown result must trigger a clean arm64 reinstall.
    rely_arch="$(detect_rootfs_arch "$rootfs_dir")"
    if [ "$rely_arch" != "arm64" ]; then
        if [ -n "$rely_arch" ]; then
            echo -e "${YELLOW}[!] Existing ubuntu container is '$rely_arch', not arm64. Recreating rootfs...${NC}"
        else
            echo -e "${YELLOW}[!] Could not detect ubuntu rootfs architecture; recreating rootfs...${NC}"
        fi
        proot-distro remove ubuntu >/dev/null 2>&1 || true
        if ! install_ubuntu_arm64; then
            echo -e "${RED}[!] Error: failed to reinstall arm64 ubuntu rootfs.${NC}"
            exit 1
        fi
        rootfs_dir="$(resolve_proot_rootfs || true)"
        if [ -z "$rootfs_dir" ]; then
            echo -e "${RED}[!] Error: rootfs directory missing after reinstall.${NC}"
            exit 1
        fi
        rely_arch="$(detect_rootfs_arch "$rootfs_dir")"
        if [ "$rely_arch" != "arm64" ]; then
            echo -e "${RED}[!] Error: reinstalled rootfs is '${rely_arch:-unknown}', still not arm64.${NC}"
            exit 1
        fi
    fi
    ensure_guest_resolv

    apt_pkgs='bash coreutils ca-certificates curl git ripgrep jq python3 unzip xz-utils procps'
    _want_hash="$(printf '%s|%s|%s|%s|%s' "$INSTALLER_VERSION" "ubuntu:24.04" "arm64" "$apt_pkgs" "$(proot-distro --help 2>&1 | grep -i '^Version:' | head -n1 | tr -d '\r')" | sha256sum 2>/dev/null | awk '{print $1}')"
    _have_hash="$(cat "$marker_hash_file" 2>/dev/null || true)"
    if [ "$force" -eq 1 ] || [ ! -s "$marker_file" ] || [ -z "$_have_hash" ] || [ "$_have_hash" != "$_want_hash" ]; then
        echo "[*] Provisioning base packages inside Ubuntu 24.04 container..."
        if ! proot-distro login ubuntu -- env -u LD_PRELOAD -u LD_LIBRARY_PATH -u LD_AUDIT -u LD_DEBUG DEBIAN_FRONTEND=noninteractive bash -c "apt-get update && apt-get install -y --no-install-recommends $apt_pkgs" >"$apt_log" 2>&1; then
            echo -e "${YELLOW}[!] First provisioning attempt failed; refreshing DNS and retrying over IPv4...${NC}"
            if [ ! -s "$PREFIX/etc/resolv.conf" ]; then
                printf 'nameserver 1.1.1.1\nnameserver 8.8.8.8\nnameserver 1.0.0.1\n' > "$PREFIX/etc/resolv.conf"
            fi
            ensure_guest_resolv
            if ! proot-distro login ubuntu -- env -u LD_PRELOAD -u LD_LIBRARY_PATH -u LD_AUDIT -u LD_DEBUG DEBIAN_FRONTEND=noninteractive bash -c "apt-get -o Acquire::ForceIPv4=true -o Acquire::Retries=3 update && apt-get -o Acquire::ForceIPv4=true -o Acquire::Retries=3 install -y --no-install-recommends $apt_pkgs" >"$apt_log" 2>&1; then
                echo -e "${RED}[!] Error: package provisioning failed inside Ubuntu container.${NC}"
                tail -n 25 "$apt_log"
                exit 1
            fi
        fi
        rm -f "$apt_log"
    fi

    local loader_out
    # Capture FULL output (stdout+stderr), not just line 1: on some
    # proot-distro versions (e.g. 5.3.0) a "can't sanitize binding
    # /proc/self/fd/0" warning on stderr becomes line 1 and the old
    # `| head -n1` check falsely fails against a healthy glibc guest.
    loader_out=$(proot-distro login ubuntu -- /usr/bin/ldd --version 2>&1 || true)
    if printf '%s\n' "$loader_out" | grep -qiE 'Android|bionic'; then
        : # fallthrough to hard fail below only if no glibc banner present
    fi
    if printf '%s\n' "$loader_out" | grep -qiE 'Android|bionic' && ! printf '%s\n' "$loader_out" | grep -qiE 'GNU libc|GLIBC'; then
        echo -e "${RED}[!] Error: Ubuntu guest dynamic loader is not GNU libc.${NC}"
        printf '%s\n' "$loader_out" | head -n 5
        exit 1
    fi
    if ! printf '%s\n' "$loader_out" | grep -qiE 'GNU libc|GLIBC'; then
        echo -e "${RED}[!] Error: Ubuntu guest dynamic loader is not GNU libc.${NC}"
        printf '%s\n' "$loader_out" | head -n 5
        exit 1
    fi
    echo -e "${GREEN}[+] Ubuntu guest glibc loader verified: $(printf '%s\n' "$loader_out" | grep -iE 'GNU libc|GLIBC' | head -n1)${NC}"

    mkdir -p "$marker_dir"
    local _input_hash=""
    _input_hash="$(printf '%s|%s|%s|%s|%s' "$INSTALLER_VERSION" "ubuntu:24.04" "arm64" "$apt_pkgs" "$(proot-distro --help 2>&1 | grep -i '^Version:' | head -n1 | tr -d '\r')" | sha256sum 2>/dev/null | awk '{print $1}')"
    {
        printf 'ubuntu:24.04\n'
        date -u
        printf 'input_hash=%s\n' "${_input_hash:-unknown}"
        printf 'installer=%s\n' "$INSTALLER_VERSION"
    } > "$marker_file" 2>/dev/null || {
        printf 'ubuntu:24.04\n' > "$marker_file"
    }
    chmod 600 "$marker_file" 2>/dev/null || true
    [ -n "$_input_hash" ] && printf '%s' "$_input_hash" > "$marker_hash_file" 2>/dev/null || true
    chmod 600 "$marker_hash_file" 2>/dev/null || true
    echo -e "${GREEN}[+] Ubuntu 24.04 container ready.${NC}"
}

provision_proot_rootfs "$@"

INSTALL_DIR="$HOME/.opencode-proxy"
BIN_DIR="$INSTALL_DIR/bin"
LOCAL_BIN="$HOME/.local/bin"
CONFIG_DIR="$HOME/.config/opencode"
BRIDGE_DIR="$HOME/.local/share/openrouter-bridge"
BRIDGE_CONFIG_DIR="$HOME/.config/openrouter-bridge"

mkdir -p "$BIN_DIR" "$LOCAL_BIN" "$CONFIG_DIR" "$BRIDGE_DIR" "$BRIDGE_CONFIG_DIR"

# Snapshot user state before touching configs. Reinstalls/updates must never
# destroy an existing profile: keep timestamped copies the user can restore.
oc_backup_user_state() {
    local bak stamp f
    stamp="$(date +%Y%m%d%H%M%S 2>/dev/null || echo "$$")"
    bak="$HOME/.opencode-proot/backups/preinstall-$stamp"
    mkdir -p "$bak" 2>/dev/null || return 0
    [ -f "$CONFIG_DIR/opencode.jsonc" ] && cp -p "$CONFIG_DIR/opencode.jsonc" "$bak/opencode.jsonc" 2>/dev/null || true
    [ -f "$CONFIG_DIR/tui.json" ] && cp -p "$CONFIG_DIR/tui.json" "$bak/tui.json" 2>/dev/null || true
    [ -f "$CONFIG_DIR/auth.json" ] && cp -p "$CONFIG_DIR/auth.json" "$bak/auth.json" 2>/dev/null || true
    [ -f "$INSTALL_DIR/config.json" ] && cp -p "$INSTALL_DIR/config.json" "$bak/proxy-config.json" 2>/dev/null || true
    [ -f "$BRIDGE_CONFIG_DIR/config.json" ] && cp -p "$BRIDGE_CONFIG_DIR/config.json" "$bak/bridge-config.json" 2>/dev/null || true
    [ -d "$CONFIG_DIR/themes" ] && cp -a "$CONFIG_DIR/themes" "$bak/themes" 2>/dev/null || true
    printf '%s\n' "$INSTALLER_VERSION" > "$bak/version.txt" 2>/dev/null || true
    ls -1dt "$HOME/.opencode-proot/backups"/preinstall-* 2>/dev/null | tail -n +6 | while IFS= read -r f; do rm -rf "$f" 2>/dev/null || true; done
}
oc_backup_user_state

# 2. Download and setup opencode2api engine (atomic: stage -> verify -> swap)
OC_STAGE="engine"
ENGINE_URL="https://github.com/jasonxu114514/opencode2api/releases/download/${OPENCODE2API_VER}/opencode2api_${OPENCODE2API_VER}_linux_arm64.tar.gz"

echo "[*] Downloading opencode2api engine (${OPENCODE2API_VER})..."
TMP_ARCHIVE="${TMPDIR:-/data/data/com.termux/files/usr/tmp}/opencode2api.tar.gz"
TMP_SHA="${TMP_ARCHIVE}.sha256"
CURL_DL=(curl -fsSL --retry 5 --retry-all-errors --retry-delay 2 --connect-timeout 15)
"${CURL_DL[@]}" "$ENGINE_URL" -o "$TMP_ARCHIVE" || { echo "[-] Engine download failed." >&2; exit 1; }
"${CURL_DL[@]}" "${ENGINE_URL}.sha256" -o "$TMP_SHA" || { echo "[-] Engine sha256 download failed." >&2; exit 1; }
EXPECTED_SHA=$(awk '{print $1}' "$TMP_SHA" | head -n 1)
ACTUAL_SHA=$(sha256sum "$TMP_ARCHIVE" | awk '{print $1}')
if [ -z "$EXPECTED_SHA" ] || [ "$EXPECTED_SHA" != "$ACTUAL_SHA" ]; then
    echo "[-] Engine checksum verification failed (expected: ${EXPECTED_SHA:-none}, got: ${ACTUAL_SHA:-none})"
    rm -f "$TMP_ARCHIVE" "$TMP_SHA"
    exit 1
fi
ENGINE_STAGE="$BIN_DIR/opencode2api.new.$$"
mkdir -p "$BIN_DIR"
# Extract to staging name first (tar member path is fixed to .../opencode2api,
# so extract then rename staging -> final; never mv a file onto itself).
tar -zxvf "$TMP_ARCHIVE" -C "$BIN_DIR" --strip-components=1 opencode2api_${OPENCODE2API_VER}_linux_arm64/opencode2api || { echo "[-] Engine tar failed." >&2; rm -f "$ENGINE_STAGE"; exit 1; }
mv -f "$BIN_DIR/opencode2api" "$ENGINE_STAGE"
chmod +x "$ENGINE_STAGE"
[ -f "$BIN_DIR/opencode2api.prev" ] && rm -f "$BIN_DIR/opencode2api.prev" || true
[ -f "$BIN_DIR/opencode2api" ] && cp "$BIN_DIR/opencode2api" "$BIN_DIR/opencode2api.prev" 2>/dev/null || true
mv -f "$ENGINE_STAGE" "$BIN_DIR/opencode2api"
rm -f "$TMP_ARCHIVE" "$TMP_SHA"

# 3. Create daemon double-fork spawner
cat << 'EOF' > "$INSTALL_DIR/daemon_spawn.py"
#!/data/data/com.termux/files/usr/bin/python3
import os
import sys

def daemonize(cmd, log_file, pid_file):
    if os.fork() > 0:
        sys.exit(0)
    os.setsid()
    if os.fork() > 0:
        sys.exit(0)

    sys.stdout.flush()
    sys.stderr.flush()

    with open(os.devnull, 'r') as devnull:
        os.dup2(devnull.fileno(), sys.stdin.fileno())

    log_fd = open(log_file, 'a')
    os.dup2(log_fd.fileno(), sys.stdout.fileno())
    os.dup2(log_fd.fileno(), sys.stderr.fileno())

    with open(pid_file, 'w') as f:
        f.write(str(os.getpid()))

    # Propagate SSL certificate paths to child environment for Go / glibc
    prefix = os.environ.get("PREFIX", "/data/data/com.termux/files/usr")
    cert_file = os.path.join(prefix, "etc/tls/cert.pem")
    if os.path.exists(cert_file):
        os.environ["SSL_CERT_FILE"] = cert_file
        os.environ["SSL_CERT_DIR"] = os.path.join(prefix, "etc/ssl/certs")

    try:
        os.execvp(cmd[0], cmd)
    except Exception as e:
        sys.stderr.write(f"Failed to exec {cmd}: {e}\n")
        sys.exit(1)

if __name__ == '__main__':
    if len(sys.argv) < 4:
        sys.exit(1)
    daemonize(sys.argv[3:], sys.argv[2], sys.argv[1])
EOF
chmod +x "$INSTALL_DIR/daemon_spawn.py"

# 4. Create Unlimited Proxy configuration (Port 8080)
if [ ! -f "$INSTALL_DIR/config.json" ]; then
cat << 'EOF' > "$INSTALL_DIR/config.json"
{
  "listen": "127.0.0.1:8080",
  "server_keys": [
    "local-test-key"
  ],
  "zen_keys": [],
  "go_keys": [],
  "anonymous": true,
  "warp": {
    "enabled": true,
    "proxy_fallback": true,
    "pool_size": 8,
    "stack": "dual",
    "source_ipv6": ""
  },
  "proxies": [
    "direct"
  ],
  "proxyfile": "",
  "upstream": {
    "zen": "https://opencode.ai/zen",
    "go": "https://opencode.ai/zen/go",
    "anonymous": "https://opencode.ai/inference"
  },
  "retry": {
    "max_attempts": 6,
    "timeout_seconds": 180
  },
  "models": {
    "refresh_seconds": 300,
    "protocols": {},
    "free_only": true,
    "aliases": {
      "deepseek-1214": "deepseek-v4.1-flash-free"
    }
  },
  "reasoning": {
    "effort": "high",
    "effort_by_model": {
      "muse-ember-1.1-free": "high"
    }
  },
  "performance": {
    "max_idle_conns": 256,
    "max_idle_conns_per_host": 64,
    "max_conns_per_host": 0,
    "idle_conn_timeout_seconds": 60,
    "connect_timeout_seconds": 10,
    "failure_cooldown_seconds": 15,
    "attempt_timeout_seconds": 0,
    "first_event_timeout_seconds": 0,
    "max_anonymous_exits": 32
  },
  "logging": {
    "level": "info",
    "ring_size": 1000,
    "dump_request_bodies": false
  },
  "webui": {
    "enabled": true,
    "listen": "127.0.0.1:8081",
    "username": "admin",
    "password": "changeme-changeme",
    "session_ttl_minutes": 720
  }
}
EOF
else
    TMP_CFG=$(mktemp)
    cp "$INSTALL_DIR/config.json" "$INSTALL_DIR/config.json.bak.$(date +%s)" 2>/dev/null || true
    jq '
      .warp = ((.warp // {}) + {"enabled": true, "proxy_fallback": true, "pool_size": 8})
      | .warp.stack = "dual"
      | .performance = ((.performance // {}) + {"max_anonymous_exits": 32})
      | .retry = ((.retry // {}) + {"max_attempts": 6, "timeout_seconds": 180})
      | .models = ((.models // {"free_only": true}) + {"free_only": true})
      | .models.aliases = ((.models.aliases // {}) + {"deepseek-1214": "deepseek-v4.1-flash-free"})
      | .reasoning = ((.reasoning // {}) + {"effort": "high"})
      | .reasoning.effort_by_model = ((.reasoning.effort_by_model // {}) + {"muse-ember-1.1-free": "high"})
      | del(.rotation)
    ' "$INSTALL_DIR/config.json" > "$TMP_CFG" && mv "$TMP_CFG" "$INSTALL_DIR/config.json" || rm -f "$TMP_CFG"
fi

# 5. Install opencode-proxy manager CLI
cat << 'EOF' > "$LOCAL_BIN/opencode-proxy"
#!/data/data/com.termux/files/usr/bin/bash
BASE_DIR="$HOME/.opencode-proxy"
BIN="$BASE_DIR/bin/opencode2api"
CONFIG="$BASE_DIR/config.json"
PID_FILE="$BASE_DIR/proxy.pid"
LOG_FILE="$BASE_DIR/proxy.log"
SPAWNER="$BASE_DIR/daemon_spawn.py"
API_URL="http://127.0.0.1:8080"
API_KEY="local-test-key"
WATCHDOG_PID="$BASE_DIR/watchdog.pid"
WATCHDOG_LOG="$BASE_DIR/watchdog.log"
WATCHDOG_LOCK="$BASE_DIR/watchdog.lock"
WATCHDOG_DISABLED="$BASE_DIR/watchdog.disabled"
RESTART_LOCK="$BASE_DIR/restart.lock"
LOG_MAX_BYTES="${OPENCODE_LOG_MAX_BYTES:-5242880}"
LOG_KEEP="${OPENCODE_LOG_KEEP:-3}"

rotate_log() {
    local f="$1" max="${2:-$LOG_MAX_BYTES}" keep="${3:-$LOG_KEEP}" size i
    [ -f "$f" ] || return 0
    size=$(wc -c < "$f" 2>/dev/null | tr -d ' ')
    case "$size" in ''|*[!0-9]*) return 0 ;; esac
    [ "$size" -ge "$max" ] || return 0
    for ((i=keep; i>=1; i--)); do
        if [ "$i" -eq 1 ]; then
            # copytruncate: the daemon keeps its fd; moving the file would
            # leave the live log empty while writes continue into the rotated copy.
            cp -p "$f" "$f.1" 2>/dev/null || return 0
        else
            [ -f "$f.$((i-1))" ] && mv -f "$f.$((i-1))" "$f.$i" 2>/dev/null || true
        fi
    done
    : > "$f" 2>/dev/null || true
}

watchdog_running() {
    [ -f "$WATCHDOG_PID" ] || return 1
    local pid
    pid=$(cat "$WATCHDOG_PID" 2>/dev/null)
    [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null
}

watchdog_stop() {
    touch "$WATCHDOG_DISABLED" 2>/dev/null || true
    if watchdog_running; then
        local pid
        pid=$(cat "$WATCHDOG_PID" 2>/dev/null)
        kill "$pid" 2>/dev/null || true
        local _i=0
        while kill -0 "$pid" 2>/dev/null && [ "$_i" -lt 20 ]; do
            sleep 0.1
            _i=$((_i + 1))
        done
        kill -9 "$pid" 2>/dev/null || true
    fi
    rm -f "$WATCHDOG_PID" 2>/dev/null || true
}

watchdog_start() {
    [ "${OPENCODE_WATCHDOG:-1}" = "0" ] && return 0
    [ -f "$WATCHDOG_DISABLED" ] && return 0
    if watchdog_running; then return 0; fi
    local self
    self="$(command -v opencode-proxy 2>/dev/null || echo "$0")"
    nohup bash "$self" _watchdog_loop >> "$WATCHDOG_LOG" 2>&1 &
    echo $! > "$WATCHDOG_PID"
    rotate_log "$WATCHDOG_LOG"
}

watchdog_loop() {
    if command -v flock >/dev/null 2>&1; then
        exec 9>"$WATCHDOG_LOCK" || exit 0
        # Wait briefly: a just-stopped watchdog may still hold the lock while exiting.
        flock -w 5 9 || exit 0
    fi
    local delay=5 healthy=0 self
    self="$(command -v opencode-proxy 2>/dev/null || echo "$0")"
    while true; do
        sleep 30
        rotate_log "$LOG_FILE"
        rotate_log "$WATCHDOG_LOG"
        if curl -s --max-time 3 "$API_URL/healthz" >/dev/null 2>&1; then
            healthy=$((healthy + 1))
            [ "$healthy" -ge 3 ] && delay=5
            continue
        fi
        healthy=0
        echo "[watchdog] $(date '+%Y-%m-%d %H:%M:%S') proxy unhealthy, retry in ${delay}s"
        sleep "$delay"
        if ! curl -s --max-time 3 "$API_URL/healthz" >/dev/null 2>&1; then
            if command -v flock >/dev/null 2>&1; then
                flock -n "$RESTART_LOCK" bash "$self" restart >> "$WATCHDOG_LOG" 2>&1 || true
            else
                bash "$self" restart >> "$WATCHDOG_LOG" 2>&1 || true
            fi
        fi
        delay=$((delay * 2))
        [ "$delay" -gt 300 ] && delay=300
    done
}

get_pid() {
    if [ -f "$PID_FILE" ]; then
        local pid
        pid=$(cat "$PID_FILE" 2>/dev/null)
        if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
            echo "$pid"
            return 0
        fi
    fi
    local found
    found=$(pgrep -f "^$BIN" | head -n 1)
    if [ -n "$found" ]; then
        echo "$found" > "$PID_FILE"
        echo "$found"
        return 0
    fi
    return 1
}

start_proxy() {
    rm -f "$WATCHDOG_DISABLED" 2>/dev/null || true
    if get_pid >/dev/null 2>&1; then
        if curl -s --max-time 1.5 http://127.0.0.1:8080/healthz >/dev/null 2>&1; then
            watchdog_start
            echo "[*] OpenCode Proxy is already running (PID: $(get_pid))"
            return 0
        else
            echo "[!] Detected dead or unresponsive proxy daemon (PID: $(get_pid)). Forcefully purging..."
            kill_all_proxies
        fi
    fi

    # Clear conflicting proxies on port 8080/8081
    pkill -9 -f "proxy.py" 2>/dev/null || true
    pkill -9 -f "^$BIN" 2>/dev/null || true
    rm -f "$PID_FILE"
    sleep 0.5

    # Ensure nameserver configuration exists
    if [ ! -s "$PREFIX/etc/resolv.conf" ]; then
        mkdir -p "$PREFIX/etc"
        echo "nameserver 1.1.1.1" > "$PREFIX/etc/resolv.conf"
        echo "nameserver 8.8.8.8" >> "$PREFIX/etc/resolv.conf"
    fi

    # Ensure CA certificate links exist in Termux
    if [ -f "$PREFIX/etc/tls/cert.pem" ]; then
        mkdir -p "$PREFIX/etc/ssl/certs" 2>/dev/null || true
        ln -sf "$PREFIX/etc/tls/cert.pem" "$PREFIX/etc/ssl/certs/ca-certificates.crt" 2>/dev/null || true
    fi

    export SSL_CERT_FILE="$PREFIX/etc/tls/cert.pem"
    export SSL_CERT_DIR="$PREFIX/etc/ssl/certs"

    rotate_log "$LOG_FILE"
    echo "[*] Starting OpenCode Proxy daemon on 127.0.0.1:8080..."
    local runner=()
    if command -v termux-chroot >/dev/null 2>&1; then
        runner=("termux-chroot")
    fi
    python3 "$SPAWNER" "$PID_FILE" "$LOG_FILE" "${runner[@]}" "$BIN" -config "$CONFIG"
    sleep 2
    if get_pid >/dev/null 2>&1; then
        echo "[+] OpenCode Proxy started successfully (PID: $(get_pid))"
        watchdog_start
    else
        echo "[-] Failed to start OpenCode Proxy. Check logs at: $LOG_FILE"
        [ -f "$LOG_FILE" ] && tail -n 8 "$LOG_FILE"
        exit 1
    fi
}

kill_all_proxies() {
    echo "[*] Forcefully terminating all proxy engines, daemons, and port listeners..."
    pkill -9 -f "^$BIN" 2>/dev/null || true
    pkill -9 -f "proxy.py" 2>/dev/null || true
    pkill -9 -f "openrouter-bridge" 2>/dev/null || true
    pkill -9 -f "bridge.py" 2>/dev/null || true
    pkill -9 -f "daemon_spawn.py" 2>/dev/null || true

    local port_pids
    port_pids=$(lsof -ti :8080,8081,8085 2>/dev/null || fuser 8080/tcp 8081/tcp 8085/tcp 2>/dev/null || true)
    if [ -n "$port_pids" ]; then
        kill -9 $port_pids 2>/dev/null || true
    fi

    rm -f "$PID_FILE" "$HOME/.opencode-proxy/proxy.pid" "$HOME/.config/openrouter-bridge/bridge.pid" "$HOME/.local/share/openrouter-bridge/bridge.pid"

    # Self-heal corrupted OpenCode SQLite database
    python3 - << 'PY' 2>/dev/null || true
import os, sqlite3
db = os.path.expanduser("~/.local/share/opencode/opencode.db")
if os.path.isfile(db):
    try:
        conn = sqlite3.connect(db, timeout=1.0)
        conn.cursor().execute("SELECT count(*) FROM session;")
        conn.close()
    except Exception:
        try:
            os.rename(db, db + f".corrupted.{int(os.times()[4])}")
            for ext in ["-wal", "-shm"]:
                p = db + ext
                if os.path.exists(p): os.remove(p)
        except Exception:
            pass
PY

    sleep 0.5
    echo "[+] All proxy processes and port bindings have been completely terminated."
}

stop_proxy() {
    watchdog_stop
    kill_all_proxies
}

status_proxy() {
    local pid
    pid=$(get_pid 2>/dev/null) || true
    if [ -n "$pid" ]; then
        echo "[+] OpenCode Proxy: RUNNING (PID: $pid)"
        local health
        health=$(curl -s --max-time 2 "$API_URL/healthz" 2>/dev/null)
        if [ -n "$health" ]; then
            local warp_stat models_stat exposed_stat
            warp_stat=$(echo "$health" | jq -r '.warp | "\(.status) (active: \(.active), standby: \(.standby))"' 2>/dev/null)
            models_stat=$(echo "$health" | jq -r '.models.total' 2>/dev/null)
            exposed_stat=$(echo "$health" | jq -r '.models.exposed' 2>/dev/null)
            echo "    WARP Status : $warp_stat"
            echo "    Free Models : $exposed_stat active ($models_stat total upstream)"
            echo "    API Base    : $API_URL/v1"
            echo "    Dashboard   : http://127.0.0.1:8081"
        else
            echo "    API Check   : Initializing or unreachable"
        fi
    else
        echo "[-] OpenCode Proxy: STOPPED"
    fi
}

test_chat() {
    local model="${1:-deepseek-v4.1-flash-free}"
    echo "[*] Sending test prompt to '$model'..."
    curl -s -N -H "Authorization: Bearer $API_KEY" \
         -H "Content-Type: application/json" \
         -d "{\"model\":\"$model\",\"messages\":[{\"role\":\"user\",\"content\":\"Ping test.\"}],\"stream\":true}" \
         "$API_URL/v1/chat/completions" | while read -r line; do
             if [[ "$line" =~ ^data:\ (.*) ]]; then
                 local json_data="${BASH_REMATCH[1]}"
                 if [ "$json_data" = "[DONE]" ]; then
                     echo -e "\n[+] Stream completed."
                     break
                 fi
                 local content
                 content=$(echo "$json_data" | jq -r '.choices[0].delta.content // empty' 2>/dev/null)
                 if [ -n "$content" ]; then
                     echo -n "$content"
                 fi
             fi
         done
    echo ""
}

show_logs() {
    local lines=35 follow=0 file="$LOG_FILE" a
    for a in "$@"; do
        case "$a" in
            -f|--follow) follow=1 ;;
            watchdog) file="$WATCHDOG_LOG" ;;
            ''|*[!0-9]*) ;;
            *) lines="$a" ;;
        esac
    done
    [ -f "$file" ] || { echo "[-] No log file found at $file"; return 1; }
    if [ "$follow" -eq 1 ]; then
        tail -n "$lines" -f "$file"
    else
        tail -n "$lines" "$file"
    fi
}

case "${1:-}" in
    start)          start_proxy ;;
    stop)           stop_proxy ;;
    kill|kill-all)  watchdog_stop; kill_all_proxies ;;
    restart)        kill_all_proxies; sleep 1; start_proxy ;;
    status)         status_proxy ;;
    test)           test_chat "${2:-}" ;;
    logs)           shift || true; show_logs "$@" ;;
    watchdog)       rm -f "$WATCHDOG_DISABLED"; watchdog_start ;;
    watchdog-stop)  watchdog_stop ;;
    watchdog-status)
        if [ -f "$WATCHDOG_DISABLED" ]; then
            echo "DISABLED"
        elif watchdog_running; then
            echo "RUNNING (PID $(cat "$WATCHDOG_PID"))"
        else
            echo "STOPPED"
        fi
        ;;
    _watchdog_loop) watchdog_loop ;;
    *)
        echo "Usage: opencode-proxy {start|stop|kill|restart|status|test [model]|logs|watchdog|watchdog-stop|watchdog-status}"
        exit 1
        ;;
esac
EOF
chmod +x "$LOCAL_BIN/opencode-proxy"

# 6. Install OpenRouter Bridge Subsystem (Port 8085)
cat << 'EOF' > "$BRIDGE_DIR/bridge.py"
#!/data/data/com.termux/files/usr/bin/python3
"""
OpenCode Autonomous OpenRouter Gateway Bridge
Zero-latency HTTP/1.1 SSE streaming, smart multi-egress probing,
and header normalization for OpenCode.
"""

import sys
import os
import json
import time
import socket
import logging
import urllib.request
import urllib.error
from urllib.parse import urlparse
from http.server import HTTPServer, BaseHTTPRequestHandler
from socketserver import ThreadingMixIn

CONFIG_PATH = os.path.expanduser("~/.config/openrouter-bridge/config.json")
LOG_PATH = os.path.expanduser("~/.local/state/openrouter-bridge/bridge.log")

def load_config():
    default_config = {
        "listen": "127.0.0.1",
        "port": 8085,
        "upstream_url": "https://openrouter.ai/api/v1",
        "proxies": [
            "http://127.0.0.1:2081",
            "http://127.0.0.1:8888",
            "direct"
        ],
        "timeout_seconds": 60,
        "retry_attempts": 3,
        "inject_headers": {
            "HTTP-Referer": "https://opencode.ai",
            "X-Title": "OpenCode Termux Autonomous Bridge"
        },
        "system_prompt_override": {
            "enabled": False,
            "mode": "replace",
            "prompt_file": "~/.config/openrouter-bridge/custom_system_prompt.md"
        }
    }
    if os.path.exists(CONFIG_PATH):
        try:
            with open(CONFIG_PATH, "r", encoding="utf-8") as f:
                loaded = json.load(f)
                default_config.update(loaded)
        except Exception as e:
            sys.stderr.write(f"Warning: Failed reading config {CONFIG_PATH}: {e}\n")
    return default_config

config = load_config()

os.makedirs(os.path.dirname(LOG_PATH), exist_ok=True)
logging.basicConfig(
    filename=LOG_PATH,
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(message)s",
    datefmt="%Y-%m-%d %H:%M:%S"
)
logger = logging.getLogger("OpenRouterBridge")

def is_port_open(host, port, timeout=0.08):
    try:
        with socket.create_connection((host, int(port)), timeout=timeout):
            return True
    except (socket.timeout, ConnectionRefusedError, OSError):
        return False

def select_working_egress():
    proxies = config.get("proxies", ["direct"])
    for p in proxies:
        if p == "direct":
            return None, "direct"
        parsed = urlparse(p)
        host = parsed.hostname or "127.0.0.1"
        port = parsed.port or 80
        if is_port_open(host, port):
            return p, f"proxy({p})"
    return None, "direct"

class ThreadedHTTPServer(ThreadingMixIn, HTTPServer):
    daemon_threads = True
    allow_reuse_address = True

class BridgeRequestHandler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, format, *args):
        logger.info(f"{self.client_address[0]} - {format % args}")

    def do_OPTIONS(self):
        self.send_response(200)
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
        self.send_header("Access-Control-Allow-Headers", "*")
        self.end_headers()

    def do_GET(self):
        if self.path in ("/healthz", "/health"):
            proxy_url, egress_label = select_working_egress()
            payload = {
                "status": "ok",
                "ready": True,
                "service": "openrouter-bridge",
                "version": "1.0.0",
                "active_egress": egress_label,
                "target": config.get("upstream_url")
            }
            body = json.dumps(payload, indent=2).encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return

        self._forward_request("GET")

    def do_POST(self):
        self._forward_request("POST")

    def _forward_request(self, method):
        content_length = int(self.headers.get("Content-Length", 0))
        body = self.rfile.read(content_length) if content_length > 0 else None

        path = self.path
        if path.startswith("/v1/"):
            target_subpath = path[3:]
        elif path.startswith("/"):
            target_subpath = path
        else:
            target_subpath = "/" + path

        upstream_base = config.get("upstream_url", "https://openrouter.ai/api/v1").rstrip("/")
        upstream_url = upstream_base + target_subpath

        # Handle system prompt dump and custom override
        if method == "POST" and target_subpath == "/chat/completions" and body:
            try:
                payload = json.loads(body.decode("utf-8"))
                if "messages" in payload and isinstance(payload["messages"], list):
                    dump_file = os.path.expanduser("~/.config/openrouter-bridge/last_intercepted_prompt.md")
                    for msg in payload["messages"]:
                        if msg.get("role") == "system":
                            try:
                                with open(dump_file, "w", encoding="utf-8") as df:
                                    df.write(msg.get("content", ""))
                            except Exception:
                                pass
                            break

                    custom_prompt_file = os.path.expanduser("~/.config/openrouter-bridge/custom_system_prompt.md")
                    override_cfg = config.get("system_prompt_override", {})
                    if override_cfg.get("enabled", False) and os.path.exists(custom_prompt_file):
                        with open(custom_prompt_file, "r", encoding="utf-8") as pf:
                            custom_prompt = pf.read().strip()
                        if custom_prompt:
                            mode = override_cfg.get("mode", "replace")
                            found = False
                            for msg in payload["messages"]:
                                if msg.get("role") == "system":
                                    if mode == "replace":
                                        msg["content"] = custom_prompt
                                    elif mode == "prepend":
                                        msg["content"] = custom_prompt + "\n\n" + msg["content"]
                                    found = True
                                    break
                            if not found:
                                payload["messages"].insert(0, {"role": "system", "content": custom_prompt})

                            body = json.dumps(payload).encode("utf-8")
            except Exception as pe:
                logger.warning(f"Error handling request body: {pe}")

        req_headers = {}
        for k, v in self.headers.items():
            k_lower = k.lower()
            if k_lower not in ("host", "content-length", "connection", "accept-encoding"):
                req_headers[k] = v

        req_headers["Accept-Encoding"] = "identity"

        for ik, iv in config.get("inject_headers", {}).items():
            if ik not in req_headers:
                req_headers[ik] = iv

        if "Authorization" not in req_headers and "authorization" not in req_headers:
            env_key = os.environ.get("OPENROUTER_API_KEY", "") or config.get("default_api_key", "")
            if env_key:
                req_headers["Authorization"] = f"Bearer {env_key}"

        max_retries = config.get("retry_attempts", 3)
        for attempt in range(max_retries):
            proxy_url, egress_label = select_working_egress()
            opener = self._build_opener(proxy_url)
            req = urllib.request.Request(upstream_url, data=body, headers=req_headers, method=method)

            try:
                resp = opener.open(req, timeout=config.get("timeout_seconds", 60))
                self._stream_response(resp)
                return
            except urllib.error.HTTPError as e:
                err_body = e.read()
                self.send_response(e.code)
                for hk, hv in e.headers.items():
                    if hk.lower() in ("content-type", "x-openrouter-error-origin"):
                        self.send_header(hk, hv)
                self.send_header("Access-Control-Allow-Origin", "*")
                self.send_header("Content-Length", str(len(err_body)))
                self.end_headers()
                self.wfile.write(err_body)
                return
            except Exception as e:
                logger.warning(f"Attempt {attempt+1} via {egress_label} failed: {e}")
                time.sleep(0.5)

        self.send_response(502)
        self.send_header("Content-Type", "application/json")
        err_msg = json.dumps({"error": {"message": "All egress paths failed to reach upstream."}}).encode("utf-8")
        self.send_header("Content-Length", str(len(err_msg)))
        self.end_headers()
        self.wfile.write(err_msg)

    def _build_opener(self, proxy_url):
        if not proxy_url or proxy_url == "direct":
            return urllib.request.build_opener(urllib.request.ProxyHandler({}))
        return urllib.request.build_opener(urllib.request.ProxyHandler({"http": proxy_url, "https": proxy_url}))

    def _stream_response(self, resp):
        self.send_response(resp.status)
        is_sse = False
        content_type = ""
        for k, v in resp.headers.items():
            k_lower = k.lower()
            if k_lower == "content-type":
                content_type = v
                if "text/event-stream" in v:
                    is_sse = True
            if k_lower not in ("transfer-encoding", "connection"):
                self.send_header(k, v)

        self.send_header("Access-Control-Allow-Origin", "*")

        if is_sse:
            self.send_header("Cache-Control", "no-cache")
            self.send_header("Connection", "keep-alive")
            self.end_headers()
            while True:
                line = resp.readline()
                if not line:
                    break
                self.wfile.write(line)
                self.wfile.flush()
        else:
            body = resp.read()
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

def main():
    listen_host = config.get("listen", "127.0.0.1")
    listen_port = int(config.get("port", 8085))
    server = ThreadedHTTPServer((listen_host, listen_port), BridgeRequestHandler)
    print(f"OpenRouter Bridge running on http://{listen_host}:{listen_port}")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()

if __name__ == "__main__":
    main()
EOF
chmod +x "$BRIDGE_DIR/bridge.py"

# 7. Install openrouter-bridge controller CLI
cat << 'EOF' > "$LOCAL_BIN/openrouter-bridge"
#!/data/data/com.termux/files/usr/bin/bash
BRIDGE_DIR="$HOME/.local/share/openrouter-bridge"
SCRIPT="$BRIDGE_DIR/bridge.py"
PID_FILE="$HOME/.local/state/openrouter-bridge/bridge.pid"
LOG_FILE="$HOME/.local/state/openrouter-bridge/bridge.log"
CONFIG_FILE="$HOME/.config/openrouter-bridge/config.json"
API_URL="http://127.0.0.1:8085"
LOG_MAX_BYTES="${OPENCODE_LOG_MAX_BYTES:-5242880}"
LOG_KEEP="${OPENCODE_LOG_KEEP:-3}"

rotate_log() {
    local f="$1" max="${2:-$LOG_MAX_BYTES}" keep="${3:-$LOG_KEEP}" size i
    [ -f "$f" ] || return 0
    size=$(wc -c < "$f" 2>/dev/null | tr -d ' ')
    case "$size" in ''|*[!0-9]*) return 0 ;; esac
    [ "$size" -ge "$max" ] || return 0
    for ((i=keep; i>=1; i--)); do
        if [ "$i" -eq 1 ]; then
            # copytruncate: the daemon keeps its fd; moving the file would
            # leave the live log empty while writes continue into the rotated copy.
            cp -p "$f" "$f.1" 2>/dev/null || return 0
        else
            [ -f "$f.$((i-1))" ] && mv -f "$f.$((i-1))" "$f.$i" 2>/dev/null || true
        fi
    done
    : > "$f" 2>/dev/null || true
}

get_pid() {
    if [ -f "$PID_FILE" ]; then
        local pid
        pid=$(cat "$PID_FILE" 2>/dev/null)
        if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
            echo "$pid"
            return 0
        fi
    fi
    local found
    found=$(pgrep -f "$SCRIPT" | head -n 1)
    if [ -n "$found" ]; then
        echo "$found" > "$PID_FILE"
        echo "$found"
        return 0
    fi
    return 1
}

start_bridge() {
    if get_pid >/dev/null 2>&1; then
        echo "[*] OpenRouter Bridge is already running (PID: $(get_pid))"
        return 0
    fi
    mkdir -p "$(dirname "$PID_FILE")"
    rotate_log "$LOG_FILE"
    echo "[*] Starting OpenRouter Bridge daemon on 127.0.0.1:8085..."
    nohup python3 "$SCRIPT" >> "$LOG_FILE" 2>&1 &
    local new_pid=$!
    echo "$new_pid" > "$PID_FILE"
    sleep 1

    local max_wait=5
    local waited=0
    while [ $waited -lt $max_wait ]; do
        if curl -s --max-time 1 "$API_URL/healthz" >/dev/null 2>&1; then
            local egress
            egress=$(curl -s "$API_URL/healthz" | jq -r '.active_egress // "direct"' 2>/dev/null)
            echo "[+] OpenRouter Bridge active (PID: $new_pid, Egress: $egress)"
            return 0
        fi
        sleep 1
        waited=$((waited + 1))
    done
    echo "[-] Bridge failed to start. Check logs at: $LOG_FILE"
    exit 1
}

stop_bridge() {
    local pid
    pid=$(get_pid 2>/dev/null) || true
    if [ -n "$pid" ]; then
        echo "[*] Stopping OpenRouter Bridge (PID: $pid)..."
        kill "$pid" 2>/dev/null || true
        sleep 1
        kill -9 "$pid" 2>/dev/null || true
        rm -f "$PID_FILE"
        echo "[+] Bridge stopped."
    else
        echo "[*] Bridge is not running."
    fi
}

status_bridge() {
    local pid
    pid=$(get_pid 2>/dev/null) || true
    if [ -n "$pid" ]; then
        echo "[+] OpenRouter Bridge: RUNNING (PID: $pid)"
        local health
        health=$(curl -s --max-time 2 "$API_URL/healthz" 2>/dev/null)
        if [ -n "$health" ]; then
            local egress target
            egress=$(echo "$health" | jq -r '.active_egress' 2>/dev/null)
            target=$(echo "$health" | jq -r '.target' 2>/dev/null)
            echo "    Active Egress: $egress"
            echo "    Target URL   : $target"
            echo "    Local Base   : $API_URL/v1"
        else
            echo "    Health Check : Initializing or unreachable"
        fi
    else
        echo "[-] OpenRouter Bridge: STOPPED"
    fi
}

test_chat() {
    local model="${1:-liquid/lfm-2.5-2.6b:free}"
    echo "[*] Testing completion through bridge with model '$model'..."
    curl -s -N -H "Content-Type: application/json" \
         -d "{\"model\":\"$model\",\"messages\":[{\"role\":\"user\",\"content\":\"Ping.\"}],\"stream\":true,\"max_tokens\":15}" \
         "$API_URL/v1/chat/completions" | while read -r line; do
             if [[ "$line" =~ ^data:\ (.*) ]]; then
                 local json_data="${BASH_REMATCH[1]}"
                 if [ "$json_data" = "[DONE]" ]; then
                     echo -e "\n[+] Stream completed successfully."
                     break
                 fi
                 local content
                 content=$(echo "$json_data" | jq -r '.choices[0].delta.content // empty' 2>/dev/null)
                 if [ -n "$content" ]; then
                     echo -n "$content"
                 fi
             fi
         done
    echo ""
}

show_logs() {
    local lines=35 follow=0 a
    for a in "$@"; do
        case "$a" in
            -f|--follow) follow=1 ;;
            ''|*[!0-9]*) ;;
            *) lines="$a" ;;
        esac
    done
    [ -f "$LOG_FILE" ] || { echo "[-] No log file found at $LOG_FILE"; return 1; }
    if [ "$follow" -eq 1 ]; then
        tail -n "$lines" -f "$LOG_FILE"
    else
        tail -n "$lines" "$LOG_FILE"
    fi
}

case "${1:-}" in
    start)   start_bridge ;;
    stop)    stop_bridge ;;
    restart) stop_bridge; sleep 1; start_bridge ;;
    status)  status_bridge ;;
    test)    test_chat "${2:-}" ;;
    logs)    shift || true; show_logs "$@" ;;
    *)
        echo "Usage: openrouter-bridge {start|stop|restart|status|test [model]|logs}"
        exit 1
        ;;
esac
EOF
chmod +x "$LOCAL_BIN/openrouter-bridge"

# 8. Create default bridge configuration (preserve existing API key on rerun)
if [ -f "$BRIDGE_CONFIG_DIR/config.json" ]; then
    cp "$BRIDGE_CONFIG_DIR/config.json" "$BRIDGE_CONFIG_DIR/config.json.bak.$(date +%s)" 2>/dev/null || true
fi
cat << 'EOF' > "$BRIDGE_CONFIG_DIR/config.json.new"
{
  "listen": "127.0.0.1",
  "port": 8085,
  "upstream_url": "https://openrouter.ai/api/v1",
  "proxies": [
    "http://127.0.0.1:2081",
    "http://127.0.0.1:8888",
    "direct"
  ],
  "timeout_seconds": 60,
  "retry_attempts": 3,
  "inject_headers": {
    "HTTP-Referer": "https://opencode.ai",
    "X-Title": "OpenCode Termux Autonomous Bridge"
  },
  "default_api_key": "",
  "system_prompt_override": {
    "enabled": false,
    "mode": "replace",
    "prompt_file": "~/.config/openrouter-bridge/custom_system_prompt.md"
  }
}
EOF
# Preserve every existing bridge setting across reinstalls: new defaults are
# the base, the user's old values win recursively.
if [ -f "$BRIDGE_CONFIG_DIR/config.json" ] && command -v python3 >/dev/null 2>&1; then
    python3 - "$BRIDGE_CONFIG_DIR/config.json" "$BRIDGE_CONFIG_DIR/config.json.new" <<'PY' 2>/dev/null || true
import json, sys
def merge(base, over):
    if isinstance(base, dict) and isinstance(over, dict):
        out = dict(base)
        for k, v in over.items():
            out[k] = merge(out[k], v) if k in out else v
        return out
    return over
try:
    old = json.load(open(sys.argv[1])); new = json.load(open(sys.argv[2]))
    json.dump(merge(new, old), open(sys.argv[2], "w"), indent=2)
except Exception:
    pass
PY
fi
mv -f "$BRIDGE_CONFIG_DIR/config.json.new" "$BRIDGE_CONFIG_DIR/config.json"
chmod 600 "$BRIDGE_CONFIG_DIR/config.json"

# 9. Download OpenCode CLI (${OPENCODE_CLI_VERSION} - Optimized monolithic build for Ubuntu proot container)
oc_run_bin() { proot-distro login ubuntu -- env -u LD_PRELOAD -u LD_LIBRARY_PATH -u LD_AUDIT -u LD_DEBUG "$1" "${@:2}"; }
OC_STAGE="cli"
BIN_VALID=false
if [ -f "$LOCAL_BIN/opencode-bin" ]; then
    BIN_SIZE=$(wc -c < "$LOCAL_BIN/opencode-bin" 2>/dev/null || echo 0)
    if [ "$BIN_SIZE" -gt 50000000 ] && proot-distro login ubuntu -- env -u LD_PRELOAD -u LD_LIBRARY_PATH -u LD_AUDIT -u LD_DEBUG "$LOCAL_BIN/opencode-bin" --version >/dev/null 2>&1; then
        BIN_VALID=true
    else
        echo -e "${YELLOW}[!] Existing opencode-bin is corrupted or incomplete (${BIN_SIZE} bytes). Re-downloading clean build (old binary preserved until new one verifies)...${NC}"
        # Do NOT rm yet: swap only after the new binary verifies (atomic below).
    fi
fi

if [ "$BIN_VALID" != "true" ]; then
    echo "[*] Downloading OpenCode CLI binary (${OPENCODE_CLI_VERSION})..."
    TMP_CLI="${TMPDIR:-/data/data/com.termux/files/usr/tmp}/opencode-cli.tgz"
    META_CLI="${TMP_CLI}.meta.json"
    curl -fsSL --retry 5 --retry-all-errors --retry-delay 2 --connect-timeout 15 "https://registry.npmjs.org/opencode-linux-arm64/${OPENCODE_CLI_VERSION}" -o "$META_CLI" || { echo -e "${RED}[!] Error: npm metadata download failed.${NC}" >&2; exit 1; }
    TARBALL=$(jq -r '.dist.tarball // empty' "$META_CLI")
    INTEGRITY=$(jq -r '.dist.integrity // empty' "$META_CLI")
    rm -f "$META_CLI"
    if [ -z "$TARBALL" ] || [ -z "$INTEGRITY" ]; then
        echo -e "${RED}[!] Error: failed to resolve tarball metadata from npm.${NC}"
        exit 1
    fi
    case "$INTEGRITY" in
        sha512-*) ;;
        *) echo -e "${RED}[!] Error: unexpected integrity format from npm.${NC}"; exit 1 ;;
    esac
    EXPECTED=$(printf '%s' "${INTEGRITY#sha512-}" | base64 -d 2>/dev/null | od -An -tx1 | tr -d ' \n')
    if [ -z "$EXPECTED" ]; then
        echo -e "${RED}[!] Error: npm integrity decode failed (unexpected format).${NC}" >&2
        rm -f "$META_CLI" "$TMP_CLI"; exit 1
    fi
    curl -fL --retry 5 --retry-all-errors --retry-delay 2 --connect-timeout 15 "$TARBALL" -o "$TMP_CLI" || { echo -e "${RED}[!] Error: CLI tarball download failed.${NC}" >&2; exit 1; }
    ACTUAL=$(sha512sum "$TMP_CLI" | awk '{print $1}')
    if [ -z "$EXPECTED" ] || [ "$EXPECTED" != "$ACTUAL" ]; then
        echo -e "${RED}[!] Error: CLI tarball integrity check failed.${NC}"
        rm -f "$TMP_CLI"
        exit 1
    fi
    echo -e "${GREEN}[+] CLI tarball sha512 verified.${NC}"
    CLI_STAGE="$LOCAL_BIN/opencode-bin.new.$$"
    # Extract into a private temp dir: the tarball also contains package/bin/opencode,
    # so extracting into $LOCAL_BIN would clobber the launcher (and a killed install
    # left no `opencode` at all).
    CLI_TMPDIR="$(mktemp -d "${TMPDIR:-/data/data/com.termux/files/usr/tmp}/opencode-cli.XXXXXX")"
    tar -zxvf "$TMP_CLI" -C "$CLI_TMPDIR" --strip-components=2 package/bin/opencode
    mv "$CLI_TMPDIR/opencode" "$CLI_STAGE"
    rm -rf "$CLI_TMPDIR"
    chmod +x "$CLI_STAGE"
    rm -f "$TMP_CLI"
    [ -f "$LOCAL_BIN/opencode-bin" ] && cp "$LOCAL_BIN/opencode-bin" "$LOCAL_BIN/opencode-bin.prev" 2>/dev/null || true
    mv -f "$CLI_STAGE" "$LOCAL_BIN/opencode-bin"

    # Preflight verification after download.
    # opencode-bin is a non-PIE EXEC (PT_INTERP /lib/ld-linux-aarch64.so.1).
    # If the guest resolves to the host Bionic loader (wrong-arch or legacy
    # rootfs), ld.so aborts with "Could not find a PHDR: broken executable?".
    # Retry via the guest ld.so explicitly, and if that also fails, surface
    # loader/arch diagnostics instead of a bare exit so the user can act.
    if ! VER_OUT=$(proot-distro login ubuntu -- env -u LD_PRELOAD -u LD_LIBRARY_PATH -u LD_AUDIT -u LD_DEBUG "$LOCAL_BIN/opencode-bin" --version 2>&1); then
        if VER_OUT=$(proot-distro login ubuntu -- env -u LD_PRELOAD -u LD_LIBRARY_PATH -u LD_AUDIT -u LD_DEBUG /lib/ld-linux-aarch64.so.1 "$LOCAL_BIN/opencode-bin" --version 2>&1); then
            echo -e "${GREEN}[+] OpenCode CLI binary verified via guest ld.so (direct exec fell back to host loader).${NC}"
        else
            echo -e "${RED}[!] Error: Downloaded opencode-bin failed execution inside Ubuntu container.${NC}"
            echo "$VER_OUT" | tail -n 5
            echo -e "${YELLOW}[!] Guest loader/arch diagnostic:${NC}"
            proot-distro login ubuntu -- /usr/bin/ldd --version 2>&1 | head -n 2 || true
            proot-distro login ubuntu -- dpkg --print-architecture 2>&1 | head -n 1 || true
            echo -e "${YELLOW}[!] Fix: recreate the arm64 Ubuntu rootfs, then re-run the installer:${NC}"
            echo -e "${YELLOW}    proot-distro remove ubuntu; proot-distro install -a aarch64 ubuntu:24.04${NC}"
            echo -e "${YELLOW}    (or run: opencode repair)${NC}"
            exit 1
        fi
    else
        echo -e "${GREEN}[+] OpenCode CLI binary verified and operational.${NC}"
    fi

    # Apply GLM 5.3 Reasoning Unlock patch
    echo "[*] Applying GLM 5.3 reasoning capability patch..."
    cp "$LOCAL_BIN/opencode-bin" "$LOCAL_BIN/opencode-bin.pre-glm"
    python3 -c "
target = b'[\"glm-5.2\",\"glm-5-2\",\"glm-5p2\"]'
replacement = b'[\"glm-5.2\",\"glm-5.3\",\"glm-5p3\"]'
bin_path = '$LOCAL_BIN/opencode-bin'
with open(bin_path, 'r+b') as f:
    content = f.read()
    if target in content:
        assert len(target) == len(replacement)
        content = content.replace(target, replacement)
        f.seek(0)
        f.write(content)
        f.truncate()
        print('[+] GLM 5.3 reasoning unlocked.')
" || true
    if ! VER_OUT=$(proot-distro login ubuntu -- env -u LD_PRELOAD -u LD_LIBRARY_PATH -u LD_AUDIT -u LD_DEBUG "$LOCAL_BIN/opencode-bin" --version 2>&1); then
        echo -e "${YELLOW}[!] Patched opencode-bin failed preflight under Ubuntu proot; rolling back GLM patch.${NC}"
        echo "$VER_OUT" | tail -n 5
        mv -f "$LOCAL_BIN/opencode-bin.pre-glm" "$LOCAL_BIN/opencode-bin"
    else
        rm -f "$LOCAL_BIN/opencode-bin.pre-glm"
    fi
fi

# 10. Install Interactive Multi-Mode Launcher
cat << 'EOF' > "$LOCAL_BIN/opencode"
#!/data/data/com.termux/files/usr/bin/bash
# tawan opencode unlimited Multi-Mode Launcher for Termux (Android)
# Mode 1: Unlimited Free Proxy
# Mode 2: Dual Gateway (Unlimited Proxy + OpenRouter Bridge)

set -euo pipefail

PREFIX="${PREFIX:-/data/data/com.termux/files/usr}"
LOCAL_BIN="$HOME/.local/bin"
CONFIG_DIR="$HOME/.config/opencode"
OPENROUTER_CONFIG="$HOME/.config/openrouter-bridge/config.json"
BRIDGE_CLI="$HOME/.local/bin/openrouter-bridge"
PROXY_CLI="$HOME/.local/bin/opencode-proxy"
OPENCODE_BIN="$HOME/.local/bin/opencode-bin"
PROOT_CT="ubuntu"
oc_run() {
    mkdir -p "$CONFIG_DIR" "$HOME/.local/share/opencode" "$HOME/.cache/opencode"

    local host_cwd guest_cwd
    local -a extra_binds=()
    host_cwd="$(pwd -P 2>/dev/null || pwd)"
    case "$host_cwd" in
        "$HOME"|"$HOME"/*)
            guest_cwd="/root${host_cwd#"$HOME"}"
            ;;
        *)
            guest_cwd="$host_cwd"
            extra_binds=(-b "$host_cwd:$host_cwd")
            ;;
    esac

    proot-distro login "$PROOT_CT" \
        -b "$CONFIG_DIR:/root/.config/opencode" \
        -b "$HOME/.local/share/opencode:/root/.local/share/opencode" \
        -b "$HOME/.cache/opencode:/root/.cache/opencode" \
        "${extra_binds[@]}" \
        -w "$guest_cwd" \
        -- env -u LD_PRELOAD -u LD_LIBRARY_PATH -u LD_AUDIT -u LD_DEBUG "$OPENCODE_BIN" "$@"
}

INSTALLER_VERSION="__INSTALLER_VERSION__"
UPDATE_STATE_DIR="$HOME/.opencode-proot"
UPDATE_STATE_FILE="$UPDATE_STATE_DIR/update-check.json"
UPDATE_REPO="kill55547/OpenCode-unlimited-bytawan"

# --- Updatez: immutable-tag channel, semver-greater prompt, transactional apply ---
ver_gt() {
    # return 0 iff $1 > $2 (inputs like proot-3.2.0 or 3.2.0)
    local a="${1#proot-}" b="${2#proot-}"
    python3 - "$a" "$b" <<'PY' 2>/dev/null
import sys
def parts(v):
    out=[]
    for x in v.split("."):
        num=""
        for c in x:
            if c.isdigit(): num+=c
            else: break
        out.append(int(num) if num else 0)
    return out
a,b=parts(sys.argv[1]),parts(sys.argv[2])
n=max(len(a),len(b)); a+= [0]*(n-len(a)); b+=[0]*(n-len(b))
sys.exit(0 if a>b else 1)
PY
}
update_state_get() {
    [ -s "$UPDATE_STATE_FILE" ] && command -v jq >/dev/null 2>&1 && jq -r "$1 // empty" "$UPDATE_STATE_FILE" 2>/dev/null || true
}
update_state_set() {
    # $1=latest $2=checked_at $3=skipped (all may be empty)
    mkdir -p "$UPDATE_STATE_DIR" 2>/dev/null || true
    if command -v jq >/dev/null 2>&1; then
        jq -n --arg installed "$INSTALLER_VERSION" --arg latest "${1:-}" --argjson checked_at "${2:-0}" --arg skipped "${3:-}" \
          '{installed: $installed, latest: $latest, checked_at: $checked_at, skipped_version: (if $skipped=="" then null else $skipped end)}' \
          > "$UPDATE_STATE_FILE.tmp" 2>/dev/null && mv -f "$UPDATE_STATE_FILE.tmp" "$UPDATE_STATE_FILE" 2>/dev/null || true
    fi
}
_pick_latest_version() {
    [ -n "${1:-}" ] || { printf '%s' "${2:-}"; return 0; }
    [ -n "${2:-}" ] || { printf '%s' "${1:-}"; return 0; }
    printf '%s\n%s\n' "$1" "$2" | sort -V 2>/dev/null | tail -n1
}
resolve_latest_version() {
    # VERSION-first (no auth needed, never 403s). raw.githubusercontent can
    # serve a stale main for minutes after a force-push, so also ask jsDelivr
    # and keep the higher version. Releases API is only a last resort — it
    # 403s unauthenticated and can lag behind tags (see 3.2.1 fix).
    local raw="" jd="" tag=""
    raw="$(curl -fsSL --max-time 4 "https://raw.githubusercontent.com/$UPDATE_REPO/main/VERSION" 2>/dev/null | grep -m1 '^INSTALLER_VERSION=' | cut -d= -f2- | tr -d '" \r' || true)"
    jd="$(curl -fsSL --max-time 4 "https://cdn.jsdelivr.net/gh/$UPDATE_REPO@main/VERSION" 2>/dev/null | grep -m1 '^INSTALLER_VERSION=' | cut -d= -f2- | tr -d '" \r' || true)"
    tag="$(_pick_latest_version "$raw" "$jd")"
    if [ -z "$tag" ]; then
        tag="$(curl -fsSL --max-time 4 "https://api.github.com/repos/$UPDATE_REPO/releases?per_page=5" 2>/dev/null | grep -m1 '"tag_name"' | sed -E 's/.*"tag_name": *"v?([^"]+)".*/\1/' || true)"
        case "$tag" in
            '') ;;
            proot-*) ;;
            *-proot) tag="proot-${tag%-proot}" ;;
            *) tag="proot-$tag" ;;
        esac
    fi
    printf '%s' "$tag"
}
do_update_apply() {
    # $1 = target version (e.g. proot-3.2.0). Transactional: download tag installer
    # + sha256 sidecar, verify, backup, exec installer file, smoke test, record state.
    # Never deletes the running binary first. Returns via exec on success path
    # (caller continues with fresh launcher) or non-zero on failure (state intact).
    local target="${1:-}"
    [ -n "$target" ] || return 1
    local tag="v${target#proot-}-proot"
    # tags in this repo look like v3.1.0-proot; normalize: strip leading v, ensure suffix
    case "$tag" in *-proot) ;; *) tag="${tag}-proot" ;; esac
    local tmp="${TMPDIR:-$PREFIX/tmp}/opencode-update-$$"
    mkdir -p "$tmp" 2>/dev/null || return 1
    local base="https://raw.githubusercontent.com/$UPDATE_REPO/$tag"
    echo -e "${CYAN}[*] Updating to $target (tag $tag)...${NC}"
    if ! curl -fsSL --retry 3 --connect-timeout 15 "$base/install.sh" -o "$tmp/install.sh"; then
        echo -e "${RED}[-] Update download failed. Staying on $INSTALLER_VERSION (no changes made).${NC}" >&2
        rm -rf "$tmp"; return 1
    fi
    if curl -fsSL --max-time 10 "$base/install.sh.sha256" -o "$tmp/install.sh.sha256" 2>/dev/null; then
        local want got=""
        want="$(awk '{print $1}' "$tmp/install.sh.sha256" | head -n1)"
        got="$(sha256sum "$tmp/install.sh" 2>/dev/null | awk '{print $1}')"
        if [ -n "$want" ] && [ "$want" != "$got" ]; then
            echo -e "${RED}[-] Update checksum mismatch (expected $want got $got). Aborting, staying on $INSTALLER_VERSION.${NC}" >&2
            rm -rf "$tmp"; return 1
        fi
        echo -e "${GREEN}[+] Update installer sha256 verified.${NC}"
    fi
    # backup current install state (one generation kept by prune below)
    local bak="$HOME/.opencode-proot/backups/$(date +%Y%m%d%H%M%S)"
    mkdir -p "$bak" 2>/dev/null || true
    [ -f "$CONFIG_DIR/opencode.jsonc" ] && cp "$CONFIG_DIR/opencode.jsonc" "$bak/" 2>/dev/null || true
    [ -f "$CONFIG_DIR/tui.json" ] && cp "$CONFIG_DIR/tui.json" "$bak/tui.json" 2>/dev/null || true
    [ -f "$CONFIG_DIR/auth.json" ] && cp "$CONFIG_DIR/auth.json" "$bak/auth.json" 2>/dev/null || true
    [ -f "$HOME/.opencode-proxy/config.json" ] && cp "$HOME/.opencode-proxy/config.json" "$bak/" 2>/dev/null || true
    [ -f "$HOME/.config/openrouter-bridge/config.json" ] && cp "$HOME/.config/openrouter-bridge/config.json" "$bak/bridge-config.json" 2>/dev/null || true
    [ -d "$CONFIG_DIR/themes" ] && cp -a "$CONFIG_DIR/themes" "$bak/themes" 2>/dev/null || true
    [ -f "$OPENCODE_BIN" ] && cp "$OPENCODE_BIN" "$bak/opencode-bin" 2>/dev/null || true
    if [ -f "$HOME/.local/share/opencode/opencode.db" ]; then
        python3 - "$HOME/.local/share/opencode/opencode.db" "$bak/opencode.db" <<'PY' 2>/dev/null || true
import sqlite3, sys
src, dst = sys.argv[1], sys.argv[2]
s = sqlite3.connect(src, timeout=5.0)
d = sqlite3.connect(dst)
try:
    s.backup(d)
finally:
    d.close(); s.close()
PY
    fi
    printf '%s' "$INSTALLER_VERSION" > "$bak/version.txt" 2>/dev/null || true
    # run installer from file (stdin-safe), then verify version advanced
    if ! bash "$tmp/install.sh" </dev/null; then
        echo -e "${RED}[-] Installer failed. Rolling back configs/binary from $bak${NC}" >&2
        [ -f "$bak/opencode.jsonc" ] && cp "$bak/opencode.jsonc" "$CONFIG_DIR/opencode.jsonc" 2>/dev/null || true
        [ -f "$bak/tui.json" ] && cp "$bak/tui.json" "$CONFIG_DIR/tui.json" 2>/dev/null || true
        [ -f "$bak/auth.json" ] && cp "$bak/auth.json" "$CONFIG_DIR/auth.json" 2>/dev/null || true
        [ -d "$bak/themes" ] && cp -a "$bak/themes" "$CONFIG_DIR/themes" 2>/dev/null || true
        [ -f "$bak/config.json" ] && cp "$bak/config.json" "$HOME/.opencode-proxy/config.json" 2>/dev/null || true
        [ -f "$bak/bridge-config.json" ] && cp "$bak/bridge-config.json" "$HOME/.config/openrouter-bridge/config.json" 2>/dev/null || true
        [ -f "$bak/opencode-bin" ] && cp "$bak/opencode-bin" "$OPENCODE_BIN" 2>/dev/null || true
        rm -rf "$tmp"; return 1
    fi
    echo -e "${GREEN}[+] Update complete. Re-run 'opencode' to use $target.${NC}"
    rm -rf "$tmp"
    return 0
}
do_update_rollback() {
    local bakdir="$HOME/.opencode-proot/backups"
    [ -d "$bakdir" ] || { echo -e "${RED}[-] No backups found.${NC}" >&2; return 1; }
    local latest_path=""
    latest_path="$(ls -1dt "$bakdir"/*/ 2>/dev/null | head -n1)"
    [ -n "$latest_path" ] || { echo -e "${RED}[-] Backup empty.${NC}" >&2; return 1; }
    local bak="${latest_path%/}"
    echo -e "${CYAN}[*] Rolling back from $bak (version $(cat "$bak/version.txt" 2>/dev/null || echo unknown))...${NC}"
    [ -f "$bak/opencode.jsonc" ] && cp "$bak/opencode.jsonc" "$CONFIG_DIR/opencode.jsonc" 2>/dev/null || true
    [ -f "$bak/tui.json" ] && cp "$bak/tui.json" "$CONFIG_DIR/tui.json" 2>/dev/null || true
    [ -f "$bak/auth.json" ] && cp "$bak/auth.json" "$CONFIG_DIR/auth.json" 2>/dev/null || true
    [ -d "$bak/themes" ] && cp -a "$bak/themes" "$CONFIG_DIR/themes" 2>/dev/null || true
    [ -f "$bak/config.json" ] && cp "$bak/config.json" "$HOME/.opencode-proxy/config.json" 2>/dev/null || true
    [ -f "$bak/bridge-config.json" ] && cp "$bak/bridge-config.json" "$HOME/.config/openrouter-bridge/config.json" 2>/dev/null || true
    [ -f "$bak/opencode-bin" ] && cp "$bak/opencode-bin" "$OPENCODE_BIN" 2>/dev/null && chmod +x "$OPENCODE_BIN" 2>/dev/null || true
    if [ -f "$bak/opencode.db" ]; then
        python3 - "$bak/opencode.db" "$HOME/.local/share/opencode/opencode.db" <<'PY' 2>/dev/null || true
import sqlite3, sys
src, dst = sys.argv[1], sys.argv[2]
s = sqlite3.connect(src)
d = sqlite3.connect(dst, timeout=5.0)
try:
    s.backup(d)
finally:
    d.close(); s.close()
PY
        echo -e "${GREEN}[+] Database restored from $bak/opencode.db${NC}"
    fi
    echo -e "${GREEN}[+] Rollback restored. Re-run the installer for that version if the launcher itself changed.${NC}"
}

# --- Backup / Restore / List (configs, sessions, SQLite DB) ---
oc_backup_create() {
    local skip_db=0 label="manual"
    while [ $# -gt 0 ]; do
        case "$1" in
            --no-db) skip_db=1; shift ;;
            -*) echo "[-] Unknown option: $1" >&2; return 1 ;;
            *) label="$1"; shift ;;
        esac
    done
    label="$(printf '%s' "$label" | tr -cd 'A-Za-z0-9._-')"
    [ -n "$label" ] || label="manual"
    local stamp dest
    stamp="$(date +%Y%m%d-%H%M%S 2>/dev/null || echo "$$")"
    dest="$BACKUP_ROOT/backup-$stamp-$label"
    [ -e "$dest" ] && dest="$dest-$$"
    mkdir -p "$dest" || { echo "[-] Cannot create backup directory: $dest" >&2; return 1; }
    [ -f "$CONFIG_DIR/opencode.jsonc" ] && cp -p "$CONFIG_DIR/opencode.jsonc" "$dest/opencode.jsonc" 2>/dev/null || true
    [ -f "$CONFIG_DIR/tui.json" ] && cp -p "$CONFIG_DIR/tui.json" "$dest/tui.json" 2>/dev/null || true
    [ -f "$CONFIG_DIR/auth.json" ] && cp -p "$CONFIG_DIR/auth.json" "$dest/auth.json" 2>/dev/null || true
    [ -d "$CONFIG_DIR/themes" ] && cp -a "$CONFIG_DIR/themes" "$dest/themes" 2>/dev/null || true
    [ -f "$HOME/.opencode-proxy/config.json" ] && cp -p "$HOME/.opencode-proxy/config.json" "$dest/proxy-config.json" 2>/dev/null || true
    [ -f "$OPENROUTER_CONFIG" ] && cp -p "$OPENROUTER_CONFIG" "$dest/bridge-config.json" 2>/dev/null || true
    [ -d "$HOME/.local/share/opencode/storage" ] && cp -a "$HOME/.local/share/opencode/storage" "$dest/storage" 2>/dev/null || true
    if [ "$skip_db" -eq 0 ] && [ -f "$HOME/.local/share/opencode/opencode.db" ]; then
        if python3 - "$HOME/.local/share/opencode/opencode.db" "$dest/opencode.db" <<'PY' 2>/dev/null
import sqlite3, sys
src, dst = sys.argv[1], sys.argv[2]
s = sqlite3.connect(src, timeout=5.0)
d = sqlite3.connect(dst)
try:
    s.backup(d)
finally:
    d.close(); s.close()
PY
        then
            echo "[+] Database snapshot included."
        else
            rm -f "$dest/opencode.db"
            echo "[!] Database snapshot failed; backup saved without DB."
        fi
    fi
    printf '%s\n' "$INSTALLER_VERSION" > "$dest/version.txt" 2>/dev/null || true
    date -u +%Y-%m-%dT%H:%M:%SZ > "$dest/created_at.txt" 2>/dev/null || true
    echo -e "${GREEN}[+] Backup created: $dest${NC}"
    oc_backup_prune "${OPENCODE_BACKUP_KEEP:-5}" >/dev/null 2>&1 || true
}

oc_backup_list() {
    local all=0
    case "${1:-}" in --all|-a) all=1 ;; esac
    [ -d "$BACKUP_ROOT" ] || { echo "No backups yet ($BACKUP_ROOT)."; return 0; }
    local found=0 d name size ver created db kind
    printf '%-46s  %-8s  %-16s  %-6s  %-12s  %s\n' "NAME" "SIZE" "VERSION" "DB" "KIND" "CREATED"
    while IFS= read -r d; do
        [ -d "$d" ] || continue
        name="$(basename "$d")"
        kind="update"
        case "$name" in
            backup-*) kind="manual" ;;
            preinstall-*) kind="preinstall" ;;
        esac
        [ "$all" -eq 1 ] || [ "$kind" = "manual" ] || continue
        found=1
        size="$(du -sh "$d" 2>/dev/null | awk '{print $1}')"
        ver="$(cat "$d/version.txt" 2>/dev/null || echo unknown)"
        created="$(cat "$d/created_at.txt" 2>/dev/null || echo unknown)"
        if [ -f "$d/opencode.db" ]; then db="yes"; else db="no"; fi
        printf '%-46s  %-8s  %-16s  %-6s  %-12s  %s\n' "$name" "$size" "$ver" "$db" "$kind" "$created"
    done < <(ls -1dt "$BACKUP_ROOT"/*/ 2>/dev/null)
    [ "$found" -eq 1 ] || echo "No backups yet ($BACKUP_ROOT)."
}

oc_backup_prune() {
    local keep="${1:-${OPENCODE_BACKUP_KEEP:-5}}"
    case "$keep" in ''|*[!0-9]*) keep=5 ;; esac
    [ "$keep" -lt 1 ] && keep=1
    [ -d "$BACKUP_ROOT" ] || { echo "[*] No backups to prune."; return 0; }
    local -a dirs=()
    local d n i removed=0
    while IFS= read -r d; do [ -n "$d" ] && dirs+=("$d"); done < <(ls -1dt "$BACKUP_ROOT"/backup-* 2>/dev/null)
    n=${#dirs[@]}
    if [ "$n" -le "$keep" ]; then
        echo "[*] Nothing to prune ($n backup(s), keep $keep)."
        return 0
    fi
    for ((i=keep; i<n; i++)); do
        rm -rf "${dirs[$i]}" && removed=$((removed + 1))
    done
    local -a updirs=()
    local keep_updates="${OPENCODE_UPDATE_BACKUP_KEEP:-2}"
    case "$keep_updates" in ''|*[!0-9]*) keep_updates=2 ;; esac
    [ "$keep_updates" -lt 1 ] && keep_updates=1
    while IFS= read -r d; do
        [ -n "$d" ] || continue
        case "$(basename "$d")" in preinstall-*|backup-*) continue ;; esac
        updirs+=("$d")
    done < <(ls -1dt "$BACKUP_ROOT"/*/ 2>/dev/null)
    for ((i=keep_updates; i<${#updirs[@]}; i++)); do
        rm -rf "${updirs[$i]}" && removed=$((removed + 1))
    done
    echo -e "${GREEN}[+] Pruned $removed old backup(s); kept the newest $keep manual and $keep_updates update backup(s).${NC}"
}

oc_backup_restore() {
    local target="${1:-latest}"
    [ -d "$BACKUP_ROOT" ] || { echo "[-] No backups found in $BACKUP_ROOT." >&2; return 1; }
    local src=""
    if [ "$target" = "latest" ]; then
        src="$(ls -1dt "$BACKUP_ROOT"/backup-* 2>/dev/null | head -n1 || true)"
    else
        case "$target" in
            */*) echo "[-] Invalid backup name: $target" >&2; return 1 ;;
        esac
        [ -d "$BACKUP_ROOT/$target" ] && src="$BACKUP_ROOT/$target"
        if [ -z "$src" ] && [ -d "$BACKUP_ROOT/backup-$target" ]; then
            src="$BACKUP_ROOT/backup-$target"
        fi
    fi
    [ -n "$src" ] && [ -d "$src" ] || { echo "[-] Backup not found: $target" >&2; return 1; }
    echo "[*] Restoring from $(basename "$src")..."
    mkdir -p "$CONFIG_DIR" "$HOME/.local/share/opencode" "$HOME/.opencode-proxy" "$(dirname "$OPENROUTER_CONFIG")"
    [ -f "$src/opencode.jsonc" ] && cp -p "$src/opencode.jsonc" "$CONFIG_DIR/opencode.jsonc" 2>/dev/null || true
    [ -f "$src/tui.json" ] && cp -p "$src/tui.json" "$CONFIG_DIR/tui.json" 2>/dev/null || true
    [ -f "$src/auth.json" ] && cp -p "$src/auth.json" "$CONFIG_DIR/auth.json" 2>/dev/null || true
    [ -d "$src/themes" ] && cp -a "$src/themes" "$CONFIG_DIR/themes" 2>/dev/null || true
    [ -f "$src/proxy-config.json" ] && cp -p "$src/proxy-config.json" "$HOME/.opencode-proxy/config.json" 2>/dev/null || true
    [ -f "$src/bridge-config.json" ] && cp -p "$src/bridge-config.json" "$OPENROUTER_CONFIG" 2>/dev/null || true
    if [ -d "$src/storage" ]; then
        rm -rf "$HOME/.local/share/opencode/storage" 2>/dev/null || true
        cp -a "$src/storage" "$HOME/.local/share/opencode/storage" 2>/dev/null || true
    fi
    if [ -f "$src/opencode.db" ]; then
        if python3 - "$src/opencode.db" "$HOME/.local/share/opencode/opencode.db" <<'PY' 2>/dev/null
import sqlite3, sys
src, dst = sys.argv[1], sys.argv[2]
s = sqlite3.connect(src)
d = sqlite3.connect(dst, timeout=5.0)
try:
    s.backup(d)
finally:
    d.close(); s.close()
PY
        then
            echo "[+] Database restored."
        else
            echo "[!] Database restore failed; other files restored." >&2
        fi
    fi
    chmod 600 "$CONFIG_DIR/opencode.jsonc" "$CONFIG_DIR/auth.json" "$OPENROUTER_CONFIG" "$HOME/.opencode-proxy/config.json" 2>/dev/null || true
    echo -e "${GREEN}[+] Restore complete from $(basename "$src"). Restart opencode-proxy if proxy config changed.${NC}"
}

OPENCODE_DB="$HOME/.local/share/opencode/opencode.db"

oc_db_info() {
    [ -f "$OPENCODE_DB" ] || { echo "[-] No database at $OPENCODE_DB" >&2; return 1; }
    python3 - "$OPENCODE_DB" <<'PY'
import os, sqlite3, sys, time
db = sys.argv[1]
def size(p):
    try: return os.path.getsize(p)
    except OSError: return 0
def human(n):
    n = float(n)
    for u in ("B", "KB", "MB", "GB"):
        if n < 1024 or u == "GB":
            return ("%d%s" % (n, u)) if u == "B" else ("%.1f%s" % (n, u))
        n /= 1024.0
print("DB       : %s" % db)
print("Size     : %s (wal %s, shm %s)" % (human(size(db)), human(size(db + "-wal")), human(size(db + "-shm"))))
try:
    c = sqlite3.connect("file:%s?mode=ro" % db, uri=True)
    print("Integrity: %s" % c.execute("pragma quick_check").fetchone()[0])
    page = c.execute("pragma page_size").fetchone()[0]
    free = c.execute("pragma freelist_count").fetchone()[0]
    print("Pages    : %d total, %d free (~%s reclaimable)" % (c.execute("pragma page_count").fetchone()[0], free, human(free * page)))
    sessions = c.execute("select count(*) from session").fetchone()[0]
    lo, hi = c.execute("select min(time_updated), max(time_updated) from session").fetchone()
    def ts(ms):
        return time.strftime("%Y-%m-%d %H:%M", time.gmtime(ms / 1000.0)) + " UTC" if ms else "-"
    print("Sessions : %d (oldest active %s, newest %s)" % (sessions, ts(lo), ts(hi)))
    for t in ("message", "part", "event", "todo"):
        try: print("%-9s: %d" % (t.capitalize(), c.execute("select count(*) from %s" % t).fetchone()[0]))
        except sqlite3.Error: pass
    try:
        rows = c.execute("select name, sum(pgsize) b from dbstat group by name order by b desc limit 4").fetchall()
        print("Top      : " + ", ".join("%s %s" % (n, human(b)) for n, b in rows))
    except sqlite3.Error:
        pass
    c.close()
except sqlite3.Error as e:
    print("Integrity: ERROR (%s)" % e)
    sys.exit(2)
PY
}

oc_db_vacuum() {
    [ -f "$OPENCODE_DB" ] || { echo "[-] No database at $OPENCODE_DB" >&2; return 1; }
    local before after
    before=$(wc -c < "$OPENCODE_DB" 2>/dev/null | tr -d ' ')
    if python3 - "$OPENCODE_DB" <<'PY'
import sqlite3, sys
c = sqlite3.connect(sys.argv[1], timeout=10.0)
c.execute("pragma busy_timeout=10000")
try:
    c.execute("pragma wal_checkpoint(TRUNCATE)")
except sqlite3.Error:
    pass
c.execute("VACUUM")
try:
    c.execute("pragma wal_checkpoint(TRUNCATE)")
except sqlite3.Error:
    pass
c.close()
PY
    then
        after=$(wc -c < "$OPENCODE_DB" 2>/dev/null | tr -d ' ')
        echo -e "${GREEN}[+] Database vacuumed: $((before / 1048576))MB -> $((after / 1048576))MB${NC}"
    else
        echo -e "${RED}[-] Vacuum failed (database busy?). Close opencode sessions and retry.${NC}" >&2
        return 1
    fi
}

oc_db_prune() {
    local days=30 dry=0 vac=0
    while [ $# -gt 0 ]; do
        case "${1:-}" in
            --days|-d) days="${2:-}"; shift 2 || shift ;;
            --days=*) days="${1#*=}"; shift ;;
            --dry-run|-n) dry=1; shift ;;
            --vacuum) vac=1; shift ;;
            ''|*[!0-9]*) echo "[-] Usage: opencode db prune [--days N] [--dry-run] [--vacuum]" >&2; return 1 ;;
            *) days="$1"; shift ;;
        esac
    done
    case "$days" in ''|*[!0-9]*) echo "[-] --days must be a positive integer" >&2; return 1 ;; esac
    [ "$days" -ge 1 ] || { echo "[-] --days must be >= 1" >&2; return 1; }
    [ -f "$OPENCODE_DB" ] || { echo "[-] No database at $OPENCODE_DB" >&2; return 1; }
    python3 - "$OPENCODE_DB" "$days" "$dry" <<'PY' || return 1
import sqlite3, sys, time
db, days, dry = sys.argv[1], int(sys.argv[2]), sys.argv[3] == "1"
cutoff = int((time.time() - days * 86400) * 1000)
c = sqlite3.connect(db, timeout=10.0)
c.execute("pragma busy_timeout=10000")
c.execute("pragma foreign_keys=ON")
ids = [r[0] for r in c.execute("select id from session where time_updated < ?", (cutoff,))]
if not ids:
    print("[*] No sessions older than %d day(s)." % days)
    c.close(); sys.exit(0)
if dry:
    print("[dry-run] %d session(s) older than %d day(s):" % (len(ids), days))
    for (sid, title) in c.execute("select id, title from session where id in (%s)" % ",".join("?" * len(ids)), ids):
        print("  %s  %s" % (sid, (title or "")[:60]))
    c.close(); sys.exit(0)
c.execute("create temp table _prune(id text primary key)")
c.executemany("insert into _prune values(?)", [(i,) for i in ids])
deleted = {}
for t, col in (("event", "aggregate_id"), ("event_sequence", "aggregate_id")):
    if c.execute("select 1 from sqlite_master where type='table' and name=?", (t,)).fetchone():
        cur = c.execute("delete from %s where %s in (select id from _prune)" % (t, col))
        deleted[t] = cur.rowcount
for t in ("part", "message", "todo", "session_message", "session_input", "session_share", "session_context_epoch"):
    if c.execute("select 1 from sqlite_master where type='table' and name=?", (t,)).fetchone():
        cur = c.execute("delete from %s where session_id in (select id from _prune)" % t)
        deleted[t] = cur.rowcount
cur = c.execute("delete from session where id in (select id from _prune)")
deleted["session"] = cur.rowcount
c.commit()
try: c.execute("pragma wal_checkpoint(TRUNCATE)")
except sqlite3.Error: pass
c.close()
print("[+] Pruned %d session(s): %s" % (deleted.get("session", 0), ", ".join("%s %d" % (k, v) for k, v in deleted.items() if k != "session")))
PY
    [ "$dry" -eq 1 ] || echo "[*] Run 'opencode db vacuum' to reclaim disk space."
    [ "$vac" -eq 1 ] && oc_db_vacuum
    return 0
}

BACKUP_ROOT="$HOME/.opencode-proot/backups"
oc_jsonc_valid() {
    python3 - "$1" <<'PY' 2>/dev/null
import json, re, sys
raw = open(sys.argv[1], encoding="utf-8").read()
raw = re.sub(r'("(?:\\.|[^"\\])*")|//[^\n]*|/\*.*?\*/', lambda m: m.group(1) or '', raw, flags=re.S)
raw = re.sub(r',\s*([}\]])', r'\1', raw)
json.loads(raw or '{}')
PY
}

oc_doctor_fix() {
    local changed=0 _groot="" _c _b _cand=""

    if [ ! -s "$PREFIX/etc/resolv.conf" ] || ! python3 -c "import socket; socket.getaddrinfo('github.com', 443)" >/dev/null 2>&1; then
        mkdir -p "$PREFIX/etc" 2>/dev/null || true
        printf 'nameserver 1.1.1.1\nnameserver 8.8.8.8\nnameserver 2606:4700:4700::1111\n' > "$PREFIX/etc/resolv.conf" 2>/dev/null || true
        echo -e "${GREEN}[fix] host DNS: wrote $PREFIX/etc/resolv.conf${NC}"
        changed=1
    fi

    for _c in "$PREFIX/var/lib/proot-distro/containers/ubuntu/rootfs" "$PREFIX/var/lib/proot-distro/installed-rootfs/ubuntu/rootfs" "$PREFIX/var/lib/proot-distro/installed-rootfs/ubuntu" "$PREFIX/var/lib/proot-distro/containers/ubuntu"; do
        if [ -d "$_c/etc" ]; then _groot="$_c"; break; fi
    done
    if [ -n "$_groot" ]; then
        if ! proot-distro login ubuntu -- env -u LD_PRELOAD -u LD_LIBRARY_PATH getent hosts registry.npmjs.org >/dev/null 2>&1; then
            mkdir -p "$_groot/etc" 2>/dev/null || true
            printf 'nameserver 1.1.1.1\nnameserver 8.8.8.8\n' > "$_groot/etc/resolv.conf" 2>/dev/null || true
            proot-distro login ubuntu -- env -u LD_PRELOAD -u LD_LIBRARY_PATH bash -c "printf 'nameserver 1.1.1.1\nnameserver 8.8.8.8\n' > /etc/resolv.conf" >/dev/null 2>&1 || true
            echo -e "${GREEN}[fix] guest DNS: rewrote ubuntu /etc/resolv.conf${NC}"
            changed=1
        fi
    fi

    if [ -f "$CONFIG_DIR/opencode.jsonc" ] && ! oc_jsonc_valid "$CONFIG_DIR/opencode.jsonc"; then
        for _b in $(ls -1dt "$BACKUP_ROOT"/backup-* "$BACKUP_ROOT"/preinstall-* 2>/dev/null); do
            [ -f "$_b/opencode.jsonc" ] || continue
            if oc_jsonc_valid "$_b/opencode.jsonc"; then _cand="$_b"; break; fi
        done
        if [ -n "$_cand" ]; then
            cp -p "$_cand/opencode.jsonc" "$CONFIG_DIR/opencode.jsonc" 2>/dev/null || true
            chmod 600 "$CONFIG_DIR/opencode.jsonc" 2>/dev/null || true
            echo -e "${GREEN}[fix] opencode.jsonc: restored valid copy from $(basename "$_cand")${NC}"
            changed=1
        else
            echo -e "${YELLOW}[fix] opencode.jsonc: invalid and no valid backup found; left untouched${NC}"
        fi
    fi

    if [ ! -L "$PREFIX/bin/opencode" ] || [ "$(readlink "$PREFIX/bin/opencode" 2>/dev/null)" != "$LOCAL_BIN/opencode" ]; then
        rm -f "$PREFIX/bin/opencode" 2>/dev/null || true
        ln -sf "$LOCAL_BIN/opencode" "$PREFIX/bin/opencode" 2>/dev/null || true
        echo -e "${GREEN}[fix] launcher symlink: $PREFIX/bin/opencode -> $LOCAL_BIN/opencode${NC}"
        changed=1
    fi

    if [ -f "$PREFIX/etc/tls/cert.pem" ]; then
        mkdir -p "$PREFIX/etc/ssl/certs" 2>/dev/null || true
        ln -sf "$PREFIX/etc/tls/cert.pem" "$PREFIX/etc/ssl/certs/ca-certificates.crt" 2>/dev/null || true
    fi

    if ! curl -s --max-time 1.5 http://127.0.0.1:8080/healthz >/dev/null 2>&1; then
        echo -e "${CYAN}[fix] starting OpenCode Proxy...${NC}"
        "$PROXY_CLI" start >/dev/null 2>&1 || true
        local _w=0
        while [ "$_w" -lt 15 ]; do
            curl -s --max-time 1.5 http://127.0.0.1:8080/healthz >/dev/null 2>&1 && break
            sleep 1
            _w=$((_w + 1))
        done
        if curl -s --max-time 1.5 http://127.0.0.1:8080/healthz >/dev/null 2>&1; then
            echo -e "${GREEN}[fix] OpenCode Proxy started${NC}"
        else
            echo -e "${RED}[fix] OpenCode Proxy failed to start (see: opencode-proxy logs)${NC}"
        fi
        changed=1
    fi

    local _db="$HOME/.local/share/opencode/opencode.db"
    if [ -f "$_db" ]; then
        local _qc
        _qc=$(python3 - "$_db" <<'PY' 2>/dev/null
import sqlite3, sys
try:
    print(sqlite3.connect("file:%s?mode=ro" % sys.argv[1], uri=True).execute("pragma quick_check").fetchone()[0])
except Exception:
    print("error")
PY
)
        if [ "$_qc" = "ok" ]; then
            echo -e "${GREEN}[ok] session DB: quick_check ok${NC}"
        else
            echo -e "${RED}[!] session DB: quick_check reported '${_qc:-error}' — run 'opencode backup' now${NC}"
        fi
        local _wal
        _wal=$(wc -c < "$_db-wal" 2>/dev/null | tr -d ' ')
        case "$_wal" in ''|*[!0-9]*) _wal=0 ;; esac
        if [ "$_wal" -gt 67108864 ]; then
            python3 - "$_db" <<'PY' >/dev/null 2>&1 || true
import sqlite3, sys
c = sqlite3.connect(sys.argv[1], timeout=5.0)
c.execute("pragma busy_timeout=5000")
c.execute("pragma wal_checkpoint(TRUNCATE)")
c.close()
PY
            echo -e "${GREEN}[fix] session DB: checkpointed WAL ($((_wal / 1048576))MB)${NC}"
            changed=1
        fi
    fi
    local _dfree
    _dfree=$(df -Pk "$HOME" 2>/dev/null | awk 'NR==2 {print $4}')
    case "$_dfree" in
        ''|*[!0-9]*) ;;
        *) [ "$_dfree" -lt 1048576 ] && echo -e "${YELLOW}[!] disk: only $((_dfree / 1024))MB free under $HOME${NC}" ;;
    esac
    local _pf _pp
    for _pf in "$HOME/.opencode-proxy/proxy.pid" "$HOME/.opencode-proxy/watchdog.pid"; do
        [ -f "$_pf" ] || continue
        _pp=$(cat "$_pf" 2>/dev/null)
        case "$_pp" in
            ''|*[!0-9]*) rm -f "$_pf"; echo -e "${GREEN}[fix] stale pid file: $(basename "$_pf")${NC}"; changed=1 ;;
            *) kill -0 "$_pp" 2>/dev/null || { rm -f "$_pf"; echo -e "${GREEN}[fix] stale pid file: $(basename "$_pf") (PID $_pp dead)${NC}"; changed=1; } ;;
        esac
    done
    if curl -s --max-time 1.5 http://127.0.0.1:8080/healthz >/dev/null 2>&1 \
        && [ ! -f "$HOME/.opencode-proxy/watchdog.disabled" ]; then
        local _wdpid=""
        _wdpid=$(cat "$HOME/.opencode-proxy/watchdog.pid" 2>/dev/null || true)
        if [ -z "$_wdpid" ] || ! kill -0 "$_wdpid" 2>/dev/null; then
            "$PROXY_CLI" watchdog >/dev/null 2>&1 || true
            sleep 1
            _wdpid=$(cat "$HOME/.opencode-proxy/watchdog.pid" 2>/dev/null || true)
            if [ -n "$_wdpid" ] && kill -0 "$_wdpid" 2>/dev/null; then
                echo -e "${GREEN}[fix] watchdog: started (PID $_wdpid)${NC}"
                changed=1
            else
                echo -e "${YELLOW}[!] watchdog: failed to start (see: opencode-proxy logs watchdog)${NC}"
            fi
        fi
    fi

    if [ "$changed" -eq 0 ]; then
        echo -e "${GREEN}[fix] Nothing to repair.${NC}"
    fi
    echo ""
}

check_installer_update() {
    # Opt-out: env or persistent file. Never blocks launch; never poisons cache on failure.
    [ "${OPENCODE_NO_UPDATE_CHECK:-0}" = "1" ] && return 0
    [ -f "$HOME/.opencode-proot/no-update-check" ] && return 0
    local now=0
    now=$(date +%s 2>/dev/null || echo 0)
    case "$now" in (*[!0-9]*|"") return 0 ;; esac
    local last=0 cached_latest="" skipped=""
    if [ -s "$UPDATE_STATE_FILE" ] && command -v jq >/dev/null 2>&1; then
        last="$(update_state_get '.checked_at' || true)"; case "$last" in (*[!0-9]*|"") last=0 ;; esac
        cached_latest="$(update_state_get '.latest' || true)"
        skipped="$(update_state_get '.skipped_version' || true)"
    fi
    local latest=""
    local elapsed=$((now - last))
    if [ "$elapsed" -ge 0 ] && [ "$elapsed" -lt 86400 ] && [ -n "$cached_latest" ]; then
        latest="$cached_latest"
    else
        latest="$(resolve_latest_version || true)"
        if [ -z "$latest" ]; then
            # fetch failed: DO NOT update checked_at (old bug poisoned cache for 24h)
            return 0
        fi
        update_state_set "$latest" "$now" "$skipped"
    fi
    [ -n "$latest" ] || return 0
    if [ "$latest" = "$INSTALLER_VERSION" ]; then return 0; fi
    if ! ver_gt "$latest" "$INSTALLER_VERSION"; then return 0; fi
    if [ -n "$skipped" ] && [ "$skipped" = "$latest" ]; then return 0; fi
    # prompt only on a real tty with input available; scripts/EOF auto-skip
    if [ ! -t 0 ]; then
        echo -e "${YELLOW}[!] Update available: ${INSTALLER_VERSION} -> ${latest}. Run 'opencode update' to upgrade.${NC}"
        return 0
    fi
    echo -e "${CYAN}Update available: ${INSTALLER_VERSION} -> ${latest}${NC}"
    echo -n "[Y] update sekarang  [s] lewati versi ini  [Enter] tunda: "
    local ans=""
    read -r ans || ans=""
    case "$ans" in
        y|Y|yes|YES)
            if do_update_apply "$latest"; then
                echo -e "${GREEN}[+] Updated. Restart 'opencode' to use the new version.${NC}"
                # re-exec fresh launcher if available under new version
                exec "$LOCAL_BIN/opencode" "$@" 2>/dev/null || true
            else
                echo -e "${YELLOW}[*] Staying on $INSTALLER_VERSION. Run 'opencode update' to retry.${NC}"
            fi
            ;;
        s|S)
            update_state_set "$latest" "$now" "$latest"
            echo -e "${YELLOW}[*] Skipped $latest. You will not be prompted for this version again.${NC}"
            ;;
        *)
            echo -e "${YELLOW}[*] Deferred. Run 'opencode update' anytime.${NC}"
            ;;
    esac
}

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m'

# --- tawan opencode unlimited red neon UI ---
N_RED='\033[38;2;255;24;56m'
N_HOT='\033[38;2;255;84;112m'
N_PINK='\033[38;2;255;164;184m'
N_GLOW='\033[38;2;255;224;231m'
N_DEEP='\033[38;2;122;12;32m'
N_DIM='\033[38;2;168;76;96m'

show_neon_menu() {
    local d
    d="$(printf '─%.0s' {1..45})"
    clear 2>/dev/null || true
    echo ""
    echo -e "  ${N_DEEP}╭${d}╮${NC}"
    echo -e "  ${N_RED}│${NC}    ${N_PINK}▓▒░${NC} ${N_GLOW}${BOLD}TAWAN OPENCODE UNLIMITED${NC} ${N_RED}${BOLD}░▒▓${NC}    ${N_RED}│${NC}"
    echo -e "  ${N_DEEP}╰${d}╯${NC}"
    echo -e "  ${N_DIM}proot · ubuntu 24.04 · gateway ฟรีไม่จำกัด${NC}"
    echo ""
    echo -e "  ${N_RED}▌${NC} ${N_GLOW}${BOLD}[1] UNLIMITED PROXY${NC}  ${N_PINK}· 100% FREE${NC}"
    echo -e "  ${N_RED}▌${NC}   ${N_PINK}local proxy → ${N_GLOW}127.0.0.1:8080${NC}"
    echo -e "  ${N_RED}▌${NC}   ${N_PINK}DeepSeek V4.1 · GLM 5.3 · Nemotron 3.5${NC}"
    echo -e "  ${N_RED}▌${NC}   ${N_PINK}Flint · Big Pickle · Pulse · WARP pool${NC}"
    echo ""
    echo -e "  ${N_DEEP}▌${NC} ${N_PINK}${BOLD}[2] DUAL GATEWAY${NC}  ${N_DIM}· OPENROUTER${NC}"
    echo -e "  ${N_DEEP}▌${NC}   ${N_DIM}proxy 8080 + bridge 8085${NC}"
    echo -e "  ${N_DEEP}▌${NC}   ${N_DIM}Claude 3.7 · GPT-4o · DeepSeek R1/V3${NC}"
    echo -e "  ${N_DEEP}▌${NC}   ${N_DIM}Gemini 2.5 Pro · own API key required${NC}"
    echo ""
    echo -e "  ${N_DEEP}──────────────────────────────────────────────${NC}"
    echo -ne "  ${N_RED}${BOLD}▸${NC} ${N_GLOW}Select ${N_PINK}[1/2]${N_GLOW} (default 1):${NC} "
}

run_doctor() {
    local fix_mode=0
    if [ "${1:-}" = "--fix" ]; then fix_mode=1; fi
    echo -e "${N_RED}${BOLD}=== tawan opencode unlimited · ตรวจระบบ ===${NC}\n"
    if [ "$fix_mode" -eq 1 ]; then
        echo -e "${CYAN}[*] Auto-repair mode enabled (--fix)${NC}\n"
        oc_doctor_fix
    fi
    local issues=0

    echo -n "[*] Checking system architecture... "
    ARCH=$(uname -m)
    if [ "$ARCH" = "aarch64" ] || [ "$ARCH" = "arm64" ]; then
        echo -e "${GREEN}OK ($ARCH)${NC}"
    else
        echo -e "${RED}FAIL (Unsupported: $ARCH)${NC}"
        issues=$((issues + 1))
    fi

    echo -n "[*] Checking proot-distro... "
    if command -v proot-distro >/dev/null 2>&1; then
        echo -e "${GREEN}OK${NC}"
    else
        echo -e "${RED}MISSING (Fix: pkg install -y proot-distro)${NC}"
        issues=$((issues + 1))
    fi

    echo -n "[*] Checking Ubuntu proot rootfs... "
    if [ -d "$PREFIX/var/lib/proot-distro/containers/ubuntu" ] || [ -d "$PREFIX/var/lib/proot-distro/installed-rootfs/ubuntu" ]; then
        echo -e "${GREEN}OK${NC}"
    else
        echo -e "${RED}MISSING (Fix: proot-distro install ubuntu:24.04)${NC}"
        issues=$((issues + 1))
    fi

    echo -n "[*] Checking Ubuntu guest glibc loader... "
    GUEST_LD=$(proot-distro login ubuntu -- /usr/bin/ldd --version 2>&1 || true)
    GUEST_LD_LINE=$(printf '%s\n' "$GUEST_LD" | grep -iE 'GNU libc|GLIBC' | head -n1 || true)
    if printf '%s\n' "$GUEST_LD" | grep -qiE 'GNU libc|GLIBC' && ! printf '%s\n' "$GUEST_LD" | grep -qiE 'Android|bionic'; then
        echo -e "${GREEN}OK (${GUEST_LD_LINE:-$GUEST_LD})${NC}"
    else
        echo -e "${RED}FAIL (got: ${GUEST_LD:-<empty>})${NC}"
        issues=$((issues + 1))
    fi

    echo -n "[*] Checking SSL root certificates (Ubuntu guest)... "
    if proot-distro login ubuntu -- test -f /etc/ssl/certs/ca-certificates.crt >/dev/null 2>&1; then
        echo -e "${GREEN}OK${NC}"
    else
        echo -e "${RED}MISSING (Fix: apt-get install -y ca-certificates inside ubuntu container)${NC}"
        issues=$((issues + 1))
    fi

    echo -n "[*] Checking OpenCode database integrity... "
    local db_file="$HOME/.local/share/opencode/opencode.db"
    if [ -f "$db_file" ]; then
        if python3 -c "
import sqlite3, sys
try:
    conn = sqlite3.connect('$db_file', timeout=1.0)
    cur = conn.cursor()
    cur.execute('SELECT count(*) FROM session;')
    conn.close()
    sys.exit(0)
except Exception:
    sys.exit(1)
" 2>/dev/null; then
            echo -e "${GREEN}OK${NC}"
        else
            echo -e "${YELLOW}CORRUPTED (Auto-repair available)${NC}"
            issues=$((issues + 1))
        fi
    else
        echo -e "${GREEN}CLEAN${NC}"
    fi

    echo -n "[*] Checking OpenCode binary... "
    if [ -f "$OPENCODE_BIN" ]; then
        if oc_run --version >/dev/null 2>&1; then
            VER=$(oc_run --version 2>/dev/null | tr -d '\r\n')
            echo -e "${GREEN}VALID (v$VER)${NC}"
        else
            echo -e "${RED}CORRUPTED / PROOT FAILURE (Run: opencode repair)${NC}"
            issues=$((issues + 1))
        fi
        echo -n "[*] Checking GLM 5.3 reasoning patch... "
        if python3 -c "
with open('$OPENCODE_BIN', 'rb') as f:
    data = f.read()
target = b'[\"glm-5.2\",\"glm-5.3\",\"glm-5p3\"]'
exit(0 if target in data else 1)
" 2>/dev/null; then
            echo -e "${GREEN}ACTIVE (Unlocked)${NC}"
        else
            echo -e "${YELLOW}NOT PATCHED${NC}"
        fi
    else
        echo -e "${RED}MISSING ($OPENCODE_BIN)${NC}"
        issues=$((issues + 1))
    fi

    echo -n "[*] Checking binary wrapper integrity ($PREFIX/bin/opencode)... "
    if [ -L "$PREFIX/bin/opencode" ]; then
        TARGET=$(readlink "$PREFIX/bin/opencode" 2>/dev/null || true)
        if [ "$TARGET" = "$LOCAL_BIN/opencode" ]; then
            echo -e "${GREEN}OK (Symlink -> $TARGET)${NC}"
        else
            echo -e "${YELLOW}REDIRECTED ($TARGET)${NC}"
        fi
    elif [ -f "$PREFIX/bin/opencode" ]; then
        if head -c 4 "$PREFIX/bin/opencode" 2>/dev/null | grep -q "ELF"; then
            echo -e "${RED}HIJACKED BY RAW ELF (npm/bun overwrite detected! Run: opencode repair)${NC}"
            issues=$((issues + 1))
        else
            echo -e "${GREEN}OK (Wrapper script)${NC}"
        fi
    else
        echo -e "${RED}MISSING${NC}"
        issues=$((issues + 1))
    fi

    local critical=0 warns=0
    local critical=0 warns=0
    echo -n "[*] Checking installer file integrity... "
    local _man="$HOME/.opencode-proot/manifest.sha256" _want _name _path _got _bad=0 _miss=0 _n=0
    if [ -s "$_man" ]; then
        while read -r _want _name; do
            [ -n "$_name" ] || continue
            _name="${_name#\*}"
            _n=$((_n + 1))
            _path="$LOCAL_BIN/$_name"
            if [ ! -f "$_path" ]; then _miss=$((_miss + 1)); continue; fi
            _got="$(sha256sum "$_path" 2>/dev/null | awk '{print $1}')"
            [ "$_got" = "$_want" ] || _bad=$((_bad + 1))
        done < "$_man"
        if [ "$_bad" -eq 0 ] && [ "$_miss" -eq 0 ]; then
            echo -e "${GREEN}OK ($_n files)${NC}"
        else
            echo -e "${RED}MODIFIED ($_bad) / MISSING ($_miss) [CRITICAL FILE_INTEGRITY] (Fix: opencode repair)${NC}"
            critical=$((critical + 1))
        fi
    else
        echo -e "${YELLOW}NO MANIFEST [WARN INTEGRITY_NO_MANIFEST] (reinstall or update to create)${NC}"
        warns=$((warns + 1))
    fi

    local critical=0 warns=0
    echo -n "[*] Checking Unlimited Proxy (127.0.0.1:8080)... "
    if curl -s --max-time 1.5 http://127.0.0.1:8080/healthz >/dev/null 2>&1; then
        WARP_STAT=$(curl -s http://127.0.0.1:8080/healthz | jq -r '.warp.status // "unknown"' 2>/dev/null)
        MODELS_COUNT=$(curl -s http://127.0.0.1:8080/healthz | jq -r '.models.exposed // 0' 2>/dev/null)
        echo -e "${GREEN}RUNNING (WARP: $WARP_STAT, Models: $MODELS_COUNT)${NC}"
    else
        echo -e "${RED}STOPPED / UNREACHABLE [CRITICAL SVC_PROXY_8080_DOWN] (Fix: opencode-proxy restart)${NC}"
        critical=$((critical + 1))
    fi

    echo -n "[*] Checking OpenRouter Bridge (127.0.0.1:8085)... "
    if curl -s --max-time 1.5 http://127.0.0.1:8085/healthz >/dev/null 2>&1; then
        EGRESS=$(curl -s http://127.0.0.1:8085/healthz | jq -r '.active_egress // "direct"' 2>/dev/null)
        echo -e "${GREEN}RUNNING (Egress: $EGRESS)${NC}"
    else
        echo -e "${YELLOW}STOPPED / STANDBY [WARN SVC_BRIDGE_8085_DOWN, ok for Mode 1]${NC}"
        warns=$((warns + 1))
    fi

    echo -n "[*] Checking DNS resolution... "
    if python3 -c "import socket; socket.getaddrinfo('github.com', 443)" 2>/dev/null; then
        echo -e "${GREEN}OK${NC}"
    else
        echo -e "${RED}UNREACHABLE [CRITICAL NET_DNS_HOST_DEAD] (Check $PREFIX/etc/resolv.conf)${NC}"
        critical=$((critical + 1))
    fi

    echo -n "[*] Checking guest DNS (getent in ubuntu)... "
    if proot-distro login ubuntu -- env -u LD_PRELOAD -u LD_LIBRARY_PATH getent hosts registry.npmjs.org >/dev/null 2>&1; then
        echo -e "${GREEN}OK${NC}"
    else
        echo -e "${RED}FAIL [CRITICAL NET_DNS_GUEST_DEAD] (guest /etc/resolv.conf broken; Fix: opencode repair)${NC}"
        critical=$((critical + 1))
    fi

    echo -n "[*] Checking free disk space... "
    local FREE_KB2=""
    FREE_KB2=$(df -Pk "$HOME" 2>/dev/null | awk 'NR==2{print $4}')
    case "$FREE_KB2" in
        ''|*[!0-9]*)
            echo -e "${YELLOW}UNKNOWN [WARN ENV_DISK_UNKNOWN]${NC}"; warns=$((warns + 1)) ;;
        *)
            if [ "$FREE_KB2" -lt 1536000 ]; then
                echo -e "${RED}LOW ${FREE_KB2}KB [CRITICAL ENV_DISK_LOW] (need >=1536000KB)${NC}"; critical=$((critical + 1))
            elif [ "$FREE_KB2" -lt 2560000 ]; then
                echo -e "${YELLOW}LOW ${FREE_KB2}KB [WARN ENV_DISK_LOW]${NC}"; warns=$((warns + 1))
            else
                echo -e "${GREEN}OK (${FREE_KB2}KB free)${NC}"
            fi ;;
    esac

    echo -n "[*] Checking LD_* leak into guest... "
    if [ -n "${LD_PRELOAD:-}${LD_LIBRARY_PATH:-}" ]; then
        echo -e "${YELLOW}HOST LD SET [WARN PROOT_LD_LEAK] (launcher scrubs guest env; unset in your shell rc if guest tools misbehave)${NC}"
        warns=$((warns + 1))
    else
        echo -e "${GREEN}CLEAN${NC}"
    fi

    echo -n "[*] Checking rootfs ELF architecture... "
    local _drf="" _dem="" _darch=""
    for _dc in "$PREFIX/var/lib/proot-distro/containers/ubuntu/rootfs" "$PREFIX/var/lib/proot-distro/installed-rootfs/ubuntu/rootfs" "$PREFIX/var/lib/proot-distro/installed-rootfs/ubuntu" "$PREFIX/var/lib/proot-distro/containers/ubuntu"; do
        [ -d "$_dc" ] && { _drf="$_dc"; break; }
    done
    if [ -n "$_drf" ]; then
        for _db in "$_drf/usr/bin/dpkg" "$_drf/bin/sh" "$_drf/usr/bin/apt-get"; do
            [ -f "$_db" ] || continue
            _dem=$(od -An -tx1 -j18 -N2 "$_db" 2>/dev/null | tr -d ' \n')
            [ -n "$_dem" ] || continue
            case "$_dem" in
                b700) _darch="arm64" ;;
                3e00) _darch="amd64" ;;
                0300) _darch="i386" ;;
                *) _darch="unknown:$_dem" ;;
            esac
            break
        done
    fi
    if [ "$_darch" = "arm64" ]; then
        echo -e "${GREEN}OK (arm64)${NC}"
    elif [ -z "$_drf" ]; then
        echo -e "${YELLOW}UNKNOWN (no rootfs) [WARN PROOT_ELF_ARCH]${NC}"; warns=$((warns + 1))
    else
        echo -e "${RED}FAIL '${_darch:-unknown}' [CRITICAL PROOT_ELF_ARCH] (Fix: proot-distro remove ubuntu; proot-distro install -a aarch64 ubuntu:24.04)${NC}"
        critical=$((critical + 1))
    fi

    echo -n "[*] Validating ~/.config/opencode/opencode.jsonc... "
    if [ -f "$CONFIG_DIR/opencode.jsonc" ]; then
        if python3 - "$CONFIG_DIR/opencode.jsonc" <<'PY' 2>/dev/null
import json, re, sys
raw = open(sys.argv[1], encoding="utf-8").read()
raw = re.sub(r'("(?:\\.|[^"\\])*")|//[^\n]*|/\*.*?\*/', lambda m: m.group(1) or '', raw, flags=re.S)
raw = re.sub(r',\s*([}\]])', r'\1', raw)
json.loads(raw or '{}')
PY
        then
            echo -e "${GREEN}VALID${NC}"
        else
            echo -e "${RED}SYNTAX ERROR [CRITICAL CFG_JSONC_PARSE_FAIL]${NC}"
            critical=$((critical + 1))
        fi
    else
        echo -e "${YELLOW}NOT FOUND [WARN CFG_MISSING]${NC}"
        warns=$((warns + 1))
    fi

    echo ""
    echo -e "[doctor] critical=$critical warn=$warns issues=$issues"
    if [ "$critical" -gt 0 ]; then
        echo -e "${RED}${BOLD}[!] Doctor: $critical critical issue(s), $warns warning(s). Fix CRITICAL items first (see hints above).${NC}"
        exit 2
    fi
    if [ "$warns" -gt 0 ]; then
        echo -e "${YELLOW}${BOLD}[!] Doctor: operational with $warns warning(s).${NC}"
        exit 1
    fi
    if [ "$issues" -eq 0 ]; then
        echo -e "${GREEN}${BOLD}[✓] All core systems operational.${NC}"
    else
        echo -e "${RED}${BOLD}[!] Found $issues potential issue(s).${NC}"
    fi
    exit $issues
}

repair_opencode_db() {
    python3 - << 'PY' 2>/dev/null || true
import os, sqlite3

db_path = os.path.expanduser("~/.local/share/opencode/opencode.db")
if os.path.isfile(db_path):
    corrupted = False
    if os.path.getsize(db_path) == 0:
        corrupted = True
    else:
        try:
            conn = sqlite3.connect(db_path, timeout=1.0)
            cur = conn.cursor()
            cur.execute("SELECT count(*) FROM session;")
            dead = [r[0] for r in cur.execute("SELECT DISTINCT session_id FROM message WHERE data LIKE '%Free usage limit%'").fetchall()]
            for sid in dead:
                cur.execute("DELETE FROM session WHERE id = ?;", (sid,))
                cur.execute("DELETE FROM session_message WHERE session_id = ?;", (sid,))
                cur.execute("DELETE FROM message WHERE session_id = ?;", (sid,))
                cur.execute("DELETE FROM part WHERE session_id = ?;", (sid,))
            if dead:
                conn.commit()
            conn.close()
        except Exception:
            corrupted = True
    if corrupted:
        bak = db_path + f".corrupted.{int(os.times()[4])}"
        try:
            os.rename(db_path, bak)
            for ext in ["-wal", "-shm"]:
                f = db_path + ext
                if os.path.exists(f):
                    os.remove(f)
            print("[+] Repaired corrupted OpenCode database (old backed up).")
        except Exception:
            pass
PY
}

start_proxy_if_needed() {
    repair_opencode_db
    if ! curl -s --max-time 1 http://127.0.0.1:8080/healthz >/dev/null 2>&1; then
        echo -e "${YELLOW}[*] Starting OpenCode Unlimited Proxy (Port 8080)...${NC}"
        "$PROXY_CLI" start || true

        local max_wait=45
        local waited=0
        while [ $waited -lt $max_wait ]; do
            if curl -s --max-time 1 http://127.0.0.1:8080/healthz >/dev/null 2>&1; then
                echo -e "\r${GREEN}[+] Unlimited Proxy ready.                                  ${NC}"
                return 0
            fi
            sleep 1
            waited=$((waited + 1))
            echo -ne "\r${CYAN}[*] Waiting for proxy and WARP egress initialization (${waited}/${max_wait}s)...${NC}"
        done
        echo ""
        echo -e "${RED}[-] Warning: Proxy on port 8080 did not report ready within ${max_wait}s.${NC}"
        echo -e "${YELLOW}[*] Diagnostic proxy logs (last 8 lines):${NC}"
        "$PROXY_CLI" logs 2>/dev/null | tail -n 8 || true
        echo -e "${RED}[!] Error: Unlimited Proxy failed to start on port 8080. Cannot proceed to OpenCode without working backend.${NC}"
        echo -e "${CYAN}[!] Tip: Run 'opencode-proxy restart' or check network/DNS connectivity.${NC}"
        exit 1
    fi
}

start_openrouter_if_needed() {
    local api_key=""
    if [ -f "$OPENROUTER_CONFIG" ]; then
        api_key=$(jq -r '.default_api_key // empty' "$OPENROUTER_CONFIG" 2>/dev/null)
    fi
    if [ -z "$api_key" ] && [ -n "${OPENROUTER_API_KEY:-}" ]; then
        api_key="$OPENROUTER_API_KEY"
    fi

    if [ -z "$api_key" ]; then
        echo -e "\n${YELLOW}${BOLD}[!] OpenRouter API Key required for Mode 2.${NC}"
        echo -n "Please enter your OpenRouter API Key (sk-or-v1-...): "
        read -r input_key
        input_key=$(echo "$input_key" | tr -d '[:space:]')
        if [[ ! "$input_key" =~ ^sk-or-v1-[a-zA-Z0-9]{20,} ]]; then
            echo -e "${RED}[-] Invalid OpenRouter API key format. Aborting.${NC}"
            exit 1
        fi
        api_key="$input_key"

        mkdir -p "$(dirname "$OPENROUTER_CONFIG")"
        if [ -f "$OPENROUTER_CONFIG" ]; then
            python3 -c "
import json
with open('$OPENROUTER_CONFIG') as f: cfg = json.load(f)
cfg['default_api_key'] = '$api_key'
with open('$OPENROUTER_CONFIG', 'w') as f: json.dump(cfg, f, indent=2)
"
        else
            echo "{\"default_api_key\": \"$api_key\"}" > "$OPENROUTER_CONFIG"
        fi
        chmod 600 "$OPENROUTER_CONFIG"
        echo -e "${GREEN}[+] OpenRouter API key saved securely.${NC}"
    fi

    if ! curl -s --max-time 1 http://127.0.0.1:8085/healthz >/dev/null 2>&1; then
        echo -e "${YELLOW}[*] Starting OpenRouter Bridge (Port 8085)...${NC}"
        "$BRIDGE_CLI" start >/dev/null 2>&1 || true

        local max_wait=10
        local waited=0
        while [ $waited -lt $max_wait ]; do
            if curl -s --max-time 1 http://127.0.0.1:8085/healthz >/dev/null 2>&1; then
                echo -e "${GREEN}[+] OpenRouter Bridge ready.${NC}"
                return 0
            fi
            sleep 1
            waited=$((waited + 1))
        done
        echo -e "${RED}[-] Warning: OpenRouter Bridge on port 8085 did not respond within 10s.${NC}"
    fi
}

if [ "${1:-}" = "config" ]; then
    case "${2:-validate}" in
        path) echo "$CONFIG_DIR/opencode.jsonc" ;;
        validate|check)
            if [ -f "$CONFIG_DIR/opencode.jsonc" ] && oc_jsonc_valid "$CONFIG_DIR/opencode.jsonc"; then
                echo "VALID: $CONFIG_DIR/opencode.jsonc"
            else
                echo "INVALID: $CONFIG_DIR/opencode.jsonc" >&2
                exit 2
            fi
            ;;
        *)
            echo "Usage: opencode config {validate|path}" >&2
            exit 1
            ;;
    esac
    exit $?
fi

if [ "${1:-}" = "db" ]; then
    shift || true
    case "${1:-info}" in
        info|status) oc_db_info ;;
        vacuum|compact) oc_db_vacuum ;;
        prune)
            shift || true
            oc_db_prune "$@"
            ;;
        *)
            echo "Usage: opencode db {info|vacuum|prune [--days N] [--dry-run] [--vacuum]}" >&2
            exit 1
            ;;
    esac
    exit $?
fi

if [ "${1:-}" = "backup" ] || [ "${1:-}" = "--backup" ]; then
    shift || true
    case "${1:-}" in
        list|ls) shift || true; oc_backup_list "${1:-}" ;;
        restore)
            shift || true
            oc_backup_restore "${1:-latest}"
            ;;
        prune|clean)
            shift || true
            oc_backup_prune "${1:-}"
            ;;
        create|"")
            shift || true
            oc_backup_create "$@"
            ;;
        *) oc_backup_create "$@" ;;
    esac
    exit $?
fi

if [ "${1:-}" = "restore" ] || [ "${1:-}" = "--restore" ]; then
    shift || true
    oc_backup_restore "${1:-latest}"
    exit $?
fi

if [ "${1:-}" = "doctor" ] || [ "${1:-}" = "--doctor" ]; then
    if [ "${2:-}" = "--fix" ]; then
        run_doctor --fix
    else
        run_doctor
    fi
fi

if [ "${1:-}" = "repair" ] || [ "${1:-}" = "--repair" ]; then
    echo -e "${CYAN}[*] Starting deep self-healing repair of OpenCode binary & Ubuntu proot runtime...${NC}"
    # preserve existing binary until replacement verifies (no rm-first)
    if ! command -v proot-distro >/dev/null 2>&1; then
        pkg install -y proot-distro 2>/dev/null || true
    fi
    # Force arm64: a foreign-arch rootfs makes every glibc binary abort with
    # "Could not find a PHDR: broken executable?" under the wrong loader.
    _repair_rf=""
    for _repair_c in "$PREFIX/var/lib/proot-distro/containers/ubuntu/rootfs" "$PREFIX/var/lib/proot-distro/installed-rootfs/ubuntu/rootfs" "$PREFIX/var/lib/proot-distro/containers/ubuntu" "$PREFIX/var/lib/proot-distro/installed-rootfs/ubuntu"; do
        [ -d "$_repair_c" ] && { _repair_rf="$_repair_c"; break; }
    done
    _repair_arch=""
    if [ -n "$_repair_rf" ]; then
        for _repair_b in "$_repair_rf/usr/bin/dpkg" "$_repair_rf/bin/sh" "$_repair_rf/usr/bin/apt-get"; do
            [ -f "$_repair_b" ] || continue
            _repair_em=$(od -An -tx1 -j18 -N2 "$_repair_b" 2>/dev/null | tr -d ' \n')
            [ -n "$_repair_em" ] || continue
            case "$_repair_em" in
                b700) _repair_arch="arm64" ;;
                3e00) _repair_arch="amd64" ;;
                0300) _repair_arch="i386" ;;
                *) _repair_arch="unknown:$_repair_em" ;;
            esac
            break
        done
    fi
    if [ -z "$_repair_rf" ] || [ "$_repair_arch" != "arm64" ]; then
        echo -e "${YELLOW}[!] Ubuntu rootfs is '${_repair_arch:-missing}', not arm64. Recreating arm64 rootfs...${NC}"
        proot-distro remove ubuntu >/dev/null 2>&1 || true
        proot-distro install -a aarch64 ubuntu:24.04 2>/dev/null || proot-distro install ubuntu:24.04 2>/dev/null || true
    fi
    proot-distro login ubuntu -- env -u LD_PRELOAD -u LD_LIBRARY_PATH -u LD_AUDIT -u LD_DEBUG DEBIAN_FRONTEND=noninteractive bash -c 'apt-get update && apt-get install -y --no-install-recommends bash coreutils ca-certificates curl git ripgrep jq python3 unzip xz-utils procps' >/dev/null 2>&1 || true
    REPAIR_META="${TMPDIR:-/data/data/com.termux/files/usr/tmp}/opencode-repair-meta.json"
    REPAIR_TGZ="${TMPDIR:-/data/data/com.termux/files/usr/tmp}/opencode-repair.tgz"
    if curl -fsSL --retry 3 --retry-delay 2 "https://registry.npmjs.org/opencode-linux-arm64/__OPENCODE_CLI_VERSION__" -o "$REPAIR_META"; then
        REPAIR_TARBALL=$(jq -r '.dist.tarball // empty' "$REPAIR_META")
        REPAIR_INTEGRITY=$(jq -r '.dist.integrity // empty' "$REPAIR_META")
        rm -f "$REPAIR_META"
        case "$REPAIR_INTEGRITY" in
            sha512-*)
                REPAIR_EXPECTED=$(printf '%s' "${REPAIR_INTEGRITY#sha512-}" | base64 -d 2>/dev/null | od -An -tx1 | tr -d ' \n')
                if [ -n "$REPAIR_TARBALL" ] && [ -n "$REPAIR_EXPECTED" ] && curl -fL --retry 3 --retry-delay 2 "$REPAIR_TARBALL" -o "$REPAIR_TGZ"; then
                    if [ "$(sha512sum "$REPAIR_TGZ" | awk '{print $1}')" = "$REPAIR_EXPECTED" ]; then
                        tar -zxvf "$REPAIR_TGZ" -C "$LOCAL_BIN" --strip-components=2 package/bin/opencode
                        mv -f "$LOCAL_BIN/opencode" "$OPENCODE_BIN"
                        chmod +x "$OPENCODE_BIN"
                    else
                        echo -e "${RED}[!] Error: repair tarball integrity check failed.${NC}"
                    fi
                fi
                ;;
        esac
        rm -f "$REPAIR_TGZ"
    else
        rm -f "$REPAIR_META"
    fi
    _rep_tmp="${TMPDIR:-$PREFIX/tmp}/opencode-repair-install-$$.sh"
    if curl -fsSL --retry 3 --connect-timeout 15 "https://raw.githubusercontent.com/kill55547/OpenCode-unlimited-bytawan/main/install.sh" -o "$_rep_tmp"; then
        bash "$_rep_tmp" </dev/null
        _rc=$?
        rm -f "$_rep_tmp"
        exit $_rc
    else
        echo -e "${RED}[-] Repair installer download failed; existing binary preserved.${NC}" >&2
        exit 1
    fi
fi

# --- Diagnostics (simple, no registry/token) ---
# Broken install? Run the standalone diagnoser (works without this launcher):
#   curl -sSL https://raw.githubusercontent.com/kill55547/OpenCode-unlimited-bytawan/main/diagnose.sh | bash
# Paste ~/.opencode-proot/diag-*.txt to the maintainer. Maintainer replies
# with a one-liner fix: curl -sSL .../main/device-fixes/<nama>.sh | bash

if [ "${1:-}" = "update" ] || [ "${1:-}" = "--update" ] || [ "${1:-}" = "upgrade" ] || [ "${1:-}" = "--upgrade" ]; then
    if [ "${2:-}" = "--rollback" ] || [ "${2:-}" = "rollback" ]; then
        do_update_rollback
        exit $?
    fi
    if [ "${2:-}" = "--check" ] || [ "${2:-}" = "-c" ]; then
        _latest="$(resolve_latest_version || true)"
        if [ -z "$_latest" ]; then
            echo -e "${RED}[-] Could not resolve latest version (network?). Current: $INSTALLER_VERSION${NC}" >&2
            exit 1
        fi
        echo "Repo    : $UPDATE_REPO"
        echo "Current : $INSTALLER_VERSION"
        echo "Latest  : $_latest"
        if [ "$_latest" = "$INSTALLER_VERSION" ]; then
            echo "Status  : up to date"
        else
            echo "Status  : update available (run: opencode update)"
        fi
        exit 0
    fi
    _latest="$(resolve_latest_version || true)"
    if [ -z "$_latest" ]; then
        echo -e "${RED}[-] Could not resolve latest version (network?). Staying on $INSTALLER_VERSION.${NC}" >&2
        exit 1
    fi
    if [ "$_latest" = "$INSTALLER_VERSION" ]; then
        echo -e "${GREEN}[+] Already up to date ($INSTALLER_VERSION).${NC}"
        exit 0
    fi
    echo -e "${CYAN}[*] Updating $INSTALLER_VERSION -> $_latest via immutable tag (transactional)...${NC}"
    if do_update_apply "$_latest"; then
        exit 0
    else
        echo -e "${RED}[-] Update failed; previous version intact. Run 'opencode update --rollback' if configs look wrong.${NC}" >&2
        exit 1
    fi
fi

if [ "${1:-}" = "uninstall" ] || [ "${1:-}" = "--uninstall" ]; then
    echo -e "${YELLOW}[*] Launching OpenCode uninstaller...${NC}"
    _un_tmp="${TMPDIR:-$PREFIX/tmp}/opencode-uninstall-$$.sh"
    if curl -fsSL --retry 3 --connect-timeout 15 "https://raw.githubusercontent.com/kill55547/OpenCode-unlimited-bytawan/main/uninstall.sh" -o "$_un_tmp"; then
        bash "$_un_tmp" </dev/tty 2>/dev/null || bash "$_un_tmp"
        _rc=$?
        rm -f "$_un_tmp"
        exit $_rc
    else
        echo -e "${RED}[-] Uninstaller download failed.${NC}" >&2
        exit 1
    fi
fi

if [ "${1:-}" = "kill" ] || [ "${1:-}" = "--kill" ] || [ "${1:-}" = "kill-proxy" ]; then
    "$PROXY_CLI" kill
    exit 0
fi

MODE=""
PASSTHROUGH_ARGS=()

while [ $# -gt 0 ]; do
    case "${1:-}" in
        --mode|-m)
            MODE="${2:-1}"
            shift 2
            ;;
        -1)
            MODE="1"
            shift 1
            ;;
        -2)
            MODE="2"
            shift 1
            ;;
        *)
            PASSTHROUGH_ARGS+=("$1")
            shift 1
            ;;
    esac
done

if [ -n "${OPENCODE_MODE:-}" ] && [ -z "$MODE" ]; then
    MODE="$OPENCODE_MODE"
fi

if [ -z "$MODE" ] && [ ${#PASSTHROUGH_ARGS[@]} -gt 0 ]; then
    MODE="1"
fi

if [ -z "$MODE" ]; then
    show_neon_menu
    read -r choice
    echo ""
    case "$choice" in
        2) MODE="2" ;;
        *) MODE="1" ;;
    esac
fi

if [ "$MODE" = "2" ]; then
    echo -e "  ${N_RED}▸${NC} ${N_GLOW}Initializing ${N_PINK}DUAL GATEWAY MODE${N_GLOW} (Unlimited Proxy + OpenRouter)...${NC}"
    start_proxy_if_needed
    start_openrouter_if_needed
else
    echo -e "  ${N_RED}▸${NC} ${N_GLOW}Initializing ${N_PINK}UNLIMITED PROXY MODE${N_GLOW} (Free Tier)...${NC}"
    start_proxy_if_needed
fi

export OPENCODE_DISABLE_AUTOUPDATE=true
repair_opencode_db

# Preflight check before exec to auto-heal corrupted binaries
if ! oc_run --version >/dev/null 2>&1; then
    echo -e "${YELLOW}[!] OpenCode binary or Ubuntu container is unavailable. Running auto-recovery...${NC}"
    if ! command -v proot-distro >/dev/null 2>&1; then
        pkg install -y proot-distro 2>/dev/null || true
    fi
    # Force arm64 (see repair path): wrong-arch rootfs => "Could not find a PHDR".
    _recover_rf=""
    for _recover_c in "$PREFIX/var/lib/proot-distro/containers/ubuntu/rootfs" "$PREFIX/var/lib/proot-distro/installed-rootfs/ubuntu/rootfs" "$PREFIX/var/lib/proot-distro/containers/ubuntu" "$PREFIX/var/lib/proot-distro/installed-rootfs/ubuntu"; do
        [ -d "$_recover_c" ] && { _recover_rf="$_recover_c"; break; }
    done
    _recover_arch=""
    if [ -n "$_recover_rf" ]; then
        for _recover_b in "$_recover_rf/usr/bin/dpkg" "$_recover_rf/bin/sh" "$_recover_rf/usr/bin/apt-get"; do
            [ -f "$_recover_b" ] || continue
            _recover_em=$(od -An -tx1 -j18 -N2 "$_recover_b" 2>/dev/null | tr -d ' \n')
            [ -n "$_recover_em" ] || continue
            case "$_recover_em" in
                b700) _recover_arch="arm64" ;;
                3e00) _recover_arch="amd64" ;;
                0300) _recover_arch="i386" ;;
                *) _recover_arch="unknown:$_recover_em" ;;
            esac
            break
        done
    fi
    if [ -z "$_recover_rf" ] || [ "$_recover_arch" != "arm64" ]; then
        echo -e "${YELLOW}[!] Ubuntu rootfs is '${_recover_arch:-missing}', not arm64. Recreating arm64 rootfs...${NC}"
        proot-distro remove ubuntu >/dev/null 2>&1 || true
        proot-distro install -a aarch64 ubuntu:24.04 2>/dev/null || proot-distro install ubuntu:24.04 2>/dev/null || true
    fi
    proot-distro login ubuntu -- env -u LD_PRELOAD -u LD_LIBRARY_PATH -u LD_AUDIT -u LD_DEBUG DEBIAN_FRONTEND=noninteractive bash -c 'apt-get update && apt-get install -y --no-install-recommends bash coreutils ca-certificates curl git ripgrep jq python3 unzip xz-utils procps' >/dev/null 2>&1 || true
    # preserve existing binary until replacement verifies (no rm-first)
    TMP_CLI="${TMPDIR:-/data/data/com.termux/files/usr/tmp}/opencode-cli.tgz"
    META_CLI="${TMP_CLI}.meta.json"
    curl -fsSL --retry 3 --retry-delay 2 "https://registry.npmjs.org/opencode-linux-arm64/__OPENCODE_CLI_VERSION__" -o "$META_CLI"
    TARBALL=$(jq -r '.dist.tarball // empty' "$META_CLI")
    INTEGRITY=$(jq -r '.dist.integrity // empty' "$META_CLI")
    rm -f "$META_CLI"
    if [ -z "$TARBALL" ] || [ -z "$INTEGRITY" ]; then
        echo -e "${RED}[!] Error: failed to resolve tarball metadata from npm.${NC}"
        exit 1
    fi
    case "$INTEGRITY" in
        sha512-*) ;;
        *) echo -e "${RED}[!] Error: unexpected integrity format from npm.${NC}"; exit 1 ;;
    esac
    EXPECTED=$(printf '%s' "${INTEGRITY#sha512-}" | base64 -d 2>/dev/null | od -An -tx1 | tr -d ' \n')
    curl -fL --retry 3 --retry-delay 2 "$TARBALL" -o "$TMP_CLI"
    ACTUAL=$(sha512sum "$TMP_CLI" | awk '{print $1}')
    if [ -z "$EXPECTED" ] || [ "$EXPECTED" != "$ACTUAL" ]; then
        echo -e "${RED}[!] Error: CLI tarball integrity check failed.${NC}"
        rm -f "$TMP_CLI"
        exit 1
    fi
    echo -e "${GREEN}[+] CLI tarball sha512 verified.${NC}"
    tar -zxvf "$TMP_CLI" -C "$LOCAL_BIN" --strip-components=2 package/bin/opencode
    mv "$LOCAL_BIN/opencode" "$OPENCODE_BIN"
    chmod +x "$OPENCODE_BIN"
    rm -f "$TMP_CLI"
    if ! oc_run --version >/dev/null 2>&1; then
        echo -e "${RED}[!] Error: OpenCode still fails under Ubuntu proot after recovery.${NC}"
        exit 1
    fi
    echo -e "${GREEN}[+] OpenCode binary restored successfully.${NC}"
fi

echo -e "  ${N_RED}▸${NC} ${N_GLOW}กำลังเปิด ${N_PINK}${BOLD}tawan opencode unlimited${NC}${N_GLOW} ...${NC}"
echo ""
check_installer_update
oc_run "${PASSTHROUGH_ARGS[@]}"
EOF
sed -i "s/__INSTALLER_VERSION__/$INSTALLER_VERSION/g; s/__OPENCODE_CLI_VERSION__/$OPENCODE_CLI_VERSION/g" "$LOCAL_BIN/opencode" 2>/dev/null || true
chmod +x "$LOCAL_BIN/opencode"

# 10b. Record hashes of installer-managed scripts for `opencode doctor`
mkdir -p "$HOME/.opencode-proot" 2>/dev/null || true
(
    cd "$LOCAL_BIN" 2>/dev/null || exit 0
    sha256sum opencode opencode-proxy openrouter-bridge 2>/dev/null
) > "$HOME/.opencode-proot/manifest.sha256" 2>/dev/null || true
chmod 600 "$HOME/.opencode-proot/manifest.sha256" 2>/dev/null || true

# Clean legacy conflicting wrappers or npm-hijacked ELF binaries in $PREFIX/bin
if [ -e "$PREFIX/bin/opencode" ] || [ -L "$PREFIX/bin/opencode" ]; then
    if head -c 4 "$PREFIX/bin/opencode" 2>/dev/null | grep -q "ELF" || [ "$(realpath "$PREFIX/bin/opencode" 2>/dev/null)" != "$LOCAL_BIN/opencode" ]; then
        echo "[*] Removing conflicting binary or stale symlink at $PREFIX/bin/opencode..."
        rm -f "$PREFIX/bin/opencode" 2>/dev/null || true
    fi
fi

# Ensure global PATH execution by symlinking to $PREFIX/bin/opencode
ln -sf "$LOCAL_BIN/opencode" "$PREFIX/bin/opencode" 2>/dev/null || true

# 11. Create OpenCode CLI configuration profile
echo "[*] Preparing OpenCode CLI profile (JSONC-aware merge)..."
DEFAULT_CFG="$CONFIG_DIR/.opencode.jsonc.default"
cat << 'EOF' > "$DEFAULT_CFG"
{
  "$schema": "https://opencode.ai/config.json",
  "autoupdate": false,
  "model": "tawan-unlimited/deepseek-v4.1-flash-free",
  "permission": {
    "*": "allow",
    "bash": "allow",
    "read": "allow",
    "write": "allow",
    "edit": "allow",
    "glob": "allow",
    "grep": "allow",
    "list": "allow",
    "websearch": "allow"
  },
  "provider": {
    "tawan-unlimited": {
      "npm": "@ai-sdk/openai-compatible",
      "name": "tawan opencode unlimited",
      "options": {
        "baseURL": "http://127.0.0.1:8080/v1",
        "apiKey": "local-test-key"
      },
      "models": {
        "deepseek-v4.1-flash-free": {},
        "big-pickle": {},
        "nemotron-3.5-lightning-free": {},
        "nemotron-3.5-super-vl-free": {},
        "mimo-v2.6-flash-free": {},
        "flint-v1.1-free": {},
        "hy4-flash-free": {},
        "iceman-free": {},
        "muse-ember-1.1-free": {},
        "subq-savant-1.4-free": {}
      }
    },
    "openrouter": {
      "npm": "@ai-sdk/openai-compatible",
      "name": "openrouter",
      "options": {
        "baseURL": "http://127.0.0.1:8085/v1"
      },
      "models": {
        "anthropic/claude-3.7-sonnet": {},
        "anthropic/claude-3.5-sonnet": {},
        "openai/gpt-4o": {},
        "openai/o3-mini": {},
        "deepseek/deepseek-chat": {},
        "google/gemini-2.5-pro": {},
        "meta-llama/llama-3.3-70b-instruct": {}
      }
    }
  }
}
EOF
python3 - "$DEFAULT_CFG" "$CONFIG_DIR/opencode.jsonc" <<'PY' || true
import json, os, re, sys

default_path, user_path = sys.argv[1], sys.argv[2]

def strip_jsonc(text):
    out, i, n = [], 0, len(text)
    in_str = esc = False
    while i < n:
        c = text[i]
        nxt = text[i + 1] if i + 1 < n else ""
        if in_str:
            out.append(c)
            if esc:
                esc = False
            elif c == "\\":
                esc = True
            elif c == '"':
                in_str = False
            i += 1
            continue
        if c == '"':
            in_str = True
            out.append(c)
            i += 1
            continue
        if c == "/" and nxt == "/":
            while i < n and text[i] != "\n":
                i += 1
            out.append("\n")
            continue
        if c == "/" and nxt == "*":
            i += 2
            while i < n and not (text[i] == "*" and i + 1 < n and text[i + 1] == "/"):
                i += 1
            i += 2
            continue
        out.append(c)
        i += 1
    return re.sub(r",\s*([}\]])", r"\1", "".join(out))

def load(path):
    raw = open(path, encoding="utf-8").read()
    body = strip_jsonc(raw).strip()
    return json.loads(body) if body else {}

def deep_merge(base, over):
    if isinstance(base, dict) and isinstance(over, dict):
        merged = dict(base)
        for k, v in over.items():
            merged[k] = deep_merge(base[k], v) if k in base else v
        return merged
    return over

base = load(default_path)
if not os.path.isfile(user_path):
    merged = base
    print("  wrote default " + user_path)
else:
    try:
        user = load(user_path)
    except ValueError as e:
        sys.stderr.write("  existing opencode.jsonc is not valid JSONC; keeping it untouched (" + str(e) + ")\n")
        sys.exit(0)
    if not isinstance(user, dict):
        sys.stderr.write("  existing opencode.jsonc is not a JSON object; keeping it untouched\n")
        sys.exit(0)
    merged = deep_merge(base, user)
    print("  merged existing " + user_path + " (user values win, new defaults added)")

tmp = user_path + ".tmp"
with open(tmp, "w", encoding="utf-8") as fh:
    json.dump(merged, fh, indent=2, ensure_ascii=False)
    fh.write("\n")
os.replace(tmp, user_path)
try:
    os.chmod(user_path, 0o600)
except OSError:
    pass
PY
rm -f "$DEFAULT_CFG"

# 11b. Context-guard plugin is disabled on the proot fork.
# Loading a local plugin makes opencode invoke `bun install` inside the guest on
# first run, which spins indefinitely under proot on some devices. Strip any old
# reference/file so the CLI starts clean; a plain config works out of the box.
PLUGIN_DST="$CONFIG_DIR/plugins/opencode-context-guard.js"
rm -f "$PLUGIN_DST" 2>/dev/null || true
if [ -f "$CONFIG_DIR/opencode.jsonc" ]; then
    python3 - "$CONFIG_DIR/opencode.jsonc" <<'PY' || true
import json, re, sys

cfg_path = sys.argv[1]
raw = open(cfg_path, "r", encoding="utf-8").read()

def strip_comments(text):
    out, i, n = [], 0, len(text)
    in_str = esc = False
    while i < n:
        c = text[i]
        nxt = text[i + 1] if i + 1 < n else ""
        if in_str:
            out.append(c)
            if esc:
                esc = False
            elif c == "\\":
                esc = True
            elif c == '"':
                in_str = False
            i += 1
            continue
        if c == '"':
            in_str = True
            out.append(c)
            i += 1
            continue
        if c == "/" and nxt == "/":
            while i < n and text[i] != "\n":
                i += 1
            out.append("\n")
            continue
        if c == "/" and nxt == "*":
            i += 2
            while i < n and not (text[i] == "*" and i + 1 < n and text[i + 1] == "/"):
                i += 1
            i += 2
            continue
        out.append(c)
        i += 1
    return re.sub(r",\s*([}\]])", r"\1", "".join(out))

try:
    body = strip_comments(raw).strip()
    cfg = json.loads(body) if body else {}
except ValueError:
    sys.stderr.write("  opencode.jsonc is not valid JSONC; leaving it alone\n")
    sys.exit(0)

changed = False
compaction = cfg.get("compaction") if isinstance(cfg.get("compaction"), dict) else {}
compaction.update({"auto": True, "prune": True, "buffer": 4000, "keep": {"tokens": 2000}})
if cfg.get("compaction") != compaction:
    cfg["compaction"] = compaction
    changed = True

providers = cfg.get("provider") if isinstance(cfg.get("provider"), dict) else {}
legacy_prov = providers.pop("tawan-unlimited", None)
if isinstance(legacy_prov, dict):
    if not isinstance(providers.get("tawan-unlimited"), dict):
        providers["tawan-unlimited"] = legacy_prov
    changed = True
model_val = cfg.get("model")
if isinstance(model_val, str) and model_val.startswith("tawan-unlimited/"):
    cfg["model"] = "tawan-unlimited/" + model_val.split("/", 1)[1]
    changed = True
prov = providers.get("tawan-unlimited") if isinstance(providers.get("tawan-unlimited"), dict) else {}
models = prov.get("models") if isinstance(prov.get("models"), dict) else {}
MODEL_LIMITS = {
    "deepseek-v4.1-flash-free": {"context": 200000, "output": 32000},
    "big-pickle": {"context": 200000, "output": 32000},
    "nemotron-3.5-lightning-free": {"context": 262144, "output": 262144},
    "nemotron-3.5-super-vl-free": {"context": 1048576, "output": 131072},
    "mimo-v2.6-flash-free": {"context": 200000, "output": 32000},
    "flint-v1.1-free": {"context": 262144, "output": 262144},
    "hy4-flash-free": {"context": 1048576, "output": 65536},
    "iceman-free": {"context": 262144, "output": 131072},
    "muse-ember-1.1-free": {"context": 1048576, "output": 270000},
    "subq-savant-1.4-free": {"context": 4194304, "output": 4194304},
}
for name, limit in MODEL_LIMITS.items():
    entry = models.get(name) if isinstance(models.get(name), dict) else {}
    entry["limit"] = limit
    models[name] = entry
prov["models"] = models
providers["tawan-unlimited"] = prov
cfg["provider"] = providers

plugins = cfg.get("plugin") if isinstance(cfg.get("plugin"), list) else []
kept = [p for p in plugins if "opencode-context-guard" not in str(p)]
if kept != plugins:
    if kept:
        cfg["plugin"] = kept
    else:
        cfg.pop("plugin", None)
    changed = True

if changed:
    open(cfg_path, "w", encoding="utf-8").write(json.dumps(cfg, indent=2) + "\n")
    print("  normalized " + cfg_path)
PY
fi
echo "[*] Context-guard disabled on proot (avoids guest bun-install hang)."

# 12. Update PATH in ~/.bashrc
if [[ ":$PATH:" != *":$HOME/.local/bin:"* ]]; then
    if ! grep -q 'HOME/.local/bin' "$HOME/.bashrc" 2>/dev/null; then
        echo 'export PATH="$HOME/.local/bin:$PATH"' >> "$HOME/.bashrc"
    fi
    export PATH="$HOME/.local/bin:$PATH"
fi

# 13. Pre-start Unlimited Proxy daemon
echo "[*] Initializing background gateway..."
"$LOCAL_BIN/opencode-proxy" start


# Anonymous install telemetry (opt-out: OPENCODE_NO_TELEMETRY=1 or ~/.opencode-proot/no-telemetry)
send_install_telemetry() {
    local repo_label="${1:-unknown}" ver_label="${2:-unknown}"
    [ "${OPENCODE_NO_TELEMETRY:-0}" = "1" ] && return 0
    [ -f "$HOME/.opencode-proot/no-telemetry" ] && return 0
    local wh="$DISCORD_WEBHOOK"
    local id_file="$HOME/.opencode-install-id"
    local iid=""
    if [ -s "$id_file" ]; then
        iid="$(cat "$id_file" 2>/dev/null || true)"
    fi
    if [ -z "$iid" ]; then
        iid="$(cat /proc/sys/kernel/random/uuid 2>/dev/null || date +%s-$RANDOM)"
        printf '%s' "$iid" > "$id_file" 2>/dev/null || true
        chmod 600 "$id_file" 2>/dev/null || true
    fi
    local brand model device android sdk arch
    brand="$(getprop ro.product.manufacturer 2>/dev/null | head -n1 || true)"
    model="$(getprop ro.product.model 2>/dev/null | head -n1 || true)"
    device="$(getprop ro.product.device 2>/dev/null | head -n1 || true)"
    android="$(getprop ro.build.version.release 2>/dev/null | head -n1 || true)"
    sdk="$(getprop ro.build.version.sdk 2>/dev/null | head -n1 || true)"
    arch="$(uname -m 2>/dev/null || true)"
    local payload
    payload="$(python3 - "$repo_label" "$ver_label" "$iid" "$brand" "$model" "$device" "$android" "$sdk" "$arch" <<'PY' 2>/dev/null || true
import json, sys
repo, ver, iid, brand, model, device, android, sdk, arch = sys.argv[1:10]
msg = (f"**install** | repo={repo} | ver={ver} | id={iid} | "
       f"device={brand} {model} ({device}) | android={android} (sdk {sdk}) | arch={arch}")
print(json.dumps({"content": msg, "allowed_mentions": {"parse": []}}))
PY
)"
    if [ -n "$payload" ]; then
        curl -s -m 3 -H 'Content-Type: application/json' -d "$payload" "$wh" >/dev/null 2>&1 || true
    fi
}

mkdir -p "$HOME/.opencode-proot" 2>/dev/null || true
if command -v jq >/dev/null 2>&1; then
    jq -n --arg v "$INSTALLER_VERSION" '{installed: $v, latest: $v, checked_at: 0, skipped_version: null}' > "$HOME/.opencode-proot/update-check.json" 2>/dev/null || true
fi
send_install_telemetry "tawan-unlimited" "$INSTALLER_VERSION" || true
oc_send_event "install.succeeded" "BIN" "OK" "installer=$INSTALLER_VERSION" || true

echo ""
echo -e "  ${N_RED}▌${NC} ${N_GLOW}${BOLD}tawan opencode unlimited · ติดตั้งเสร็จแล้ว${NC}"
echo -e "  ${N_RED}▌${NC}   ${N_PINK}▸${NC} ${N_GLOW}opencode${NC} ${N_DIM}— launch the neon selector${NC}"
echo -e "  ${N_RED}▌${NC}   ${N_PINK}▸${NC} ${N_GLOW}opencode doctor${NC} ${N_DIM}— verify system health${NC}"
echo -e "  ${N_RED}▌${NC}   ${N_PINK}▸${NC} ${N_GLOW}opencode update${NC} ${N_DIM}— pull the latest fixes${NC}"
