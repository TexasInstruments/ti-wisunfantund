#!/bin/bash
# Read-only PocketBeagle 2 checks. This file also supplies functions to the launchers.
set -euo pipefail

pb2_die() { printf 'pocketbeagle2-runtime: %s\n' "$*" >&2; exit 1; }
pb2_role() {
    [[ $# -ge 1 && ( $1 == br || $1 == rn ) ]] || pb2_die "usage: ${0##*/} {br|rn} [--int-chip C --int-line N ...]"
    PB2_ROLE=$1
    PB2_PORT=4902
    [[ $PB2_ROLE == br ]] || PB2_PORT=4903
}
pb2_tools() {
    local tool
    for tool in "$@"; do
        command -v "$tool" >/dev/null || pb2_die "missing target-image tool: $tool (provision separately)"
    done
}
pb2_init() {
    pb2_tools realpath dirname stat python3 sha256sum readelf uname getconf grep ip ss flock readlink find mkdir chmod sleep
    PB2_ROOT=$(realpath -- "$(dirname -- "${BASH_SOURCE[0]}")/..")
    PB2_BIN="$PB2_ROOT/bin/wisun-rcp-host-$PB2_ROLE"
    PB2_CFG="$PB2_ROOT/cfg/pocketbeagle2-$PB2_ROLE.cfg"
    PB2_RUN=/run/wisun-pocketbeagle2
}
# Bundle ownership need not be root: the operator explicitly trusts its owner.
# Every ancestor must nonetheless resist group/other modification when root runs.
pb2_safe_path() {
    local path=$1 mode
    [[ $path == /* ]] || path="$PWD/$path"
    [[ ! -L $path ]] || pb2_die "refuse symlink: $path"
    [[ -e $path ]] || pb2_die "missing path: $path"
    while :; do
        [[ ! -L $path ]] || pb2_die "refuse symlink ancestor: $path"
        mode=$(stat -c '%a' -- "$path")
        (( (8#$mode & 0022) == 0 )) || pb2_die "group/world-writable path: $path; stage a protected bundle"
        [[ $path == / ]] && break
        path=$(dirname -- "$path")
    done
}
pb2_bundle() {
    local line name digest required
    local -A covered=()
    [[ -f $PB2_ROOT/SHA256SUMS && -f $PB2_ROOT/BUILD_INFO.json ]] || pb2_die 'bundle requires SHA256SUMS and BUILD_INFO.json'
    [[ -f $PB2_BIN && -x $PB2_BIN && -f $PB2_CFG ]] || pb2_die "missing executable or config for $PB2_ROLE"
    # Reject checksum paths which escape the bundle or request GNU escaping.
    while IFS= read -r line || [[ -n $line ]]; do
        [[ $line =~ ^([[:xdigit:]]{64})\ [\ \*](.+)$ ]] || pb2_die 'invalid SHA256SUMS line'
        digest=${BASH_REMATCH[1]}; name=${BASH_REMATCH[2]}
        [[ $name != /* && $name != *\\* && $name != ../* && $name != */../* && $name != */.. && $name != . && $name != .. ]] || pb2_die "unsafe checksum path: $name"
        [[ -f $PB2_ROOT/$name ]] || pb2_die "missing checksum input: $name"
        covered[${name#./}]=1
        if (( EUID == 0 )); then pb2_safe_path "$PB2_ROOT/$name"; fi
    done < "$PB2_ROOT/SHA256SUMS"
    for required in "bin/wisun-rcp-host-$PB2_ROLE" "cfg/pocketbeagle2-$PB2_ROLE.cfg" BUILD_INFO.json \
        scripts/preflight.sh scripts/run-host.sh scripts/run-wfantund.sh scripts/install-system-files.sh \
        sbin/wfantund bin/wfanctl cfg/wpantund.conf system/wpantund-dbus.conf; do
        [[ ${covered[$required]:-} == 1 ]] || pb2_die "SHA256SUMS must cover $required"
    done
    if (( EUID == 0 )); then
        pb2_safe_path "$PB2_ROOT/SHA256SUMS"
        pb2_safe_path "$PB2_BIN"
        pb2_safe_path "$PB2_CFG"
        pb2_safe_path "${BASH_SOURCE[0]}"
        pb2_safe_path "$0"
    fi
    (cd -- "$PB2_ROOT" && sha256sum --check --strict SHA256SUMS) || pb2_die 'bundle checksum failure'
    python3 -I -c 'import json,sys; x=json.load(open(sys.argv[1])); assert isinstance(x,dict), "metadata must be a JSON object"' \
        "$PB2_ROOT/BUILD_INFO.json" || pb2_die 'invalid BUILD_INFO.json'
}
pb2_config() {
    local values
    values=$(python3 -I - "$PB2_CFG" "$PB2_PORT" <<'PY'
import configparser, re, sys
c = configparser.ConfigParser(interpolation=None, inline_comment_prefixes=(";", "#"))
try:
    with open(sys.argv[1]) as f:
        c.read_file(f)
    assert c.get("spi-cfg", "backend").strip() == "spidev", "SPI backend must be spidev"
    device = c.get("spi-cfg", "devname").strip()
    assert re.fullmatch(r"/dev/spidev[0-9]+\.[0-9]+", device), "invalid spidev path"
    has_chip = c.has_option("spi-cfg", "int-chip") and c.has_option("spi-cfg", "int-line")
    assert has_chip or c.has_option("spi-cfg", "int-gpio"), "set int-chip + int-line in [spi-cfg]"
    assert c.getint("ncp-cfg", "port") == int(sys.argv[2]), "wrong fixed role port"
    print(device)
except Exception as e:
    print("config: " + str(e), file=sys.stderr)
    sys.exit(1)
PY
    ) || pb2_die "invalid $PB2_CFG"
    PB2_SPI=$values
    [[ -c $PB2_SPI ]] || pb2_die "SPI device unavailable: $PB2_SPI (board provisioning required)"
}
pb2_target() {
    local header program deps
    [[ $(uname -m) == aarch64 && $(getconf LONG_BIT) == 64 ]] || pb2_die 'requires aarch64 with 64-bit userspace (PocketBeagle 2)'
    header=$(LC_ALL=C readelf -h "$PB2_BIN") || pb2_die 'cannot read host ELF'
    grep -Eq 'Class:[[:space:]]+ELF64' <<< "$header" || pb2_die 'host is not ELF64'
    grep -Eq 'Machine:[[:space:]]+AArch64' <<< "$header" || pb2_die 'host is not AArch64'
    program=$(LC_ALL=C readelf -l "$PB2_BIN") || pb2_die 'cannot inspect program interpreter'
    ! grep -q INTERP <<< "$program" || pb2_die 'expected static binary without dynamic loader'
    deps=$(LC_ALL=C readelf -d "$PB2_BIN") || pb2_die 'cannot inspect static dependency table'
    ! grep -Eq '\((NEEDED|RPATH|RUNPATH)\)' <<< "$deps" || pb2_die 'unexpected shared-library dependency'
    python3 -I - "$(uname -r)" <<'PY'
import re, sys
match = re.match(r'(\d+)\.(\d+)', sys.argv[1])
if not match or tuple(map(int, match.groups())) < (5, 10):
    raise SystemExit('Kernel below 5.10: GPIO character device v2 (libgpiod 2.x) is not available')
PY
}
pb2_services() {
    compgen -G '/dev/gpiochip*' >/dev/null || pb2_die 'no /dev/gpiochipN: GPIO character device unavailable'
    [[ -r /proc/sys/net/ipv6/conf/lo/disable_ipv6 ]] || pb2_die 'IPv6 loopback support unavailable'
    [[ $(< /proc/sys/net/ipv6/conf/lo/disable_ipv6) == 0 ]] || pb2_die 'IPv6 disabled on lo'
    ip -6 addr show dev lo | grep -Eq 'inet6 ::1/128' || pb2_die 'IPv6 ::1 missing on lo'
    [[ -c /dev/net/tun ]] || pb2_die '/dev/net/tun unavailable'
    [[ -S /run/dbus/system_bus_socket ]] || pb2_die 'system D-Bus socket unavailable'
    pb2_tools dbus-send
    dbus-send --system --type=method_call --print-reply --reply-timeout=3000 \
        --dest=org.freedesktop.DBus /org/freedesktop/DBus org.freedesktop.DBus.ListNames >/dev/null \
        || pb2_die 'cannot contact system D-Bus'
    local tool
    for tool in "$PB2_ROOT/sbin/wfantund" "$PB2_ROOT/bin/wfanctl"; do
        [[ -f $tool && -x $tool ]] || pb2_die "missing installed native tool: $tool"
        if (( EUID == 0 )); then pb2_safe_path "$tool"; fi
    done
}
pb2_preflight() {
    pb2_bundle; pb2_config; pb2_target; pb2_services
    local host_bin=$PB2_BIN item
    for item in "$PB2_ROOT/sbin/wfantund" "$PB2_ROOT/bin/wfanctl"; do
        PB2_BIN=$item; pb2_target
    done
    PB2_BIN=$host_bin
    [[ -f /etc/dbus-1/system.d/wpantund.conf ]] || pb2_die 'Install the bundle system D-Bus policy first'
    cmp -s "$PB2_ROOT/system/wpantund-dbus.conf" /etc/dbus-1/system.d/wpantund.conf || pb2_die 'Installed D-Bus policy differs; review/install bundle policy'
}

# Shared root coordination. Do not unlink locks: waiters must retain one inode.
pb2_root_dir() {
    local path=$1 mode
    if [[ ! -e $path && ! -L $path ]]; then mkdir -m 700 -- "$path" || pb2_die "cannot create $path"; fi
    [[ -d $path && ! -L $path && $(stat -c '%u' "$path") == 0 ]] || pb2_die "unsafe root directory: $path"
    pb2_safe_path "$path"
    mode=$(stat -c '%a' "$path")
    [[ $mode == 700 ]] || pb2_die "private directory must have mode 700: $path"
}
pb2_root_file() {
    local path=$1
    if [[ ! -e $path && ! -L $path ]]; then (set -o noclobber; : > "$path") || pb2_die "cannot create $path"; fi
    [[ -f $path && ! -L $path && $(stat -c '%u:%a:%h' "$path") == 0:600:1 ]] || pb2_die "unsafe root file: $path"
}
pb2_coordination() {
    umask 077
    pb2_safe_path /run
    pb2_root_dir "$PB2_RUN"
    pb2_root_file "$PB2_RUN/host.lock"
    pb2_root_file "$PB2_RUN/daemon.lock"
    pb2_root_file "$PB2_RUN/host.state"
}
pb2_processes() {
    local kind=$1 entry exe base
    for entry in /proc/[0-9]*/exe; do
        exe=$(readlink -- "$entry" 2>/dev/null) || continue
        base=${exe##*/}; base=${base% (deleted)}
        if [[ $kind == host && ( $base == wisun-rcp-host-br || $base == wisun-rcp-host-rn ) ]] || \
           [[ $kind == daemon && $base == wfantund ]]; then
            pb2_die "existing $kind process at ${entry%/exe}; stop it explicitly before launch"
        fi
    done
}
pb2_start_ticks() {
    python3 -I -c 'import sys; s=open("/proc/"+sys.argv[1]+"/stat").read(); print(s[s.rfind(")")+2:].split()[19])' "$1"
}
if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    pb2_role "$@"
    pb2_init
    pb2_preflight
    printf 'Preflight passed for %s (port %s); hardware/MAC readiness is not established.\n' "$PB2_ROLE" "$PB2_PORT"
fi
