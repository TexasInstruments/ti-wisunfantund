# Build and run Wi-SUN on BeagleBone Black with CC1407 RCP (Early Access)

> **Early access only. Not for production use.** CC1407 support on BeagleBone Black is still in development and we are improving the software as we progress. You may run into difficulties along the way.
> If you hit an issue or have feedback, please reach out and we'll do our best to support you.
>
> Existing functionality and CC13xx support are unaffected by this addition.

> **OFDM limitations (Early Access).**
> * **MDR (multi data rate) is not completely implemented yet.** It is in progress and will be available in future releases. For now, OFDM works only on **fixed channels**, with one fixed mode per node.
> * **Selecting an OFDM mode breaks interoperability.** A node can only talk to nodes with the **same configuration** (same mode, option and channel plan). An OFDM node cannot join, or be joined by, an FSK node or a node on a different OFDM mode.

> **Default mode: FSK (no settings needed).** Without any setting, the node runs **2-FSK at 50 kbit/s** (PhyModeID 2) in the **North America region (region code `0x01`)**, in the **902-928 MHz ISM band**: channel 0 at 902.2 MHz, 200 kHz channel spacing, 129 channels. OFDM is used only if you select it.

> **Where to find commands.**
> * **OFDM commands** (switch the PHY mode, change the speed, error messages): see the [OFDM guide](../OFDM_GUIDE.md).
> * **All other commands** (network name, region, channels, status, topology and so on): see [`ti_wisun_commands.md`](../../ti_wisun_commands.md).
> * **How to use them:** run each one on the board as `sudo ./bin/wfanctl -I wfan0 get <property>` to read a value, `sudo ./bin/wfanctl -I wfan0 set <property> <value>` to change it, or `sudo ./bin/wfanctl -I wfan0 <command>` for commands such as `status`. Set values **before** `set interface:up true` unless the guide says it can change while running.

> **OFDM support.** OFDM works **only with a CC1407 RCP on a BeagleBone Black or PocketBeagle 2 host**, using the layered image `artifacts/rcp_trx.bin`. Other radios and hosts, including CC13xx, run FSK only.

## 0. Flash the BeagleBone Black with the Debian image (once per board)

Do this first, before the RCP, wiring and build steps below. A new or reused BeagleBone Black needs the image this guide was tested with.

| | |
| --- | --- |
| Image used for testing | [BeagleBone Black Debian 12.15 IoT, 2026-11-24, kernel v6.18.x](https://www.beagleboard.org/distros/beaglebone-black-debian-12-15-2026-11-24-iot-v6-18-x) |
| Official flashing guide | [BeagleBone Black on beagleboard.org](https://www.beagleboard.org/boards/BeagleBone-Black) |
| Kernel | 6.x: use the **Kernel 6.x** pin setup in section 4 (not the kernel 4.x one) |

On the PC:

1. Download the image from the link above (a `.img.xz` file).
2. Insert a microSD card (8 GB or more). Everything on it will be erased.
3. Write the image to the card with [balenaEtcher](https://etcher.balena.io/) (choose the `.img.xz` file as it is, no need to unpack it), or from a terminal. Replace `/dev/sdX` with your card, found with `lsblk`; the wrong device name destroys the data on that disk:

```bash
xzcat <image-file>.img.xz | sudo dd of=/dev/sdX bs=4M status=progress conv=fsync
sync
```

On the BeagleBone Black:

4. With the board powered off, insert the card.
5. Hold the **boot button (S2)** near the microSD slot, apply power (USB or the 5 V jack) and release the button after the LEDs start to blink. This makes the board boot from the card instead of the internal eMMC.
6. Log in over USB (`ssh debian@192.168.7.2`) or the serial console. The default user is `debian`; the password is on the image page.
7. Check the image: `cat /etc/os-release` must show Debian 12 and `uname -r` must start with `6.18`.

To copy the image to the internal eMMC so that the card is not needed, follow the eMMC flashing steps in the official guide linked above. Both the microSD and the eMMC boot work with the rest of this guide.

If the board does not boot, check the power supply (a USB port that cannot give enough current resets the board), try another card, and compare with the official guide.

This is step 3 of the CC1407 flow in the main [README](../../README.md). Before starting, flash the board (section 0), then flash the `.bin` image from the [`artifacts/`](../../artifacts) folder (step 1 and 2 in the README) and wire the boards using [BEAGLEBONE_BLACK_WIRING.md](BEAGLEBONE_BLACK_WIRING.md).

Build on an Ubuntu 22.04 PC, copy one folder, and run on BeagleBone Black. The applications are static; keep BeagleBone Black's existing Debian image and system D-Bus. No Docker or application compilation is needed on BeagleBone Black.

Prerequisites: a CC1407 RCP image already flashed (the **layered** image `artifacts/rcp_trx.bin` for SUN OFDM) and the boards wired with SPI and INT. Fix any SPI communication errors before you start the network.

**What you need on the PC:** Ubuntu 22.04, `git`, the cross compiler in section 1, and network access for the first build. You do **not** need the TI SDK: the Wi-SUN stack comes with this repository as the `third_party/ti-wisun-nanostack` git submodule.

**The short version** (details below):

```bash
git clone --recurse-submodules <repository-url>
cd lprf-dallas-wisun-wfantund
python3 -I boards/beaglebone-black/scripts/build_beaglebone_black.py
```

`<repository-url>` is the address you clone this repository from (the same one you used to get this file).

The result is one folder, `build-beaglebone-black/beagleboneblack-build-1` (the next build is `-2`, then `-3`, and so on). Copy it to the board (section 3). The build starts in **FSK**, as before. To use SUN OFDM, see the one-page command list in [`../OFDM_GUIDE.md`](../OFDM_GUIDE.md).

## 1. PC: install tools once

On Ubuntu 22.04, with administrator approval:

```bash
sudo apt-get update
sudo apt-get install git python3 build-essential cmake ninja-build \
  gcc-arm-linux-gnueabihf g++-arm-linux-gnueabihf \
  libc6-dev-armhf-cross binutils-arm-linux-gnueabihf \
  autoconf automake autoconf-archive libtool pkg-config curl ca-certificates

cd /tmp
rm -rf libgpiod-1.6.3*

SERVER="http://in.archive.ubuntu.com"
TARBALL="/ubuntu/pool/universe/libg/libgpiod/libgpiod_1.6.3.orig.tar.xz"
wget "${SERVER}${TARBALL}"

tar -xf libgpiod_1.6.3.orig.tar.xz
cd libgpiod-1.6.3	
cd /tmp/libgpiod-1.6.3
make distclean

ac_cv_func_malloc_0_nonnull=yes \
ac_cv_func_realloc_0_nonnull=yes \
./configure \
    --host=arm-linux-gnueabihf \
    --prefix=/usr/arm-linux-gnueabihf \
    --enable-static \
    --disable-shared \
    --disable-tools

make -j$(nproc)
sudo make install
```

### Get the sources

Clone with the submodule, or fetch it into a clone you already have:

```bash
git clone --recurse-submodules <repository-url>
cd lprf-dallas-wisun-wfantund

# already cloned without --recurse-submodules? run this inside the clone instead:
git submodule update --init third_party/ti-wisun-nanostack
```

`<repository-url>` is the address you clone this repository from (the same one you used to get this file).

The build script stops with this same command in its message if the submodule is empty, so you cannot build from a wrong or missing copy by mistake. After `git pull`, run `git submodule update` again so the stack is at the version this repository expects.

## 2. PC: build everything with one command

From the wfantund repository root:

```bash
python3 -I boards/beaglebone-black/scripts/build_beaglebone_black.py
```

That is all. It builds the border router, the router node, `wfantund` and `wfanctl` as static ARM programs. The build starts in **FSK**, as before. The folder is named `beagleboneblack-build-1` for the first build, `beagleboneblack-build-2` for the next, and so on. The number goes up with every build, and starts again at 1 when you have deleted all the build folders.

The command downloads and checks the D-Bus source, builds the static client library, copies the license and source files, checks every program (ARMv7, static, no shared libraries) and writes the checksums. No other command is needed. Verified dependencies are cached for the next builds. The first run needs network access (set your proxy for `curl` if needed).

Output: `build-beaglebone-black/beagleboneblack-build-<N>`, where N is one more than the highest number already there (1 if there is none). An existing folder is never overwritten, and a failed build stops without publishing an incomplete folder. To name the folder yourself instead, add `--release <name>`; it is then `build-beaglebone-black/beaglebone-black-runtime-<name>`.

`BUILD_INFO.json` in the output records the exact commit of the Wi-SUN stack that was built (`nanostack_source`) and whether it had local changes, so you can always tell what is running on a board.

**SUN OFDM:** the build contains every OFDM mode. You switch to it on the board with `wfanctl`, before `interface:up`, so there is nothing to rebuild. All the commands are on one page in [`../OFDM_GUIDE.md`](../OFDM_GUIDE.md). OFDM needs the layered RCP image `artifacts/rcp_trx.bin`; the default 1407 RCP image is FSK only. Only if your setup cannot send a `wfanctl` command before the network starts, add `--ofdm-o1-mcs6` to the build command to start in option 1, MCS 6.

Defaults: `/dev/spidev0.0`, INT on **P9_12** (global GPIO 60), RCP RESET_N on **P9_23** (global GPIO 49) and 1 MHz. These pins need no build option on any kernel version. Add `--spi-device`, `--int-gpio`, `--reset-gpio` or `--speed` only if your wiring differs, or `--no-reset` if RESET_N is not wired; `--int-gpio` is the global number (bank x 32 + line). Keep using a toolchain compatible with the verified GCC 11 build; `--cc` and `--cxx` select other compilers.

**Working on the Wi-SUN stack itself?** Use a checkout of your own with `--nanostack /path/to/ti-wisun-nanostack` instead of the submodule. It is used as it is, so changes are picked up by the next build.

## 3. PC: copy to BeagleBone Black

The build prints the path of the folder it made. Copy that folder to the board. You choose the user, the address and the name it gets on the board:

```bash
scp -pr <folder printed by the build> <user>@<board-ip>:<destination>
```

Where `<destination>` is the folder name you want on the board, for example a path under your home directory. The rest of this guide calls it **the folder**. If the destination already exists, `scp` copies the build *into* it, so choose a name that does not exist yet.

Do not copy over a running release. No source code, SDK or build tools need to be copied.

## 4. BeagleBone Black: setup once

```bash
cd <the folder you copied>
sha256sum -c SHA256SUMS
sudo ./scripts/install-system-files.sh
./scripts/preflight.sh br
```

Also make sure you setup spidev on your Beaglbone Black before proceeding.

### Kernel 4.x: configure SPI and GPIO pins

For BeagleBone Black running kernel 4.x, configure the P9 header pins using `config-pin`:

```bash
sudo config-pin P9_17 spi_cs     # SPI0 CS0
sudo config-pin P9_18 spi        # SPI0 D1 (MOSI)
sudo config-pin P9_21 spi        # SPI0 D0 (MISO)
sudo config-pin P9_22 spi_sclk   # SPI0 SCLK
sudo config-pin P9_12 gpio_pu    # RCP INT line (GPIO1_28 = gpio 60), pull-up
sudo config-pin P9_23 gpio       # RCP RESET_N (GPIO1_17 = gpio 49), driven by the host
```

The bundle does the same in one step: `sudo ./scripts/setup-pins.sh` (add `--no-reset` if RESET_N is not wired). Run it after every boot, before the host.

These settings persist until reboot. For permanent configuration, add them to a startup script or systemd service.

### Kernel 6.x: configure SPI and GPIO pins

For BeagleBone Black running kernel 6.x, configure the device tree overlays in `/boot/uEnv.txt`:

```bash
sudo apt update && sudo apt upgrade
sudo nano /boot/uEnv.txt
```

Add the following lines to `/boot/uEnv.txt`:
```
enable_uboot_overlays=1
uboot_overlay_addr4=BB-SPIDEV0-00A0.dtbo
```

```bash
sudo reboot
```

Build and copy exactly as for kernel 4.x (section 2 and 3). P9_12 is the default on both kernels, so no `--int-gpio` option is needed.

Kernel 6.x numbers the `gpiochipN` devices in probe order, so global GPIO 60 is not `gpiochip1` line 28 there (it was `gpiochip0` on a 6.12 board). The host finds the bank by its register address (GPIO1 is `4804c000.gpio`), so this needs no action. To see what your board uses, with no host running:

```bash
./scripts/list-gpio.sh
```

The host log must then name that chip: `spidev: INT /dev/gpiochipN (...) line 28 ready`, with N the chip the script shows as GPIO1. If it names another chip, tell us, and as a workaround put `int-chip = gpiochipN` and `int-line = 28` in the cfg instead of `int-gpio` (then refresh `SHA256SUMS`: `find . -type f ! -name SHA256SUMS -printf '%P\n' | sort | xargs sha256sum > SHA256SUMS`).



## 5. BeagleBone Black: run in three terminals

You can change the spi configuration by editing either the cfg/beaglebone-black-br.cfg file or cfg/beaglebone-black-rn.cfg file, then refresh `SHA256SUMS` as shown in section 4 (the bundle refuses a changed file otherwise)

Terminal 1:

```bash
cd <the folder you copied>
sudo ./scripts/run-host.sh br
```

Leave it running. RCP initialization must succeed without repeated SPI errors.
Repeated spi errors indicate a wiring issue or the board might not be flashed with the right image.

In the first lines, confirm the INT line: `spidev: INT /dev/gpiochipN (...) line 28 ready (falling edge, level now 1)`. `level now` must be 1 while the RCP is idle. After a minute the `stream stats` line must show `int_waits` well above 0. If it stays at `int_waits=0` with a very large `empty_int` in the `link stats` line, the host is reading the wrong GPIO or INT is held low: see the kernel 6.x note in section 4. If every read fails, the host slows its reads down to one per 100 ms and logs every 100th failure, so a dead link no longer floods the log.

Terminal 2:

```bash
cd <the folder you copied>
sudo ./scripts/run-wfantund.sh br
```

Terminal 3:

```bash
cd <the folder you copied>
sudo ./bin/wfanctl -I wfan0 status
sudo ./bin/wfanctl -I wfan0 get NCP:Version
```

Configure the approved network/region/PHY/channel settings if the defaults do not match your peers.

**SUN OFDM (optional).** The node starts in FSK. To use OFDM, run this on the border router **and** every router node, before `interface:up`, and see [`../OFDM_GUIDE.md`](../OFDM_GUIDE.md) for every mode and command:

```bash
sudo ./bin/wfanctl -I wfan0 set NCP:PhyProfile ofdm-o1-mcs6    # option 1, MCS 6, 2400 kbit/s
sudo ./bin/wfanctl -I wfan0 get NCP:PhyProfile                 # expect "ofdm-o1-mcs6"
```

To change only the speed later, **while the network is running** (no restart; one node at a time, going slower first is the safe direction):

```bash
sudo ./bin/wfanctl -I wfan0 set NCP:OfdmMcs 4         # MCS of the current option; get NCP:OfdmMcs shows what the radio uses
```

See [`../OFDM_GUIDE.md`](../OFDM_GUIDE.md) section 3 for what to expect and how to change a whole network.

Then start the network:

```bash
sudo ./bin/wfanctl -I wfan0 set interface:up true
sudo ./bin/wfanctl -I wfan0 status
```

Use one command per invocation. No interactive prompt, environment workaround or piped command is needed.

## 6. Router Node and stopping

For RN use `rn` in preflight and both launchers. RN needs an existing compatible BR network. Run only one role on a single RCP.

Stop wfantund first, then Linux host with Ctrl-C. Keep NV and lock files. Network state is stored outside the package. For an update, copy a new release folder, validate it and restart from that folder.

Build/static/CLI checks have passed locally; reliable BeagleBone Black SPI and RF operation still require target testing. Generated files and local tests are ignored and must not be committed.
