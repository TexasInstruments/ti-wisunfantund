#!/bin/bash
# Checks the RCP RESET_N wire from P9_23 without the host: shows the pad, pulses RESET_N and reads INT.
# A running RCP drives INT high when it is idle, so INT must be 1 after the pulse. No host may be running.
# Needs libgpiod-tools (gpioget, gpioset). Change nothing else: the line goes back to an input at the end.
#
#   sudo scripts/check-reset.sh [reset_line] [int_line]     (defaults: GPIO1 line 17 = P9_23, line 28 = P9_12)
set -euo pipefail
(( EUID == 0 )) || { printf 'Run with sudo.\n' >&2; exit 1; }
for tool in gpioget gpioset gpiodetect; do
    command -v "$tool" >/dev/null || { printf 'missing %s: sudo apt install gpiod\n' "$tool" >&2; exit 1; }
done
reset_line=${1:-17}
int_line=${2:-28}
[[ $reset_line =~ ^[0-9]+$ && $int_line =~ ^[0-9]+$ ]] || { printf 'lines must be numbers\n' >&2; exit 1; }
pgrep -f wisun-rcp-host >/dev/null && { printf 'a host is running: stop it first\n' >&2; exit 1; }
# GPIO1 (4804c000.gpio) is gpiochipN by address, or by the label gpio-32-63 on kernels that name it so
chip=
for dev in /sys/bus/gpio/devices/gpiochip*; do
    [[ $(realpath -- "$dev") == */4804c000.gpio/* ]] && chip=$(basename -- "$dev")
done
[[ -n $chip ]] || chip=$(gpiodetect | awk '/gpio-32-63|4804c000/ {print $1; exit}')
[[ -n $chip ]] || { chip=gpiochip1; printf 'GPIO1 chip not found, assuming gpiochip1\n'; }
printf 'GPIO1 is %s. RESET_N = line %s, INT = line %s\n\n' "$chip" "$reset_line" "$int_line"
pad=/sys/kernel/debug/pinctrl/44e10800.pinmux-pinctrl-single/pins
if [[ -r $pad ]]; then
    printf 'Pad registers (mode 7 = GPIO; bit 3 clear = pull on; bit 4 = pull-up, clear = pull-down):\n'
    grep -E "^pin (17|28) " "$pad" || true
fi
printf '\nINT before the pulse: %s   (1 = idle RCP, 0 = RCP not running or INT held low)\n' "$(gpioget "$chip" "$int_line")"
printf 'Pulsing RESET_N low for 10 ms, then holding it high for 3 s ...\n'
gpioset --mode=time --usec=10000 "$chip" "$reset_line=0"
gpioset --mode=time --sec=3 "$chip" "$reset_line=1" &
holder=$!
sleep 0.2; printf '  INT 0.2 s after release: %s\n' "$(gpioget "$chip" "$int_line")"
sleep 0.6; printf '  INT 0.8 s after release: %s\n' "$(gpioget "$chip" "$int_line")"
sleep 1.0; printf '  INT 1.8 s after release: %s\n' "$(gpioget "$chip" "$int_line")"
wait "$holder" || true
cat <<'TXT'

Reading the result:
  INT 1 after the pulse   the RCP runs: the wire and the pulse work. If the host still sees zeros, send the host log.
  INT 0 all the time      the RCP is not running. Measure P9_23 and the RCP RESET_N pad with a multimeter during
                          the 3 s hold (both must read about 3.3 V). If P9_23 reads 3.3 V but RESET_N does not,
                          the wire goes to another pin. If both read 3.3 V, remove the P9_23 wire and run once
                          with --reset-chip none: if the RCP then answers, the wire loads or resets the board.
TXT
