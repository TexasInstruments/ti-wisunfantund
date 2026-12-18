# SUN OFDM guide: BeagleBone Black and PocketBeagle 2 (Early Access)

How to run your Wi-SUN network on **SUN OFDM** instead of the default 2-FSK, how to pick the speed, and how to change it while the network is running. **Both boards start in FSK, exactly as before. You switch to OFDM with `wfanctl` commands, on the board, before the network starts.** The same steps work on a BeagleBone Black and on a PocketBeagle 2, for both the border router and the router nodes.

> **Early access.** The builds and the logic are tested on the PC. Option 1 MCS6 has been seen to join and carry pings on BeagleBone Black boards. **Changing the speed while the network runs, and the other five modes, have not been run on a board yet.** Try them on a bench network first.

> **OFDM limitations (Early Access).**
> * **MDR (multi data rate) is not completely implemented yet.** It is in progress and will be available in future releases. For now, OFDM works only on **fixed channels**, with one fixed mode per node.
> * **Selecting an OFDM mode breaks interoperability.** A node can only talk to nodes with the **same configuration** (same mode, option and channel plan). An OFDM node cannot join, or be joined by, an FSK node or a node on a different OFDM mode.

> **Default mode: FSK (no settings needed).** Without any setting, the node runs **2-FSK at 50 kbit/s** (PhyModeID 2) in the **North America region (region code `0x01`)**, in the **902-928 MHz ISM band**: channel 0 at 902.2 MHz, 200 kHz channel spacing, 129 channels. OFDM is used only if you select it.

> **Other commands.** This guide covers OFDM only. For all other `wfanctl` commands see [`ti_wisun_commands.md`](../ti_wisun_commands.md). OFDM works **only with a CC1407 RCP on a BeagleBone Black or PocketBeagle 2 host** (layered image `artifacts/rcp_trx.bin`); other radios and hosts run FSK only.

## All OFDM commands on one page

Run each as `sudo ./bin/wfanctl -I wfan0 <command>`, on the border router **and** every router node, with the same values. Details for each are in [section 5](#5-all-commands).

| I want to... | Command | When |
| --- | --- | --- |
| **Switch to OFDM, fastest** (option 1, MCS 6, 2400 kbit/s) | `set NCP:PhyProfile ofdm-o1-mcs6` | before `interface:up` |
| Switch to another mode by name | `set NCP:PhyProfile <name>` (names in [section 4](#4-choosing-a-mode)) | before `interface:up` |
| Go back to FSK | `set NCP:PhyProfile fsk` | before `interface:up` |
| Choose the option, then the speed, separately | `set NCP:OfdmOption 1` then `set NCP:OfdmMcs 6` | before `interface:up` |
| Change only the speed while the network runs | `set NCP:OfdmMcs <n>` | **before and after** `interface:up` |
| See the current mode | `get NCP:PhyProfile` | any time |
| See the current option / speed step | `get NCP:OfdmOption` / `get NCP:OfdmMcs` | any time |
| Start the network | `set interface:up true` | after the mode is set |

OFDM needs the **layered** RCP image `artifacts/rcp_trx.bin` on the radio board ([section 7](#7-what-you-need-first)).

## Contents

1. [What you get](#1-what-you-get)
2. [Quick start](#2-quick-start-5-minutes)
3. [Change the speed while the network is running](#3-change-the-speed-while-the-network-is-running)
4. [Choosing a mode](#4-choosing-a-mode)
5. [All commands](#5-all-commands)
6. [Error messages](#6-error-messages)
7. [What you need first](#7-what-you-need-first)
8. [Build the software](#8-build-the-software)
9. [Limits and known issues](#9-limits-and-known-issues)
10. [For developers: SDK changes and what was checked](#10-for-developers)

## 1. What you get

* **Six OFDM modes** from 600 kbit/s to 2400 kbit/s, plus the normal FSK (50 kbit/s). You choose with `wfanctl`; there is nothing to rebuild.
* **Two settings define a mode:**
  * the **option** (how wide the radio signal is), and
  * the **MCS** (how fast the data is sent inside that width).
* **Before the network starts** you can change either one.
* **While the network runs** you can change the **MCS** (not the option) to go faster or slower.

New terms in one line each:

| Term | Plain meaning |
| --- | --- |
| OFDM | A radio method that sends data on many narrow carriers at once. Faster than FSK. |
| Option | Signal width: option 1 is the widest and fastest, option 2 is half as wide. |
| MCS | "Speed step" inside an option. A higher number is faster and needs a better radio link. |
| Mode | One option plus one MCS, for example "option 1, MCS 6". |
| Border router (BR) | The node that starts the network. |
| Router node (RN) | A node that joins it. |

## 2. Quick start (5 minutes)

**You need:** the host software built for your board ([section 8](#8-build-the-software), one command) and the OFDM firmware flashed on the radio board ([section 7](#7-what-you-need-first)). Then, on the border router **and on every router node**:

**1. Start the host and the daemon** as in your board guide (`BEAGLEBONE_BLACK.md` section 5, or `POCKETBEAGLE2.md` section 4). The node starts in **FSK**, the normal mode.

```bash
sudo ./bin/wfanctl -I wfan0 get NCP:PhyProfile       # prints "fsk"
```

**2. Switch to OFDM** (before the network starts), with the same command on every node:

```bash
sudo ./bin/wfanctl -I wfan0 set NCP:PhyProfile ofdm-o1-mcs6    # fastest: option 1, MCS 6, 2400 kbit/s
sudo ./bin/wfanctl -I wfan0 get NCP:PhyProfile                 # should print "ofdm-o1-mcs6"
```

For another speed, pick another name from [section 4](#4-choosing-a-mode), or set the option and the MCS one by one (`set NCP:OfdmOption 1`, `set NCP:OfdmMcs 4`, see [section 5](#5-all-commands)).

**3. Start the network** (border router first, then the nodes):

```bash
sudo ./bin/wfanctl -I wfan0 set interface:up true
```

**4. Check it works.** On the border router, after a few minutes:

```bash
sudo ./bin/wfanctl -I wfan0 get connecteddevices
ping6 <address of a node> -I wfan0
```

That is all. To stay on FSK, skip step 2. The mode can only be chosen while the network is down: once `interface:up` has run, restart the host and the daemon first, then run the commands again (this is also how you go back to FSK).

> **Every node must use the same option.** A node on a different option, or on FSK, cannot join. The MCS may differ between nodes once the network is up (see section 3), but at start use the same one everywhere.

> **Want the nodes to start in OFDM without a command?** Build with `--ofdm-o1-mcs6` ([section 8.4](#84-for-both-boards)). That only changes the starting mode; the commands above still work.

## 3. Change the speed while the network is running

Once the network is up you can move one node to another speed, **without restarting anything**. Only the MCS changes; the option stays.

```bash
# on the node you want to change
sudo ./bin/wfanctl -I wfan0 get NCP:OfdmMcs          # shows the MCS now, for example 6
sudo ./bin/wfanctl -I wfan0 set NCP:OfdmMcs 4        # move this node to MCS 4
sleep 1                                              # the change completes when the radio board answers
sudo ./bin/wfanctl -I wfan0 get NCP:OfdmMcs          # now 4
sudo ./bin/wfanctl -I wfan0 get NCP:PhyProfile       # "ofdm-o1-mcs4"
```

`set` returns as soon as the request is sent. The node records the new MCS when the radio board answers, a few milliseconds later. If the radio board refuses, `wfanctl` does **not** report it: `get NCP:OfdmMcs` simply keeps the old value, and the host log says `the RCP refused OFDM MCS`.

It takes a fraction of a second. If it works the command prints nothing special and the `get` shows the new value. **The `get` shows what the radio really uses:** the node only records the new MCS after the radio board has accepted it.

### What to expect while it changes

* Frames that were being sent at that moment are cancelled and **sent again automatically**. You may see one short delay or a few lost pings. It is not a network restart.
* Nothing else changes: the network name, PAN ID, channels and TX power stay as they are.
* A node keeps hearing its neighbours even if they use another MCS of the same option, because the receiving radio reads the speed from each frame. *(Expected from the radio's design; not yet measured on a board. If one pair of nodes stops hearing each other after a change, set them back to the same MCS and tell us.)*

### How to change the whole network safely

The command changes **one node**. To change the whole network, do the nodes one at a time and watch the connection list:

1. **Going slower is safe.** Lower the MCS on every node, one by one. A lower MCS needs a weaker link than a higher one.
2. **Going faster can split the network.** A far node may not have a link good enough for the higher speed. Raise the MCS one node at a time, then run `get connecteddevices` on the border router and check nobody dropped out. If someone did, set that node (and its neighbour) back.
3. Check with `ping6` after each step.

### Things that cannot be changed while running

| You want | While running | Do this instead |
| --- | --- | --- |
| Another **MCS** of the same option | **Yes** (this section) | |
| Another **option** (1 to 2) | No | Restart the host on that node, then `set NCP:OfdmOption`. |
| FSK to OFDM or back | No | Restart the host on that node. |
| A whole mode by name (`NCP:PhyProfile`) | No | Restart, or change the MCS only. |

To restart a node: stop the daemon, then the host (Ctrl+C), start them again, and repeat section 2.

## 4. Choosing a mode

### The six OFDM modes

PhyModeID is the number the Wi-SUN standard gives each mode. You do not type it; it is shown for reference.

| Option | MCS | Speed | Name (`get NCP:PhyProfile`) | PhyModeID | Channel plan (North America) |
| --- | --- | --- | --- | --- | --- |
| 1 | 3 | 800 kbit/s | `ofdm-o1-mcs3` | 35 | plan 5 |
| 1 | 4 | 1200 kbit/s | `ofdm-o1-mcs4` | 36 | plan 5 |
| 1 | 5 | 1600 kbit/s | `ofdm-o1-mcs5` | 37 | plan 5 |
| 1 | 6 | **2400 kbit/s** | `ofdm-o1-mcs6` | 38 | plan 5 |
| 2 | 4 | 600 kbit/s | `ofdm-o2-mcs4` | 52 | plan 4 |
| 2 | 6 | 1200 kbit/s | `ofdm-o2-mcs6` | 54 | plan 4 |
| - | - | 50 kbit/s | `fsk` | 2 | FSK plan |

Anything else is refused with an error and **changes nothing**. For example option 2 has no MCS 3 or 5, and option 1 has no MCS 2.

### Which one?

| If you want | Choose |
| --- | --- |
| The most speed, short distances (a bench) | option 1, MCS 6 |
| A good link but a bit more reach | option 1, MCS 4 |
| More reach than option 1 | option 2 |
| The weakest, longest link of these | option 2, MCS 4 |
| To compare with the old network | `fsk` |

**Rule of thumb:** start at option 1 MCS 6 on a bench. If a node is far away or the link is poor, go to a lower MCS first (nothing else changes). Go to option 2 only if lowering the MCS is not enough, because that needs a restart.

### What the settings mean (a bit more detail)

| | Option 1 | Option 2 |
| --- | --- | --- |
| Signal width | 1094 kHz | 552 kHz |
| Channel spacing needed | 1200 kHz | 800 kHz |
| Channels | 21 | 32 |
| Reach for the same power | shorter | longer |

| MCS | How the data is packed | Speed relative to the others |
| --- | --- | --- |
| 3 | QPSK, error protection 1/2 | slowest (option 1 only) |
| 4 | QPSK, error protection 3/4 | |
| 5 | 16-QAM, error protection 1/2 | (option 1 only) |
| 6 | 16-QAM, error protection 3/4 | fastest, needs the best link |

All channels of the plan are enabled. If your region excludes some (the specification marks the last channel of each plan as not supported in its regulatory table), set the lists yourself before `interface:up` with `set NCP:UnicastChList` and `set NCP:BroadcastChList`; `get NCP:PhyProfile` then reports `custom` only if the PHY itself no longer matches, and the lists do not change that.

Choosing a mode also sets, for you: the channel plan and channel lists, the network name (`Wi-SUN OFDM`), the PAN ID (`0x0FD6`) and the TX power (-20 dBm). To change TX power afterwards use `set NCP:TXPower <dBm>`.

## 5. All commands

Always run with `sudo ./bin/wfanctl -I wfan0 ...`.

| Command | What it does | When |
| --- | --- | --- |
| `get NCP:PhyProfile` | Name of the current mode, for example `ofdm-o1-mcs6`, or `custom` if the settings match no mode. | any time |
| `get NCP:OfdmOption` | Current option: `0` = FSK (also shown for `custom`), `1` or `2`. | any time |
| `get NCP:OfdmMcs` | Current MCS, `0` for FSK or `custom`. | any time |
| `set NCP:OfdmOption <0\|1\|2>` | Choose the option. Keeps the MCS if the new option has it, otherwise takes that option's fastest. | before `interface:up` |
| `set NCP:OfdmMcs <n>` | Choose the MCS of the current option. | **before and after** `interface:up` |
| `set NCP:PhyProfile <name>` | Choose option and MCS together by name. | before `interface:up` |

**Option and MCS together**, examples:

* From FSK, `set NCP:OfdmOption 1` gives option 1 with MCS 6.
* With option 1 MCS 3 set, `set NCP:OfdmOption 2` gives option 2 MCS 6, because option 2 has no MCS 3.
* With option 1 MCS 4 set, `set NCP:OfdmOption 2` keeps MCS 4.
* MCS can never be set to a value the current option does not offer.

## 6. Error messages

A refused command **never changes anything**, so you can simply try again.

| You typed | What `wfanctl` reports | What it means |
| --- | --- | --- |
| `set NCP:OfdmOption 3` (or 4, 255) | invalid argument | No such option here. |
| `set NCP:OfdmOption abc`, `-1`, `256`, or nothing | invalid argument | Not a whole number from 0 to 255. |
| `set NCP:OfdmMcs 5` while on option 2 | invalid argument | Option 2 has no MCS 5. |
| `set NCP:OfdmMcs 4` while on FSK | invalid for current state | There is no OFDM option to set an MCS in. Run `set NCP:OfdmOption` first. |
| `set NCP:OfdmOption 2` or `set NCP:PhyProfile ...` after `interface:up` | invalid for current state | The network already runs. Restart the host to change option or profile. |
| `set NCP:PhyProfile ofdm-o3-mcs4` | invalid argument | Unknown name. |
| `set NCP:OfdmMcs <n>` on a running network, answer "busy" | a busy status | The previous change has no answer from the radio board yet. Wait a few seconds and try again. |
| `set NCP:OfdmMcs <n>` on a running network, success but `get NCP:OfdmMcs` still shows the old value | none | The radio board refused the new MCS, or has not answered. Look in the host log: `the RCP refused OFDM MCS` (refused, MCS unchanged) or no `RCP Host: OFDM MCS is now` line (no answer). |
| `set NCP:OfdmMcs <n>` with the same MCS as now | success, nothing sent | Already in use. |

**If the MCS does not change after a few seconds.** A late answer is still applied when it arrives: the node follows the radio board, whenever it answers. If `get NCP:OfdmMcs` keeps the old value and the host log has no `RCP Host: OFDM MCS is now` line, the radio board is not answering, which is a fault to look at (cable, power, the host log line `RCP Set CNF received`) before changing more nodes. After 3 seconds without an answer a new `set` is accepted again.

### Host log lines that show whether the PHY was applied

The host prints these lines when the interface comes up. Compare them first when two nodes do not hear each other. They appear in this order. The first two are in `run-host.sh` output, the border router and the router node print the same lines.

| Log line | What it tells you |
| --- | --- |
| `NET_IF_UP: phy_id=38 plan_id=5 ch0=903200 kHz spacing=1200 kHz channels=21 profile=ofdm-o1-mcs6` | What you asked for. `profile=custom` means the settings match no table mode. `phy_id=2` means the profile was not applied (FSK). |
| `PHY config: cfg_props phy_id=… plan_id=… class=… mode=… \| stack phy_id=… plan_id=… class=… mode=…` | The stack must hold what `cfg_props` says. If the two halves differ, `PHY config MISMATCH` follows and the nodes will not talk. |
| `FHSS config synced to cfg_props: chan_plan=2 … uc_mask=ff:ff:1f …` | The plan type that goes into every advertisement (2 for OFDM, 0 for FSK) and the channel mask. For option 1 the mask starts `ff:ff:1f` (21 channels). |
| `PHY_INIT -> RCP: phy_id=160 (PhyModeId 38) mod=2 opt=1 mcs=6 ch0=903200 kHz spacing=1200 kHz channels=21 …` | What the radio board is told. `phy_id` 160 / 161 is OFDM option 1 / 2. `mod=2` is OFDM, `mod=0` is FSK. |
| `RF config: OFDM phy_mode_id=38 opt=1 mcs=6 datarate=2400000 … channels=21 plan=2 plan_id=5` | What the stack derived. It must describe the same PHY as the `PHY_INIT` line above. |
| `MAC start: pan_id=0x0fd6 channel=0 of 21 coordinator=1` | The radio board refuses a channel at or above the channel count. `MAC start channel … is outside …` is printed before the refusal. |

A refusal by the radio board is printed as a warning, so it is easy to find: `RCP REFUSED set attribute 0x… (status 3)`, `RCP REFUSED MAC init`, `RCP REFUSED FH init`. After `RCP REFUSED MAC init` the MAC is not started, so nothing is sent or received. Attribute `0x1005` is `PHY_INIT`, `0x00e8` is the PHY descriptor, `0x2xxx` are the frequency hopping settings.

If the border router and the router node print different values in any line above, that line shows which setting differs.

## 7. What you need first

| Item | Requirement |
| --- | --- |
| Radio firmware | The **layered** CC1407 image (`rcp_trx`, built from `source/ti/rcp` in `loki-trx-wisun-rcp`). The default `1407_rcp` image is **FSK only**: with it an OFDM network does not form. |
| Boards | BeagleBone Black or PocketBeagle 2 for the host. Nothing is board specific: the OFDM code is in the shared host. |
| Host software | Built from the `ti-wisun-nanostack` git submodule that comes with this repository (section 8). It has the OFDM changes. The stock TI SDK does not, and it is not used. |
| Same on all nodes | The same option on every node of the network. |

`artifacts/rcp_trx.bin` is in this repository, but it has no recorded origin. Check that it is the layered build of the firmware you intend before you flash it.

## 8. Build the software

Everything is built on the PC. One command per board produces one folder you copy to the board. Both boards use the same host sources. The build starts in **FSK**, as before, and contains every OFDM mode: you switch with `wfanctl` ([commands on one page](#all-ofdm-commands-on-one-page)), so one build serves both.

### 8.1 Once per PC

* **Tools.** Ubuntu 22.04 or newer, Python 3.10 or newer, and the packages in `BEAGLEBONE_BLACK.md` section 1 (for BeagleBone Black, `gcc-arm-linux-gnueabihf`) and `POCKETBEAGLE2.md` section 1.1 (for PocketBeagle 2, `gcc-aarch64-linux-gnu`). Installing both lists is fine.
* **The Wi-SUN stack.** It is the git submodule `third_party/ti-wisun-nanostack` of this repository. There is **no TI SDK to install** and nothing to link by hand:

  ```bash
  git clone --recurse-submodules <repository-url>
  cd lprf-dallas-wisun-wfantund

  # already cloned without --recurse-submodules? run this inside the clone instead:
  git submodule update --init third_party/ti-wisun-nanostack
  ```

  `<repository-url>` is the address you clone this repository from (the same one you used to get this file).

  The build stops with this same command in its message if the submodule is empty or at the wrong commit. After a `git pull`, run `git submodule update`.
* **Network access, first build only.** The scripts download and check D-Bus 1.12.20 (both boards) and libgpiod 2.2.2 (PocketBeagle 2), and cache them in `build-<board>/dependencies/`.

### 8.2 BeagleBone Black (32-bit ARM)

```bash
python3 -I boards/beaglebone-black/scripts/build_beaglebone_black.py
```

Result: `build-beaglebone-black/beagleboneblack-build-<N>`. Defaults: `/dev/spidev0.0`, INT on P9_12 (global GPIO 60), 1 MHz. Add `--spi-device`, `--int-gpio` or `--speed` only if your wiring differs (`BEAGLEBONE_BLACK.md` section 2).

### 8.3 PocketBeagle 2 (64-bit ARM)

```bash
python3 -I boards/pocketbeagle2/scripts/build_pocketbeagle2.py \
  --spi-device /dev/spidev2.0 --int-chip 600000.gpio --int-line 85
```

Result: `build-pocketbeagle2/pocketbeagle2-build-<N>`. The three pin options are **your board's values** from `list-hw.sh` (`POCKETBEAGLE2.md` section 2.6). Without them the build still succeeds with the default pins, and the pins can be corrected in `cfg/pocketbeagle2-br.cfg` and `-rn.cfg` in the folder on the board without rebuilding.

### 8.4 For both boards

* **The folders are numbered.** Each build is `beagleboneblack-build-<N>` or `pocketbeagle2-build-<N>`: 1 for the first, then 2, 3, and so on, never overwriting one. The number starts again at 1 when all the build folders have been deleted. To choose a name yourself, add `--release <name>`. **A folder built before the option and MCS commands existed only has `NCP:PhyProfile` with one mode**, so rebuild and copy the new folder to get everything in this guide.
* **One folder serves both roles.** It holds `wisun-rcp-host-br`, `wisun-rcp-host-rn`, `wfantund` and `wfanctl`. Copy the same folder to every board of that type and run `br` on one and `rn` on the others.
* **Check the folder before you copy it:** go into it and run `sha256sum -c SHA256SUMS` (every line `OK`). `BUILD_INFO.json` records `nanostack_source` (the exact commit of the Wi-SUN stack and whether it had local changes), `phy_boot_default` (`fsk`, or `ofdm-o1-mcs6` if you built with `--ofdm-o1-mcs6`), and `phy_profiles`, which must show the seven names (`fsk` and the six OFDM modes).
* **Copy:** `scp -pr build-<board>/<folder printed by the build> <user>@<board-ip>:<destination>`. You choose the destination name; then `cd` into that folder on the board and follow the board guide from "copy to the board" (`BEAGLEBONE_BLACK.md` section 3, `POCKETBEAGLE2.md` section 3).
* **The starting mode is FSK.** You choose OFDM on the board with `wfanctl`, so you do not need a separate build. Only if your setup cannot send a `wfanctl` command before the network starts, add `--ofdm-o1-mcs6` to the build command: the node then starts in option 1, MCS 6 (the commands still work and can change it).
* **Working on the Wi-SUN stack itself:** add `--nanostack /path/to/ti-wisun-nanostack` to use a checkout of your own instead of the submodule. It is used as it is, so your changes are picked up by the next build.

## 9. Limits and known issues

* **Six OFDM modes only.** Options 3 and 4 are not offered: the Wi-SUN specification text could not be read reliably enough to be sure of their North America channel plan and mask, and a wrong mask stops a node from joining. MCS 0 to 2 are not Wi-SUN network modes and are not offered.
* **North America only** (region code `0x01`). Other regions need their own channel plan and mask.
* **The option cannot change while running**, only the MCS (section 3). There is no automatic speed choice: you pick the MCS.
* **A change while running briefly interrupts traffic** (section 3), and the first time you try it on a real network you should expect to watch for that.
* **A refused MCS change is not reported to `wfanctl`.** `set NCP:OfdmMcs` returns as soon as the request is sent; a refusal shows only in the host log (`the RCP refused OFDM MCS`), and `get NCP:OfdmMcs` keeps the old value.
* **The node follows the radio board.** The new MCS is recorded when the radio board answers, even if that is late, so the node and the radio do not drift apart.
* **TX power is -20 dBm** for every OFDM mode, a safe bench value. The radio supports -29 to +16 dBm. Raise it with `set NCP:TXPower` after choosing the mode; `get NCP:PhyProfile` then still names the mode as long as only the power changed.
* **Round-trip time does not follow the speed.** A ping's round trip is dominated by the 255 ms frequency-hopping dwell, so FSK and OFDM show about the same time for small packets. Use large packets or a shorter dwell to see the speed difference.
* **Radio firmware timing (open, firmware side).** The firmware uses FSK timing constants for OFDM (`lm_core.c`, `lm_fh.c` in `loki-trx-wisun-rcp`). For the six modes the effect is longer waits than needed, but the hopping offsets are not correct for OFDM, and more so for the slower modes. This cannot be fixed on the host.
* **Two things the changing-while-running feature assumes and nobody has measured on a board:** that a radio decodes every MCS of its option, and that frames resent after the change succeed. Test on a bench first.

## 10. For developers

### SDK changes

The Wi-SUN stack sources are edited directly in `ti-wisun-nanostack` (the submodule `third_party/ti-wisun-nanostack`); there is no patch step. The full structured log (per file and line range, the Spinel interface, how to verify) is `docs/SDK_CHANGES.md` in `ti-wisun-nanostack`. `python3 -I docs/check_sdk_changes.py --sdk <stock SDK source dir>` checks that nothing else differs from the stock SDK.

The eight files below are under `source/ti/ti_wisunfan/` in `ti-wisun-nanostack`. The BeagleBone Black and PocketBeagle 2 builds use them from there. (The `lprf-dallas-wisunfan` branch `feat/ofdm-phy-profile` is only needed for the cc13xx and Docker builds, which are unchanged.)

| File (under `source/ti/ti_wisunfan/`) | Change |
| --- | --- |
| `rcp/rcp_types.h` | `PHY_INIT` (16 bytes) gets `ofdm_option` and `ofdm_mcs` in bytes 14 and 15 (they were padding). |
| `rcp/rcp_host_helpers.c` | Shared `PHY_INIT` builder; the OFDM mapping from PhyModeID (option 1 row 5 = phy_id 160, option 2 row 6 = 161); the running-network MCS change (request, and the confirm hook that records the new MCS). |
| `rcp/rcp_host.h` | Prototype of the confirm hook. |
| `rcp/rcp_mcps_sap.c` | Calls the hook for every `CONFIG_SET` confirm. Before this change the host only logged the confirm and never read its status. |
| `ncp_interface/src/lib/spinel/spinel.h` | Vendor properties `0x3D10` (name), `0x3D11` (option), `0x3D12` (MCS). |
| `ncp_interface/src/ncp/ncp_base_mtd.cpp` | Handlers for the three properties, including the running-network MCS change. |
| `ncp_interface/src/ncp/ncp_base_dispatcher.cpp` | The dispatcher entries (kept sorted, as the table requires). |
| `apps/common/include/phy_profile.h` (new) | The mode table and the `PHY_Profile_*` functions; header only. |

Everything else is in this repository: `linux-host/apps/common/ti_wisunfan_ofdm.h` (starting values), the daemon properties (`src/ncp-spinel/SpinelNCPVendorCustom.cpp`, `src/wpantund/wpan-properties.h`) and the daemon's `third_party/openthread/src/ncp/spinel.h`. The router node reads region, class and mode from the run-time configuration instead of compile-time macros.

To add a mode later: add its PhyModeID, plan and channel mask to the table in `phy_profile.h`, and a row mapping in `rcp_host_helpers.c` if it is a new option. The firmware already accepts every option. Then add a log entry.

### How the running-network change works

1. `set NCP:OfdmMcs` is checked against the mode table (right option, MCS exists).
2. The host sends the radio board its start-up setup again, with **only the MCS byte changed** (`PHY_INIT` byte 15).
3. The radio board accepts it (it does no radio reset, but cancels the frames already queued) and answers.
4. `set` returns at once. The host does **not** wait for the answer: the command and the answer are handled by the same stack thread, so waiting would block the answer.
5. When the answer arrives, the node records the new MCS (`cfg_props`), and only the PhyModeID and the PHY operating mode list change, never the PAN ID, name, TX power or channel lists.
6. If the radio board refuses, nothing changes and the host log says so. `wfanctl` does not report it.

The firmware side needed **no change**. A dedicated firmware attribute that changes only the MCS without cancelling queued frames is possible.

### What was checked

* **Builds:** BeagleBone Black (armv7) and PocketBeagle 2 (aarch64) static builds of the border router, the router node, `wfantund` and `wfanctl`, through the real build scripts, from the `ti-wisun-nanostack` tree with no TI SDK install. Each host binary has the handlers for the three properties and the three running-network MCS functions. All checksums pass.
* **Mode table** (`phy_profile.h`): under ASan/UBSan and as C++ with `-Wpedantic`: every field of all six modes, every option and MCS change including every refusal leaving the setting unchanged, refusal when the interface is up, a custom PHY, and FSK restoring the exact starting values. `PHY_Profile_setMcsOnly` was run on both options and MCS 0 to 7 with TX power, PAN ID, name, channel lists, dwell and address deliberately changed: it writes exactly two fields and refuses FSK, a custom PHY and an MCS the option lacks without touching anything.
* **Running-network request and answer** (the real code from `rcp_host_helpers.c`, with a mock radio link): accepted, refused, a second request refused as busy with nothing sent, a confirm for another setting not completing it, the start-up confirm ignored, FSK refused, and a missing answer giving up after 3.01 s and allowing the next request. A stress run of 20000 requests with answers from another thread and random delays under ThreadSanitizer found none lost or duplicated and no data race.
* **`PHY_INIT`:** for 28 mode and role cases (FSK modes 1 to 8 and the OFDM modes, border router and router node) the start-up `PHY_INIT` is byte-identical to what the code built before the shared builder was introduced. A running-network change differs from the start-up one only in byte 15. The firmware's own validator, with its real PHY table, accepts every mode, and its own unit tests pass.
* **Daemon:** `wfantund` and `wfanctl` build; the number parser was run against 15 inputs.
* **Not checked:** the NCP handlers running in a live host application (this needs a radio board), any run on a board of the five new modes or of a change while running, whether a radio decodes every MCS of its option, the radio board's reaction to a second `PHY_INIT` under load, the SDK's own on-chip examples (which compile the same NCP file), and the origin of `artifacts/rcp_trx.bin`.
