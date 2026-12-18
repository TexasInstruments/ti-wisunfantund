# Build and run Wi-SUN on PocketBeagle 2 with a CC1407 RCP (Early Access)

> **Early access only. Not for production use.** PocketBeagle 2 support is new. The build, the overlay and SPI2 have been seen working on a PocketBeagle 2, but the full network flow with an RCP has **not been qualified**. Existing BeagleBone Black and CC13xx support is unaffected.

> **OFDM limitations (Early Access).**
> * **MDR (multi data rate) is not completely implemented yet.** It is in progress and will be available in future releases. For now, OFDM works only on **fixed channels**, with one fixed mode per node.
> * **Selecting an OFDM mode breaks interoperability.** A node can only talk to nodes with the **same configuration** (same mode, option and channel plan). An OFDM node cannot join, or be joined by, an FSK node or a node on a different OFDM mode.

> **Default mode: FSK (no settings needed).** Without any setting, the node runs **2-FSK at 50 kbit/s** (PhyModeID 2) in the **North America region (region code `0x01`)**, in the **902-928 MHz ISM band**: channel 0 at 902.2 MHz, 200 kHz channel spacing, 129 channels. OFDM is used only if you select it.

> **Where to find commands.**
> * **OFDM commands** (switch the PHY mode, change the speed, error messages): see the [OFDM guide](../OFDM_GUIDE.md).
> * **All other commands** (network name, region, channels, status, topology and so on): see [`ti_wisun_commands.md`](../../ti_wisun_commands.md).
> * **How to use them:** run each one on the board as `sudo ./bin/wfanctl -I wfan0 get <property>` to read a value, `sudo ./bin/wfanctl -I wfan0 set <property> <value>` to change it, or `sudo ./bin/wfanctl -I wfan0 <command>` for commands such as `status`. Set values **before** `set interface:up true` unless the guide says it can change while running.

> **OFDM support.** OFDM works **only with a CC1407 RCP on a BeagleBone Black or PocketBeagle 2 host**, using the layered image `artifacts/rcp_trx.bin`. Other radios and hosts, including CC13xx, run FSK only.

## 0. Flash the PocketBeagle 2 with the Debian image (once per board)

Do this first, before the build, wiring and overlay steps below. A new or reused PocketBeagle 2 needs the image this guide was tested with.

| | |
| --- | --- |
| Image used for testing | [PocketBeagle 2 Debian 13.8 workshop, 2026-11-24, kernel v6.18.x-k3](https://www.beagleboard.org/distros/pocketbeagle-2-debian-13-8-2026-11-24-workshop-v6-18-x-k3) |
| Official flashing guide | [PocketBeagle 2 introduction and flashing (docs.beagle.cc)](https://docs.beagle.cc/boards/pocketbeagle-2/01-introduction.html) |
| Debian / libgpiod | Debian 13 with libgpiod 2.2 (the build in section 1 expects this) |

On the PC:

1. Download the image from the link above (a `.img.xz` file).
2. Insert a microSD card (8 GB or more). Everything on it will be erased.
3. Write the image to the card with [balenaEtcher](https://etcher.balena.io/) (choose the `.img.xz` file as it is, no need to unpack it), or from a terminal. Replace `/dev/sdX` with your card, found with `lsblk`; the wrong device name destroys the data on that disk:

```bash
xzcat <image-file>.img.xz | sudo dd of=/dev/sdX bs=4M status=progress conv=fsync
sync
```

On the PocketBeagle 2:

4. With the board powered off, insert the card.
5. Power the board over USB. It boots from the card when one with a valid image is present. If it does not, follow the boot-selection steps in the official guide linked above.
6. Log in over USB (`ssh debian@192.168.7.2`) or the serial console. The default user is `debian`; the password is on the image page.
7. Check the image: `cat /etc/os-release` must show Debian 13 and `uname -r` must start with `6.18`.

To copy the image to the internal eMMC so that the card is not needed, follow the eMMC flashing steps in the official guide linked above. Section 2.4 explains which boot entry to edit for a microSD image and for an eMMC image.

If the board does not boot, check the power supply, try another card, and compare with the official guide.

This is the PocketBeagle 2 counterpart of [BEAGLEBONE_BLACK.md](../beaglebone-black/BEAGLEBONE_BLACK.md), with the same flow: build on a Linux PC, copy one folder, run on the board. Nothing is compiled on the PocketBeagle 2. The applications are static, so the board keeps its Debian image and system D-Bus.

| | BeagleBone Black | PocketBeagle 2 |
| --- | --- | --- |
| CPU / binaries | Cortex-A8, 32-bit ARM (`armhf`) | Cortex-A53, 64-bit (`aarch64`) |
| Build script | `boards/beaglebone-black/scripts/build_beaglebone_black.py` | `boards/pocketbeagle2/scripts/build_pocketbeagle2.py` |
| Output folder | `build-beaglebone-black/beagleboneblack-build-<N>` | `build-pocketbeagle2/pocketbeagle2-build-<N>` |
| libgpiod | 1.6 | 2.2 (Debian 13) |
| Pin setup | `config-pin` / `uEnv.txt` | device tree overlay |
| INT pin | global GPIO number | **GPIO chip + line**, from the cfg file or the command line |

## Contents

| Section | What you do | Where | How often |
| --- | --- | --- | --- |
| [0. Flash the PocketBeagle 2 with the Debian image](#0-flash-the-pocketbeagle-2-with-the-debian-image-once-per-board) | write the Debian image to a microSD card | PC, then PocketBeagle 2 | once per board |
| [1. Build the PocketBeagle 2 files](#1-build-the-pocketbeagle-2-files) | install tools, build the bundle | PC | tools once, build every release |
| [2. Set up a new PocketBeagle 2 (overlay)](#2-set-up-a-new-pocketbeagle-2-overlay) | flash RCP, install and enable overlay, D-Bus policy | PocketBeagle 2 | once per board |
| [3. Copy the build to the PocketBeagle 2 (scp)](#3-copy-the-build-to-the-pocketbeagle-2-scp) | scp the folder, verify it | PC, then PocketBeagle 2 | every release |
| [4. Run on the PocketBeagle 2](#4-run-on-the-pocketbeagle-2) | start host, daemon, then `wfanctl` | PocketBeagle 2 | every run |
| [5. wfanctl command reference](#5-wfanctl-command-reference) | all `get` / `set` commands | PocketBeagle 2 | as needed |
| [6. Reference, checks and troubleshooting](#6-reference-checks-and-troubleshooting) | pins, status, errors | | as needed |

**Order for a brand-new board.** The overlay and its scripts come inside a build, so the first time you must have one bundle on the board before section 2:

0. Section 0 (flash the Debian image).
1. Section 1 (build; default pins are fine for this first build).
2. Section 3 (scp the folder to the board).
3. Section 2 (set up the board, write down your board's values).
4. Section 4 (run).

**Every release after that:** sections 1, 3 and 4 only.

---

## 1. Build the PocketBeagle 2 files

All commands in this section run on the **PC**.

### 1.1 Install the build tools (once per PC)

Skip if the PC already builds PocketBeagle 2 or BeagleBone Black bundles. On Ubuntu 22.04 (or a newer Ubuntu/Debian):

```bash
sudo apt-get update
sudo apt-get install git python3 build-essential cmake ninja-build \
  gcc-aarch64-linux-gnu g++-aarch64-linux-gnu \
  libc6-dev-arm64-cross binutils-aarch64-linux-gnu \
  autoconf automake autoconf-archive libtool pkg-config curl ca-certificates
```

### 1.2 Get the sources (once per clone)

The Wi-SUN stack comes with this repository as the git submodule `third_party/ti-wisun-nanostack`. There is **no TI SDK to install** and no `--sdk` option. Clone with the submodule, or fetch it into a clone you already have:

```bash
git clone --recurse-submodules <repository-url>
cd lprf-dallas-wisun-wfantund

# already cloned without --recurse-submodules? run this inside the clone instead:
git submodule update --init third_party/ti-wisun-nanostack
```

`<repository-url>` is the address you clone this repository from (the same one you used to get this file).

After a `git pull`, run `git submodule update` so the stack is at the version this repository expects. The build script checks the submodule and stops with the same command in its message if it is empty or at the wrong commit.

### 1.3 Check the compiler

```bash
aarch64-linux-gnu-gcc -dumpmachine
```

It must print `aarch64-linux-gnu`.

Nothing else is installed by hand. The build script downloads, checks by SHA-256 and cross-builds **libgpiod 2.2.2** and **D-Bus 1.12.20** itself. The first build needs network access (set your proxy for `curl` if needed). If your network blocks the download, fetch `libgpiod-2.2.2.tar.xz` from kernel.org yourself and put it in `build-pocketbeagle2/dependencies/`; the script still checks its checksum.

### 1.4 Build the bundle (every release)

From the wfantund repository root:

```bash
python3 -I boards/pocketbeagle2/scripts/build_pocketbeagle2.py
```

That is the whole build. It makes static aarch64 programs that start in **FSK**, as before, with the default pins from [POCKETBEAGLE2_WIRING.md](POCKETBEAGLE2_WIRING.md) (SPI `/dev/spidev1.0`, INT on P2.03 = GPIO0_85, 1 MHz). The folder is named `pocketbeagle2-build-1` for the first build, `pocketbeagle2-build-2` for the next, and so on. The number goes up with every build, and starts again at 1 when you have deleted all the build folders. To name it yourself instead, add `--release <name>`.

For your own board, add the values you found in step 2.6 so the bundle has the right pins:

```bash
python3 -I boards/pocketbeagle2/scripts/build_pocketbeagle2.py \
  --release <name> \
  --spi-device /dev/spidev2.0 \
  --int-chip 600000.gpio --int-line 85
```

For the first build on a new board, leave the pin options out. The defaults work for the build; you correct them in step 2.6.

**SUN OFDM:** the build contains every OFDM mode. You switch to it on the board with `wfanctl`, before `interface:up`, so there is nothing to rebuild. All the commands are on one page in [`../OFDM_GUIDE.md`](../OFDM_GUIDE.md). OFDM needs the layered RCP image `artifacts/rcp_trx.bin`; the default 1407 RCP image is FSK only. Only if your setup cannot send a `wfanctl` command before the network starts, add `--ofdm-o1-mcs6` to the build command to start in option 1, MCS 6.

The command builds `wisun-rcp-host-br`, `wisun-rcp-host-rn`, `wfantund` and `wfanctl` as static aarch64 binaries, checks each one (ELF64, AArch64, no dynamic loader, no shared-library dependencies), writes the config files and checksums, and publishes one folder: `build-pocketbeagle2/pocketbeagle2-build-<N>` (N is one more than the highest number already there, 1 if there is none; an existing folder is never overwritten). A failure stops the build without publishing a partial folder. `BUILD_INFO.json` in the folder records the exact commit of the Wi-SUN stack that was built (`nanostack_source`) and whether it had local changes.

**Working on the Wi-SUN stack itself?** Add `--nanostack /path/to/ti-wisun-nanostack` to use a checkout of your own instead of the submodule. It is used as it is, so your changes are picked up by the next build.

Build options (the pin options are written into `cfg/pocketbeagle2-br.cfg` and `cfg/pocketbeagle2-rn.cfg`):

| Option | Default | Meaning |
| --- | --- | --- |
| `--spi-device` | `/dev/spidev1.0` | spidev node. The bus number is assigned at boot: use the one from `list-hw.sh` |
| `--int-chip` | `600000.gpio` | GPIO chip of the INT pin: `gpiochipN`, `/dev/gpiochipN` or the chip label |
| `--int-line` | `85` | line offset of the INT pin within that chip |
| `--int-bias` | `pull-up` | `as-is`, `pull-up`, `pull-down` or `disabled` |
| `--reset-chip` | `600000.gpio` | GPIO chip of the RCP RESET_N pin (P1.20), give together with `--reset-line` |
| `--reset-line` | `50` | line offset of the RESET_N pin. The host resets the RCP on every start (section 6.3) |
| `--no-reset` | off | RESET_N is not wired: the host does not reset the RCP at start |
| `--speed` | `1000000` | SPI clock in Hz (4000000 maximum) |

Other options: `--ofdm-o1-mcs6`, `--nanostack`, `--cc`, `--cxx`, `--readelf` (toolchain), `--sysroot`, `--gpiod-prefix`, `--dbus-prefix` (prebuilt dependencies) and `--jobs`.

The defaults match the wiring in [POCKETBEAGLE2_WIRING.md](POCKETBEAGLE2_WIRING.md) (INT on P2.03 = GPIO0_85, RESET_N on P1.20 = GPIO0_50). For a different INT or RESET pin, change the options above, and also the overlay (see the wiring document).

---

## 2. Set up a new PocketBeagle 2 (overlay)

Do this once per board (and again only if you re-flash its SD card or eMMC). **A build must already be on the board** (section 3), because the overlay and scripts come from it. All commands run **on the PocketBeagle 2**, from the folder you copied in section 3.

```bash
cd <the folder you copied>
```

### 2.1 Flash the RCP and wire the boards

Flash a matching RCP image from [`artifacts/`](../../artifacts), then wire the boards using [POCKETBEAGLE2_WIRING.md](POCKETBEAGLE2_WIRING.md). That includes **P1.20 to the RCP RESET_N**, which the default build uses. Do this with the PocketBeagle 2 powered off. Wiring is a one-time job unless you change it.

### 2.2 Install the tools the overlay needs

The overlay is compiled on the board. This needs `cpp` and `dtc` (the compiler for device tree files):

```bash
sudo apt update
sudo apt install device-tree-compiler cpp
```

Optional, but useful for finding GPIO chip names (step 2.7):

```bash
sudo apt install gpiod
```

### 2.3 Compile and install the overlay

PocketBeagle 2 pins are configured by a device tree overlay, not `config-pin`. The bundle contains one for the wiring in [POCKETBEAGLE2_WIRING.md](POCKETBEAGLE2_WIRING.md): [`overlays/k3-am62-pocketbeagle2-wisun-rcp-spi2.dtso`](overlays/k3-am62-pocketbeagle2-wisun-rcp-spi2.dtso). It enables SPI2 with `spidev` on chip select 0, sets the SPI pins, and sets INT (P2.03) as a pulled-up input.

```bash
sudo ./scripts/install-overlay.sh --install
```

Expected output:

```
Built 1243 bytes, compiles cleanly
Installed /boot/firmware/overlays/k3-am62-pocketbeagle2-wisun-rcp-spi2.dtbo
Now enable it (POCKETBEAGLE2.md Part 2, step 2.4), then reboot.
```

Run it without `--install` to only check that it compiles; nothing is copied. To confirm the file is in place:

```bash
ls -l /boot/firmware/overlays/k3-am62-pocketbeagle2-wisun-rcp-spi2.dtbo
```

### 2.4 Enable the overlay in the boot configuration

Installing the file does not load it. The boot menu file must name it. Back it up first, then edit it:

```bash
sudo cp /boot/firmware/extlinux/extlinux.conf /boot/firmware/extlinux/extlinux.conf.bak
sudo nano /boot/firmware/extlinux/extlinux.conf
```

The file has several `label` blocks. Edit **only** the one that boots by default. The `default` line near the top names it: `default eMMC (default)` on an eMMC image, `default microSD (default)` on a microSD image. Find it first:

```bash
grep -n "^default" /boot/firmware/extlinux/extlinux.conf
```

An overlay added to any other entry (for example `label techlab workshop`) is only used when you pick that entry in the boot menu, so SPI never appears on a normal boot. The default entry has a commented template line:

```
label eMMC/microSD (default)
    kernel /Image.gz
    append console=ttyS2,115200n8 ... net.ifnames=0
    fdtdir /
    #fdtoverlays /overlays/<file>.dtbo
    #initrd /initrd.img
```

Add this line directly below `fdtdir /`, with four spaces at the start and **no** `#`:

```
    fdtoverlays /overlays/k3-am62-pocketbeagle2-wisun-rcp-spi2.dtbo
```

The result:

```
label eMMC/microSD (default)
    kernel /Image.gz
    append console=ttyS2,115200n8 ... net.ifnames=0
    fdtdir /
    fdtoverlays /overlays/k3-am62-pocketbeagle2-wisun-rcp-spi2.dtbo
    #initrd /initrd.img
```

- Leave the `failsafe` and `debug` entries without the overlay. They let you boot a board that does not start with it.
- In nano, save with `Ctrl+O` then Enter, and exit with `Ctrl+X`.
- If other overlays are already enabled, put them on the **same** `fdtoverlays` line, separated by spaces. Do not add a second `fdtoverlays` line to one entry: only one is expected, so the extra one may be ignored.
- Use the same line in only one entry. Remove a copy you added to a non-default entry by mistake.
- Do not load another overlay that uses SPI2 or the pins in [POCKETBEAGLE2_WIRING.md](POCKETBEAGLE2_WIRING.md).

Check the line:

```bash
grep -n fdtoverlays /boot/firmware/extlinux/extlinux.conf
```

### 2.5 Reboot

```bash
sudo reboot
```

Log in again and go back to the folder you copied (`cd <the folder you copied>`).

If the board does not boot, choose `eMMC (failsafe)` in the boot menu on the serial console. That entry has no overlay. Then restore the backup and reboot:

```bash
sudo cp /boot/firmware/extlinux/extlinux.conf.bak /boot/firmware/extlinux/extlinux.conf
```

### 2.6 Check that SPI2 came up and write down your board's values

```bash
sudo ./scripts/list-hw.sh
```

The output has three parts.

**SPI device nodes.** You should see a line like this:

```
/dev/spidev2.0     controller 20120000.spi
```

- The word after `controller` must be `20120000.spi`. That is SPI2, the one the overlay enables and the one wired in [POCKETBEAGLE2_WIRING.md](POCKETBEAGLE2_WIRING.md).
- The number in `spidev2.0` is the bus number. It is assigned at boot, so it can differ between boards. **Write down your node name.** The built-in default is `/dev/spidev1.0`, so if yours differs, every build must be told (see "Your board's values" below).

**GPIO chips.** You should see a table like this (your numbers will differ):

```
CHIP         LABEL              LINES
gpiochip0    600000.gpio        92
gpiochip1    601000.gpio        52
gpiochip2    4201000.gpio       23
```

- The `LABEL` column is the name the host looks for. The default config uses `600000.gpio` for the INT pin.
- If the table is empty or shows `cannot read`, use step 2.7. A bundle with an older `list-hw.sh` can show an empty table or file-not-found errors here; step 2.7 gets the same information.

**Loaded overlays.** `k3-am62-pocketbeagle2-wisun-rcp-spi2.kernel` must be listed. If it is not, the overlay was not loaded: check the line in `extlinux.conf` (step 2.4) and run `dmesg | grep -i spi`.

If there is no spidev node at all, `dmesg | grep -i spi` usually names the cause, for example another overlay already using SPI2.

#### Your board's values

Write these three down once. Every future build uses them.

| Value | How to find it | Example |
| --- | --- | --- |
| SPI node | `list-hw.sh`, SPI table | `/dev/spidev2.0` |
| INT chip label | `list-hw.sh`, GPIO table | `600000.gpio` |
| INT line | wiring: P2.03 = GPIO0_85 means line `85` of `main_gpio0` (see [POCKETBEAGLE2_WIRING.md](POCKETBEAGLE2_WIRING.md)) | `85` |

**For the first copy you already have on the board**, put the values into it with one command per role. It shows what it changes and refreshes the checksums:

```bash
sudo ./scripts/set-pins.sh br --devname /dev/spidev2.0
sudo ./scripts/set-pins.sh rn --devname /dev/spidev2.0
```

If your chip label or line also differ from the defaults, add `--int-chip <label> --int-line <n>`. **For later builds** do not use `set-pins.sh`. Put the values in the build command instead (step 1.4), so each new build is correct from the start.

### 2.7 If the GPIO chip table is empty (second check)

`list-hw.sh` asks the kernel for each chip's label. If that does not work on your image, check by hand:

```bash
ls -l /sys/bus/gpio/devices/
```

Each `gpiochipN` there is a link. The folder name just before `gpiochipN` in the link target is the controller's address name, which is the label the host matches (it looks like `600000.gpio`). The exact path differs between kernels, so read the name, not the position. If that is unclear, use the tool from step 2.2, which prints the labels directly:

```bash
gpiodetect
```

It prints one line per chip, for example `gpiochip0 [600000.gpio] (92 lines)`.

### 2.8 Install the D-Bus policy

The daemon needs permission to own its name on the system bus. This is a system file, so it is installed once and stays:

```bash
sudo ./scripts/install-system-files.sh
sudo dbus-send --system --type=method_call --print-reply --dest=org.freedesktop.DBus \
  /org/freedesktop/DBus org.freedesktop.DBus.ReloadConfig
```

If a different policy file already exists, the script stops and asks you to review it. Install over it only after you checked it: add `--replace-policy` (the old file is backed up first).

Section 2 is now finished. **You never repeat it for this board** unless you re-flash the board or change the wiring.

---

## 3. Copy the build to the PocketBeagle 2 (scp)

### 3.1 PC: copy the folder

The build prints the path of the folder it made. Copy that folder to the board. You choose the user, the address and the name it gets on the board. The default Beagle user is `debian`:

```bash
scp -pr <folder printed by the build> <user>@<board-ip>:<destination>
```

Where `<destination>` is the folder name you want on the board, for example a path under your home directory. The rest of this guide calls it **the folder**. If the destination already exists, `scp` copies the build *into* it, so choose a name that does not exist yet.

Do not copy over a running release. If an older release is still running, stop it first (step 3.2). No source code, SDK or build tools are needed on the board.

### 3.2 PocketBeagle 2: stop the old run

If the previous release is still running, press `Ctrl+C` in the terminals running `run-host.sh` and `run-wfantund.sh`. The scripts refuse to start while another host or daemon is running.

### 3.3 PocketBeagle 2: verify the new folder

```bash
cd <the folder you copied>
sha256sum -c SHA256SUMS            # every line must say OK
./scripts/preflight.sh br
```

`preflight.sh` must print `Preflight passed`. It names anything that is missing. The board needs these standard tools, all present on the Beagle Debian IoT image: `python3`, `readelf` (package `binutils`), `ip`, `ss`, `flock`, `sha256sum` and a running system D-Bus.

- If preflight says the **installed D-Bus policy differs**, the new build carries a changed policy. Review it, then run `sudo ./scripts/install-system-files.sh --replace-policy` and the `ReloadConfig` command from step 2.8.
- If preflight says the **SPI device is unavailable**, the node name may have changed. Run `sudo ./scripts/list-hw.sh`, then rebuild with the right `--spi-device`, or for a quick fix use `--devname` in step 4.1.

### 3.4 PocketBeagle 2: remove the old build (optional)

When the new build works, you can delete the folder of the previous build to save space. **Check the name before you run this: `rm -rf` cannot be undone, and it must be the old folder, not the one you are using now.**

```bash
rm -rf <the old folder>
```

---

## 4. Run on the PocketBeagle 2

Use `rn` instead of `br` for a router node. Only one host role may run per RCP. Open two terminals on the PocketBeagle 2 and `cd <the folder you copied>` in each.

### 4.1 Terminal 1: start the host application

```bash
sudo ./scripts/run-host.sh br
```

A successful start logs `spidev: INT /dev/gpiochipN (600000.gpio) line 85 ready` and SPI traffic statistics. Leave it running. Network state is kept in `/var/lib/wisun/<role>` and survives new builds.

### 4.2 Terminal 2: start the daemon

```bash
sudo ./scripts/run-wfantund.sh br
```

Leave it running.

### 4.3 Terminal 3: check the link with wfanctl

Use one command per invocation. Open a third terminal (or stop the daemon's foreground output) and run:

```bash
cd <the folder you copied>
sudo ./bin/wfanctl -I wfan0 status
sudo ./bin/wfanctl -I wfan0 get NCP:Version
```

### 4.4 Configure (optional)

Only if the defaults do not match your peers. Examples (all `set` commands are listed in section 5):

```bash
sudo ./bin/wfanctl -I wfan0 set Network:Name "Your Wi-SUN Network"
sudo ./bin/wfanctl -I wfan0 set NCP:Region 1
sudo ./bin/wfanctl -I wfan0 set NCP:ModeID 2
```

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

### 4.5 Start the network

One command starts the network:

```bash
sudo ./bin/wfanctl -I wfan0 set interface:up true
sudo ./bin/wfanctl -I wfan0 status
```

Wait up to 5 minutes for nodes to join, then:

```bash
sudo ./bin/wfanctl -I wfan0 get connecteddevices
sudo ./bin/wfanctl -I wfan0 get numconnected
ping6 -c 10 <ipv6address> -I wfan0
```

To stop: `Ctrl+C` in terminal 2 (daemon) first, then terminal 1 (host).

---

## 5. wfanctl command reference

Full descriptions and sample output: [ti_wisun_commands.md](../../ti_wisun_commands.md). On the PocketBeagle 2 every command is run as one invocation:

```bash
sudo ./bin/wfanctl -I wfan0 <command>
```

### 5.1 Status

| Command | Purpose |
| --- | --- |
| `status` | overall NCP and network state |
| `get Interface:Up` | interface up/down |
| `get Stack:Up` | Wi-SUN stack up/down |

### 5.2 Device and region (get / set)

| Get | Set | Notes |
| --- | --- | --- |
| `get NCP:ProtocolVersion` | | protocol version, 1.0 |
| `get NCP:Version` | | RCP firmware version |
| `get NCP:InterfaceType` | | always 4 (Wi-SUN FAN) |
| `get NCP:HardwareAddress` | | EUI-64 |
| `get NCP:CCAThreshold` | `set NCP:CCAThreshold 0` | rounded to nearest supported value |
| `get NCP:Region` | `set NCP:Region 7` | 1 NA, 2 JP, 3 EU, 7 BZ |
| `get NCP:ModeID` | `set NCP:ModeID 2` | PHY mode 1-7 |
| `get regulationchlist` | `set regulationchlist 0-10` | channels allowed by region |
| `get chspacing` | `set chspacing 100` | kHz |
| `get ch0centerfreq` | `set ch0centerfreq 920900` | kHz |
| `get operatingclass` | `set operatingclass 2` | Wi-SUN operating class |
| `get numchannels` | `set numchannels 129` | channels from ch0 |

`chspacing`, `ch0centerfreq`, `operatingclass`, `numchannels`, `regulationchlist` and `ModeID` must be set manually when changing the region.

### 5.3 Network (get / set)

| Get | Set | Notes |
| --- | --- | --- |
| `get Network:NodeType` | | 0 Border Router, 1 Router |
| `get Network:Name` | `set Network:Name "Your Wi-SUN Network"` | max 32 bytes UTF-8 |
| `get Network:panid` | `set Network:panid 0xDEED` | border router only |

### 5.4 Channel plan and timing (get / set)

| Get | Set | Notes |
| --- | --- | --- |
| `get unicastchlist` | `set unicastchlist 7-15:120-128` | single channel: `set unicastchlist 1` |
| `get broadcastchlist` | `set broadcastchlist 0-57:79-102` | single channel: `set broadcastchlist 1` |
| `get asyncchlist` | `set asyncchlist 1-129` | single channel: `set asyncchlist 1` |
| `get ucchfunction` | `set ucchfunction 2` | 0 fixed, 1 or 2 hopping |
| `get bcchfunction` | `set bcchfunction 0` | 0 fixed, 1 or 2 hopping |
| `get ucdwellinterval` | `set ucdwellinterval 255` | 0-255 ms |
| `get bcdwellinterval` | `set bcdwellinterval 0` | 0-255 ms |
| `get bcinterval` | `set bcinterval 1020` | 0-0xFFFFFF ms |

### 5.5 MAC filter

```bash
sudo ./bin/wfanctl -I wfan0 set macfiltermode 1            # 0 disabled, 1 allow list, 2 deny list
sudo ./bin/wfanctl -I wfan0 add macfilterlist 2020abcd21124b00
sudo ./bin/wfanctl -I wfan0 remove macfilterlist 2020abcd21124b00
sudo ./bin/wfanctl -I wfan0 get macfiltermode
sudo ./bin/wfanctl -I wfan0 get macfilterlist
```

With an allow list the border router talks only to listed devices. With a deny list it talks to everyone not listed.

### 5.6 External servers (get)

```bash
sudo ./bin/wfanctl -I wfan0 get ExternalDHCPServerEnabled
sudo ./bin/wfanctl -I wfan0 get ExternalDHCPServerAddr
sudo ./bin/wfanctl -I wfan0 get ExternalAuthServerEnabled
sudo ./bin/wfanctl -I wfan0 get ExternalAuthServerAddr
```

### 5.7 Start the network

```bash
sudo ./bin/wfanctl -I wfan0 set interface:up true
```

This is all that is needed to start the border router (it brings up the interface and the stack). Check with `get Interface:Up` and `get Stack:Up`.

### 5.8 Topology and diagnostics (get / set)

```bash
sudo ./bin/wfanctl -I wfan0 get numconnected
sudo ./bin/wfanctl -I wfan0 get connecteddevices
sudo ./bin/wfanctl -I wfan0 get IPv6:AllAddresses
sudo ./bin/wfanctl -I wfan0 set dodagroutedest 2020:abcd:0000:0000:0212:4b00:14f7:db18
sudo ./bin/wfanctl -I wfan0 get dodagroute
ping6 -c 10 <ipv6address> -I wfan0
```

`dodagroute` lists the addresses from the border router (first line) to the destination set with `dodagroutedest`.

---

## 6. Reference, checks and troubleshooting

### 6.1 Choosing pins when you run

GPIO options on `run-host.sh` override the cfg file for that run only, so you can try pins without editing anything:

```bash
sudo ./scripts/run-host.sh br --int-chip 600000.gpio --int-line 85
sudo ./scripts/run-host.sh br --int-chip gpiochip1 --int-line 12 --int-bias pull-up
sudo ./scripts/run-host.sh br --devname /dev/spidev2.0 --speed 500000
sudo ./scripts/run-host.sh br --help
```

Options: `--int-chip`, `--int-line`, `--int-bias`, `--int-gpio` (old global number), `--reset-chip`, `--reset-line`, `--reset-gpio`, `--devname`, `--speed`. Precedence is: command line, then cfg file, then built-in defaults; `int-chip`/`int-line` win over `int-gpio`. Unknown options and unsafe values are rejected before anything starts.

### 6.2 Changing the pins of one copy

The bundle is checksum-verified (`preflight.sh` and `run-host.sh` refuse a modified file), so do not edit `cfg/pocketbeagle2-<role>.cfg` by hand. To change one copy in place, use `set-pins.sh`. It edits the `[spi-cfg]` section, shows the diff and refreshes `SHA256SUMS`:

```bash
sudo ./scripts/set-pins.sh br --int-chip 601000.gpio --int-line 12
sudo ./scripts/set-pins.sh br --reset-chip 600000.gpio --reset-line 50
./scripts/preflight.sh br
```

The change affects only that folder. A new build starts from its own build options again, so for a lasting change put the values in the build command (step 1.4).

### 6.3 What was and was not checked

Seen working on a PocketBeagle 2 (kernel 6.18):
- `build_pocketbeagle2.py` produced a bundle that copied to the board and passed its checksums.
- The overlay compiled and installed on the board, loaded after the reboot, and `/dev/spidev2.0` appeared on controller `20120000.spi` (SPI2).

Checked on a PC:
- The overlay compiles with the kernel's `dtc` and merges (`fdtoverlay`) into an AM62 device tree.
- The GPIO layer compiles against both libgpiod 1.6.3 and the libgpiod 2.2 API, and the cfg and command line parsing passes its tests.
- The BeagleBone Black build still builds and the resulting static ARM binary starts and rejects bad options (run under QEMU).
- The shell scripts pass `bash -n`; option validation in `run-host.sh` rejects unknown options and unsafe values.

**Not yet checked:** GPIO chip labels on the board, libgpiod 2.x requesting the INT line on the real kernel, SPI timing with the RCP, and the whole join flow. Treat the first run with an RCP as bring-up.

### 6.4 Troubleshooting

| Symptom | Likely cause |
| --- | --- |
| `Missing compiler aarch64-linux-gnu-gcc` | step 1.1 packages not installed |
| `SPI device unavailable` | overlay not enabled (step 2.4), or wrong bus number: `list-hw.sh`, then `--spi-device` at build or `--devname` at run |
| `no GPIO chip with label '600000.gpio'` | label differs on your kernel: use a label printed by `list-hw.sh` or `gpiodetect` |
| `cannot request ... Device or resource busy` | another driver or process owns the INT line, often a host still running from an earlier start: `pgrep -a wisun-rcp-host`, stop it, then check `gpioinfo` for the consumer name. Otherwise pick another pin and update the overlay |
| `int-chip=... needs int-line` | both options are required together |
| `syntax error` or `FATAL ERROR` from `install-overlay.sh` | use a bundle built after the `__TIMESTAMP__` and `/tmp` fixes (just rebuild: the new build gets the next number) |
| `Kernel below 5.10` | libgpiod 2.x needs GPIO character device v2 |
| `Installed D-Bus policy differs` | step 3.3, `--replace-policy` after reviewing |
| a host or daemon "already active" | stop the old run first (step 3.2) |
| INT never asserts | wiring, RCP firmware, or pull-up/bias: check with `sudo gpiomon` (package `gpiod`) |
| `INT not asserted within 5000 ms`, `last tid_rx=0` | the RCP does not answer: no RCP attached, not running, or MISO/CS not connected. The host settings are not the cause if the same cfg works on another board |
| `TRX error payload ... 04 02 xx 00` | `00` is a CRC error at the RCP: it received a damaged block. Check MOSI, CS and ground, and the RCP image |
| every MISO read is `FF FF FF FF`, `probe read: payload length 255` | the RCP is not driving MISO: wrong RCP image or flashing, CS or MISO not connected, or the RCP is not running |
| MISO starts like a valid header then turns to `FF` (`47 00 ...`, then `FF`) | CS or CLK is disturbed mid-transfer: reseat the wires, shorten them, check ground |
| `rx thread: N consecutive read failures ... Backing off` | the link is down. The host now reads once per 100 ms and logs every 100th failure. Fix the cause above, the log line `link recovered` appears when it works again |
