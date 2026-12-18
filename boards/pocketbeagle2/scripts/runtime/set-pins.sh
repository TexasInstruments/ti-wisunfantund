#!/bin/bash
# Permanently changes the GPIO / SPI choice in cfg/pocketbeagle2-<role>.cfg and refreshes SHA256SUMS.
# For a one-off try use the options of run-host.sh instead; they change no file.
#
#   sudo scripts/set-pins.sh {br|rn} [--int-chip C] [--int-line N] [--int-bias B]
#                                    [--reset-chip C --reset-line N] [--devname /dev/spidevB.C] [--speed HZ]
set -euo pipefail
usage() { sed -n '2,7p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 1; }
(( EUID == 0 )) || { printf 'Run with sudo.\n' >&2; exit 1; }
[[ $# -ge 2 && ( $1 == br || $1 == rn ) ]] || usage
role=$1; shift
root=$(realpath -- "$(dirname -- "$0")/..")
cfg="$root/cfg/pocketbeagle2-$role.cfg"
[[ -f $cfg && ! -L $cfg && -f $root/SHA256SUMS ]] || { printf 'not a PocketBeagle 2 runtime folder: %s\n' "$root" >&2; exit 1; }
declare -A updates=()
while (( $# )); do
    case $1 in
        --int-chip|--int-line|--int-bias|--reset-chip|--reset-line|--devname|--speed)
            (( $# >= 2 )) || { printf 'option %s needs a value\n' "$1" >&2; exit 1; }
            [[ $2 =~ ^[A-Za-z0-9_./:-]{1,64}$ ]] || { printf 'invalid value for %s: %s\n' "$1" "$2" >&2; exit 1; }
            key=${1#--}; [[ $key == devname ]] || true
            updates[$key]=$2; shift 2 ;;
        *) printf 'unknown option: %s\n' "$1" >&2; usage ;;
    esac
done
(( ${#updates[@]} )) || usage
tmp=$(mktemp); trap 'rm -f "$tmp"' EXIT
pairs=()
for key in "${!updates[@]}"; do pairs+=("$key=${updates[$key]}"); done
python3 -I - "$cfg" "$tmp" "${pairs[@]}" <<'PY'
import re, sys
src, dst = sys.argv[1:3]
updates = dict(item.split("=", 1) for item in sys.argv[3:])
lines = open(src).read().split("\n")
in_spi = False
seen = set()
out = []
for line in lines:
    stripped = line.strip()
    if stripped.startswith("["):
        if in_spi:  # leaving [spi-cfg]: add keys that were not present
            while out and out[-1].strip() == "":
                out.pop()
            for k, v in updates.items():
                if k not in seen:
                    out.append(f"{k} = {v}")
                    seen.add(k)
            out.append("")
        in_spi = stripped == "[spi-cfg]"
    m = re.match(r"^#?\s*([a-z-]+)\s*=", stripped)
    if in_spi and m and m.group(1) in updates and m.group(1) not in seen:
        out.append(f"{m.group(1)} = {updates[m.group(1)]}")
        seen.add(m.group(1))
        continue
    out.append(line)
if in_spi:  # [spi-cfg] was the last section
    for k, v in updates.items():
        if k not in seen:
            out.append(f"{k} = {v}")
            seen.add(k)
missing = set(updates) - seen
if missing:
    sys.exit("could not apply: " + ", ".join(sorted(missing)))
open(dst, "w").write("\n".join(out))
PY
cmp -s "$cfg" "$tmp" && { printf 'No change: the cfg already has these values.\n'; exit 0; }
printf 'Changes to %s:\n' "$cfg"
diff -u "$cfg" "$tmp" || true
install -m 0644 "$tmp" "$cfg"
(cd "$root" && find . -type f ! -name SHA256SUMS -printf '%P\n' | sort | xargs sha256sum > SHA256SUMS)
chmod 0644 "$root/SHA256SUMS"
printf 'Updated SHA256SUMS. Run scripts/preflight.sh %s to verify.\n' "$role"
