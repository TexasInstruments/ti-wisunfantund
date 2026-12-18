#!/bin/bash
# Compiles the bundled spidev overlay on the board and shows how to enable it.
# Needs "cpp" (package gcc/cpp) and "dtc" (package device-tree-compiler) on the PocketBeagle 2.
# If the board has no compiler, build the .dtbo on the PC instead (POCKETBEAGLE2.md, section 2.2).
# Nothing is changed in /boot unless you pass --install. Boot configuration is never edited here.
set -euo pipefail
here=$(realpath -- "$(dirname -- "$0")")
src="$here/../overlays/k3-am62-pocketbeagle2-wisun-rcp-spi2.dtso"
name=k3-am62-pocketbeagle2-wisun-rcp-spi2
# A private directory per run: a fixed /tmp name left by a normal user cannot be overwritten by
# root (fs.protected_regular), which broke running the script first plain, then with sudo.
workdir=$(mktemp -d)
trap 'rm -rf "$workdir"' EXIT
out=$workdir/$name.dtbo
install=false
[[ ${1:-} == --install ]] && install=true
for tool in cpp dtc; do
    command -v "$tool" >/dev/null || { printf 'missing %s: sudo apt install device-tree-compiler cpp\n' "$tool" >&2; exit 1; }
done
[[ -f $src ]] || { printf 'overlay source not found: %s\n' "$src" >&2; exit 1; }
cpp -nostdinc -undef -x assembler-with-cpp "$src" | dtc -@ -I dts -O dtb -o "$out" -
printf 'Built %s bytes, compiles cleanly\n' "$(stat -c %s "$out")"
$install || { printf 'Not installed. Re-run with --install (as root) to copy it to /boot/firmware/overlays/.\n'; exit 0; }
(( EUID == 0 )) || { printf 'Run with sudo to install.\n' >&2; exit 1; }
dest=/boot/firmware/overlays
[[ -d $dest ]] || { printf '%s does not exist: copy %s to your overlay directory by hand (POCKETBEAGLE2.md section 2, step 2.4).\n' "$dest" "$out" >&2; exit 1; }
install -m 0644 "$out" "$dest/$name.dtbo"
printf 'Installed %s/%s.dtbo\n' "$dest" "$name"
printf 'Now enable it (POCKETBEAGLE2.md section 2, step 2.4), then reboot.\n'
