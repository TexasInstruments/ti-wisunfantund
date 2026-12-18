#!/bin/bash
set -euo pipefail

[[ $# == 1 && ( $1 == br || $1 == rn ) ]] || { printf 'usage: run-wfantund.sh {br|rn}\n' >&2; exit 1; }
(( EUID == 0 )) || { printf 'run-wfantund.sh requires an operator-controlled root shell\n' >&2; exit 1; }
for tool in stat dirname realpath; do
    command -v "$tool" >/dev/null || { printf 'missing required tool: %s\n' "$tool" >&2; exit 1; }
done
# Check the launcher and source library before executing copied package code.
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
exec 8<> "$PB2_RUN/daemon.lock"
flock -n 8 || pb2_die 'a daemon helper is already active'
pb2_processes daemon

pb2_selected_host() {
    local ticks owner
    # An unlocked lock means stale metadata, not a running helper.
    exec 7<> "$PB2_RUN/host.lock"
    if flock -n 7; then pb2_die 'no active host helper; start the selected run-host.sh first'; fi
    exec 7>&-
    pb2_root_file "$PB2_RUN/host.state"
    mapfile -t host < "$PB2_RUN/host.state"
    [[ ${#host[@]} == 7 && ${host[0]} == wisun-pb2-v1 && ${host[1]} == "$PB2_ROLE" && \
       ${host[2]} =~ ^[1-9][0-9]*$ && ${host[3]} =~ ^[0-9]+$ && ${host[4]} == "$PB2_BIN" && \
       ${host[5]} == "$PB2_CFG" && ${host[6]} == "$PB2_PORT" ]] || pb2_die 'host metadata does not match selected role/bundle'
    PB2_PID=${host[2]}
    [[ -d /proc/$PB2_PID && $(stat -c '%u' "/proc/$PB2_PID") == 0 ]] || pb2_die 'recorded root host is no longer active'
    ticks=$(pb2_start_ticks "$PB2_PID") || pb2_die 'cannot verify host lifetime'
    [[ $ticks == "${host[3]}" ]] || pb2_die 'recorded host PID has been reused'
    # The helper execs the host with FD9, preserving this exact exclusive lock.
    owner=$(stat -Lc '%d:%i' "/proc/$PB2_PID/fd/9" 2>/dev/null) || pb2_die 'host did not retain FD9 lock'
    [[ $owner == "$(stat -c '%d:%i' "$PB2_RUN/host.lock")" ]] || pb2_die 'host lock inode mismatch'
    grep -Eq 'lock:.*FLOCK[[:space:]]+ADVISORY[[:space:]]+WRITE' "/proc/$PB2_PID/fdinfo/9" || pb2_die 'selected host does not own exclusive flock'
}

# ss only observes listeners: do not consume the host's single NCP connection.
# A listener is transport availability, not proof that the MAC/RCP is ready.
deadline=$((SECONDS + 30))
while :; do
    pb2_selected_host
    exe=$(readlink -- "/proc/$PB2_PID/exe" 2>/dev/null) || pb2_die 'host exited'
    listeners=$(ss -H -ltnp "sport = :$PB2_PORT") || pb2_die 'ss listener inspection failed'
    if [[ -n $listeners ]]; then
        [[ $exe == "$PB2_BIN" ]] || pb2_die 'listener appeared before expected host executable'
        [[ $listeners != *$'\n'* ]] || pb2_die "multiple listeners on port $PB2_PORT"
        [[ $listeners =~ pid=([0-9]+), ]] || pb2_die 'ss did not expose listener PID (root /proc access required)'
        [[ ${BASH_REMATCH[1]} == "$PB2_PID" ]] || pb2_die "port $PB2_PORT belongs to another process"
        [[ ${listeners#*pid=} != *pid=* ]] || pb2_die 'listener shared by multiple processes'
        # Host creates AF_INET6: accept wildcard or explicit IPv6 loopback.
        [[ $listeners =~ [[:space:]](\[::\]|\[::1\]|\*):$PB2_PORT[[:space:]] ]] || pb2_die 'selected listener does not expose IPv6 loopback'
        break
    fi
    (( SECONDS < deadline )) || pb2_die "host did not listen on port $PB2_PORT within 30 seconds"
    sleep 1
done
pb2_selected_host
[[ $(readlink -- "/proc/$PB2_PID/exe") == "$PB2_BIN" ]] || pb2_die 'expected host exited before daemon launch'
printf 'Host PID %s owns port %s; this is not a MAC-ready assertion.\n' "$PB2_PID" "$PB2_PORT"
[[ -s $PB2_ROOT/cfg/wpantund.conf ]] || pb2_die 'Missing package daemon config'
args=(-c "$PB2_ROOT/cfg/wpantund.conf" -o Config:NCP:DriverName spinel -o Config:NCP:SocketPath "tcp:[::1]:$PB2_PORT" -o Config:TUN:InterfaceName wfan0)
# Address selection remains in the operator's approved installed configuration.
export DBUS_SYSTEM_BUS_ADDRESS=unix:path=/run/dbus/system_bus_socket
exec "$PB2_ROOT/sbin/wfantund" "${args[@]}"
