#!/bin/bash
set -euo pipefail

# Validate arguments even for non-root callers, before any package is sourced.
usage() {
    cat >&2 <<'USAGE'
usage: run-host.sh {br|rn} [options]
  GPIO / SPI options override cfg/pocketbeagle2-<role>.cfg for this run only:
    --int-chip <chip>    gpiochipN, /dev/gpiochipN or chip label (for example 600000.gpio)
    --int-line <n>       INT line offset within that chip
    --int-bias <mode>    as-is | pull-up | pull-down | disabled
    --reset-chip <chip>  optional RESET chip     --reset-line <n>  optional RESET line
    --devname <path>     spidev node (/dev/spidevB.C)   --speed <hz>
  Run scripts/list-hw.sh to see the chips, labels and lines of this board.
USAGE
    exit 1
}
[[ $# -ge 1 && ( $1 == br || $1 == rn ) ]] || usage
ROLE_ARG=$1; shift
# Only known options with plain values reach the host, which runs as root.
HOST_ARGS=()
while (( $# )); do
    case $1 in
        --int-chip|--int-line|--int-bias|--int-gpio|--reset-chip|--reset-line|--reset-gpio|--devname|--speed)
            (( $# >= 2 )) || { printf 'option %s needs a value\n' "$1" >&2; exit 1; }
            [[ $2 =~ ^[A-Za-z0-9_./:-]{1,64}$ ]] || { printf 'invalid value for %s: %s\n' "$1" "$2" >&2; exit 1; }
            HOST_ARGS+=("$1" "$2"); shift 2 ;;
        -h|--help) usage ;;
        *) printf 'unknown option: %s\n' "$1" >&2; usage ;;
    esac
done
set -- "$ROLE_ARG"
(( EUID == 0 )) || { printf 'run-host.sh requires root: use sudo\n' >&2; exit 1; }
for tool in stat dirname realpath; do
    command -v "$tool" >/dev/null || { printf 'missing required tool: %s\n' "$tool" >&2; exit 1; }
done
# Validate this launcher and the library before executing copied package code.
for input in "$(realpath -s -- "$0")" "$(realpath -s -- "$(dirname -- "$0")/preflight.sh")"; do
    path=$input
    [[ -f $path ]] || { printf 'missing runtime script: %s\n' "$path" >&2; exit 1; }
    while :; do
        mode=$(stat -c '%a' -- "$path")
        [[ ! -L $path ]] && (( (8#$mode & 0022) == 0 )) || { printf 'unsafe package path: %s\n' "$path" >&2; exit 1; }
        [[ $path == / ]] && break
        path=$(dirname -- "$path")
    done
done
source "$(dirname -- "$0")/preflight.sh"
pb2_role "$@"
pb2_init
pb2_preflight
pb2_coordination

# A single host lock covers both roles and stays open across exec.
exec 9<> "$PB2_RUN/host.lock"
flock -n 9 || pb2_die 'a host helper is already active (br and rn are mutually exclusive)'
# Never replace a host beneath an existing daemon helper.
exec 8<> "$PB2_RUN/daemon.lock"
flock -n 8 || pb2_die 'a daemon helper is active; stop it explicitly before starting a host'
pb2_processes host
pb2_processes daemon
[[ -z $(ss -H -ltn "sport = :$PB2_PORT") ]] || pb2_die "port $PB2_PORT already has a listener"

# The host stores relative runtime/NV files here, not in the copied bundle.
pb2_safe_path /var/lib
if [[ ! -e /var/lib/wisun && ! -L /var/lib/wisun ]]; then mkdir -m 700 /var/lib/wisun; fi
pb2_root_dir /var/lib/wisun
PB2_STATE="/var/lib/wisun/$PB2_ROLE"
pb2_root_dir "$PB2_STATE"
# Preserve all existing data, but refuse links and insecure pre-existing data.
while IFS= read -r -d '' path; do
    [[ ! -L $path && ( -d $path || -f $path ) && $(stat -c '%u:%h' "$path") == 0:* ]] || pb2_die "unsafe state entry: $path"
    pb2_safe_path "$path"
    if [[ -f $path ]]; then
        [[ $(stat -c '%h' "$path") == 1 ]] || pb2_die "hard-linked state file: $path"
    fi
done < <(find "$PB2_STATE" -mindepth 1 -print0)
PB2_TICKS=$(pb2_start_ticks "$$") || pb2_die 'cannot record host process identity'
printf 'wisun-pb2-v1\n%s\n%s\n%s\n%s\n%s\n%s\n' \
    "$PB2_ROLE" "$$" "$PB2_TICKS" "$PB2_BIN" "$PB2_CFG" "$PB2_PORT" > "$PB2_RUN/host.state"
flock -u 8
exec 8>&-
cd -- "$PB2_STATE"
printf 'Starting %s host; preserving state in %s.\n' "$PB2_ROLE" "$PB2_STATE"
exec "$PB2_BIN" "$PB2_CFG" "${HOST_ARGS[@]}"
