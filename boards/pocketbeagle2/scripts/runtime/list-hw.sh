#!/bin/bash
# Read-only: shows what this board offers for the RCP link. Uses only /sys and /dev.
# Use the output to choose --int-chip / --int-line and --devname for run-host.sh.
set -u
printf 'Kernel: %s   Machine: %s\n' "$(uname -r)" "$(uname -m)"
[[ -r /proc/device-tree/model ]] && printf 'Board : %s\n' "$(tr -d '\0' < /proc/device-tree/model)"
printf '\n== SPI device nodes (use one as devname) ==\n'
if compgen -G '/dev/spidev*' >/dev/null; then
    for node in /dev/spidev*; do
        # spidevB.C -> /sys/class/spi_master/spiB, whose device link names the controller address
        bus=${node#/dev/spidev}; bus=${bus%%.*}
        ctrl=$(readlink -f "/sys/class/spi_master/spi$bus/device" 2>/dev/null)
        printf '%-18s controller %s\n' "$node" "${ctrl##*/}"
    done
    printf 'The wiring in POCKETBEAGLE2_WIRING.md uses SPI2, controller 20120000.spi, chip select 0.\n'
    printf 'The bus number in spidevB.C is assigned at boot; trust the controller column.\n'
else
    echo 'none: the spidev overlay is not loaded (see POCKETBEAGLE2.md section 2, steps 2.3 and 2.4)'
fi
printf '\n== GPIO chips (chip = label or gpiochipN, line = offset 0..lines-1) ==\n'
# Asks each /dev/gpiochipN for its name, label and line count: the same information the host
# uses to find a chip by label. (The sysfs files for this differ between kernels.)
python3 -I - <<'PY'
import fcntl, glob, os, re, struct
GPIO_GET_CHIPINFO_IOCTL = 0x8044B401    # _IOR(0xB4, 0x01, struct gpiochip_info), 68 bytes
def key(path):
    return int(re.search(r"(\d+)$", path).group(1))
paths = sorted(glob.glob("/dev/gpiochip[0-9]*"), key=key)
if not paths:
    print("none found (no GPIO character devices on this kernel?)")
else:
    print("%-12s %-18s %s" % ("CHIP", "LABEL", "LINES"))
for path in paths:
    try:
        fd = os.open(path, os.O_RDONLY)
        try:
            raw = fcntl.ioctl(fd, GPIO_GET_CHIPINFO_IOCTL, b"\0" * 68)
        finally:
            os.close(fd)
        name, label, lines = struct.unpack("32s32sI", raw)
        print("%-12s %-18s %d" % (name.split(b"\0")[0].decode(), label.split(b"\0")[0].decode() or "-", lines))
    except OSError as error:
        print("%-12s cannot read: %s" % (os.path.basename(path), error))
PY
printf '\n== Loaded overlays ==\n'
if [[ -d /proc/device-tree/chosen/overlays ]]; then ls /proc/device-tree/chosen/overlays | grep -v '^name$' || echo none; else echo none; fi
printf '\nNames and current use of every line: sudo gpioinfo   (package "gpiod", optional)\n'
printf 'GPIOx_y in the wiring table: chip = main_gpio<x>, line = y. Check that the chip label above matches.\n'
