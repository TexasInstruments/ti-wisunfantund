#!/bin/bash
# Puts the BeagleBone Black pins used by the RCP link into the right mode (kernel 4.x, with config-pin).
# Run it once after every boot, before run-host.sh. On kernel 6.x config-pin does not exist: the pins come
# from the device tree instead (BEAGLEBONE_BLACK.md, section 4). This script then changes nothing.
#
#   sudo scripts/setup-pins.sh [--no-reset]
set -euo pipefail
(( EUID == 0 )) || { printf 'Run with sudo.\n' >&2; exit 1; }
reset=true
case ${1:-} in
    "") ;;
    --no-reset) reset=false ;;
    *) printf 'usage: setup-pins.sh [--no-reset]\n' >&2; exit 1 ;;
esac
if ! command -v config-pin >/dev/null; then
    printf 'config-pin not found: this is a kernel 6.x image. P9_12 and P9_23 are GPIOs by default there,\n'
    printf 'and SPI0 comes from the BB-SPIDEV0 overlay (BEAGLEBONE_BLACK.md, section 4). Nothing was changed.\n'
    exit 0
fi
config-pin P9_17 spi_cs     # SPI0 CS0
config-pin P9_18 spi        # SPI0 D1 (MOSI)
config-pin P9_21 spi        # SPI0 D0 (MISO)
config-pin P9_22 spi_sclk   # SPI0 SCLK
config-pin P9_12 gpio_pu    # RCP INT, GPIO1_28 = global 60
if $reset; then
    config-pin P9_23 gpio   # RCP RESET_N, GPIO1_17 = global 49
fi
printf 'Pins set. Query one with: config-pin -q P9_23\n'
