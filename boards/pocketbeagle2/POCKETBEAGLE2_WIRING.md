# PocketBeagle 2 to CC1407 / CC13xx RCP SPI wiring (Early Access)

> **Early access only. Not for production use.** PocketBeagle 2 support is new and has not been qualified on hardware. Existing BeagleBone Black and CC13xx support is unaffected.

> **Commands and OFDM.** This page covers wiring only. After wiring, use [POCKETBEAGLE2.md](POCKETBEAGLE2.md) to build and run. OFDM commands are in the [OFDM guide](../OFDM_GUIDE.md) and all other commands in [`ti_wisun_commands.md`](../../ti_wisun_commands.md). OFDM works only with a CC1407 RCP on a BeagleBone Black or PocketBeagle 2 host.

This is the wiring step for the PocketBeagle 2 flow in [POCKETBEAGLE2.md](POCKETBEAGLE2.md). The PocketBeagle 2 is the SPI master and the RCP is the SPI slave.

## Connections

PocketBeagle 2 uses the **P1** header for SPI2 and the reset line, and the **P2** header for the interrupt line. All PocketBeagle 2 header signals are **3.3 V and not 5 V tolerant**.

| Signal | PocketBeagle 2 pin | SoC signal | RCP signal | Direction |
| --- | --- | --- | --- | --- |
| Power Supply | **P1.14** | 3V3 | 3V3 | PocketBeagle 2 → RCP |
| SPI clock | **P1.08** | SPI2_CLK | SCLK | PocketBeagle 2 → RCP |
| Chip select 0 | **P1.06** | SPI2_CS0 | CS_N | PocketBeagle 2 → RCP |
| MOSI / PICO | **P1.12** | SPI2_D1 | PICO | PocketBeagle 2 → RCP |
| MISO / POCI | **P1.10** | SPI2_D0 | POCI | RCP → PocketBeagle 2 |
| Interrupt, active low | **P2.03** | GPIO0_85 | SPI_INT | RCP → PocketBeagle 2 |
| Reset, active low | **P1.20** | GPIO0_50 | RESET_N | PocketBeagle 2 → RCP |
| Common ground | **P1.15 or P1.16** | GND | GND | Common |

These match the overlay in [`overlays/k3-am62-pocketbeagle2-wisun-rcp-spi2.dtso`](overlays/k3-am62-pocketbeagle2-wisun-rcp-spi2.dtso). The overlay configures the pins; wiring alone is not enough.

### Before you trust the table

- **Check the pinout once against the BeagleBoard documentation.** The table above follows the BeagleBoard.org PocketBeagle 2 expansion page ([P1 and P2 header tables](https://docs.beagleboard.org/boards/pocketbeagle-2/04-expansion.html)). BeagleBoard's own SPI2 overlay comments label P1.06 and P1.08 the other way round from that page, while using the same pad registers as this overlay. If your measurements show clock and chip select swapped, trust the board and tell us.
- **Some header pins are wired to two SoC balls.** Only one may be driven at a time. The overlay parks the unused ones; do not load another overlay that uses P1.06, P1.10, P1.12, P1.20 or P2.03 at the same time.
- **Confirm the RCP's own pins.** DIO numbers on the RCP board are not header pin numbers. Check the schematic of your RCP board for SCLK, CS_N, PICO, POCI and SPI_INT.

## Choosing a different INT pin

INT can be any free PocketBeagle 2 GPIO. Edit the overlay (and its pad line) to match, then tell the host which chip and line to use:

- in `cfg/pocketbeagle2-br.cfg`: `int-chip` and `int-line`, or
- on the command line: `sudo scripts/run-host.sh br --int-chip 600000.gpio --int-line 85`

The header tables in the BeagleBoard documentation give each pin as `GPIOx_y`. On AM62x that means chip `main_gpio<x>` and line `y`. The chip label for `main_gpio0` is `600000.gpio` and for `main_gpio1` it is `601000.gpio`. Always confirm with `scripts/list-hw.sh` on the board, because the label is what the host matches, not the `gpiochipN` number.


## Before powering on

- Verify I/O voltages. PocketBeagle 2 digital pins are 3.3 V and **not 5 V tolerant**. Do not apply voltage to any PocketBeagle 2 pin while the board is unpowered.
- Connect ground first and use short signal wires. Keep SPI wires short at 1 MHz and above.
- Power the radio board through its approved supply. This table does not prescribe a power connection between the boards.
- Disconnect other capes that use SPI2 or these header pins.

## Required configuration

- The overlay in `boards/pocketbeagle2/overlays/` must be compiled and enabled (POCKETBEAGLE2.md Part 2, steps 2.3 and 2.4), so that `/dev/spidevB.C` exists for SPI2.
- INT is an input with pull-up. The host requests falling-edge events on it.

Correct wiring does not establish chip-ready timing or reliable SPI operation. See [POCKETBEAGLE2.md](POCKETBEAGLE2.md) for build and run steps.
