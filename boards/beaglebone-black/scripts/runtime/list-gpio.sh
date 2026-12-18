#!/bin/bash
# Shows which /dev/gpiochipN is which AM335x GPIO bank, and where P9_12 (the RCP INT line) is.
# No host may be running. Needs no root for the chip table; gpioinfo needs libgpiod-tools.
set -euo pipefail
printf '%-12s %-16s %s\n' CHIP "SYSFS BANK ADDRESS" "BANK (global GPIO range)"
for dev in /sys/bus/gpio/devices/gpiochip*; do
    [[ -e $dev ]] || continue
    chip=$(basename -- "$dev")
    real=$(realpath -- "$dev")
    addr=$(printf '%s' "$real" | grep -o -E '[0-9a-f]{8}\.gpio' | tail -n 1 || true)
    case ${addr:-} in
        44e07000.gpio) bank='GPIO0 (0-31)' ;;
        4804c000.gpio) bank='GPIO1 (32-63), P9_12 is line 28' ;;
        481ac000.gpio) bank='GPIO2 (64-95)' ;;
        481ae000.gpio) bank='GPIO3 (96-127)' ;;
        *)             bank='not an AM335x bank' ;;
    esac
    printf '%-12s %-16s %s\n' "$chip" "${addr:-?}" "$bank"
done
printf '\nP9_12 according to gpioinfo:\n'
if command -v gpioinfo >/dev/null 2>&1; then
    gpioinfo 2>/dev/null | grep -n -E 'gpiochip|"P9_12"' | grep -B1 '"P9_12"' || printf '  P9_12 not named by gpioinfo on this kernel\n'
else
    printf '  gpioinfo not installed (apt install gpiod)\n'
fi
printf '\nThe host log must show: spidev: INT /dev/gpiochipN (...) line 28, with N the chip listed above as GPIO1.\n'
