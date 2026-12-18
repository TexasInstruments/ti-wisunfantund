# BeagleBone Black to CC1407 SPI wiring (Early Access)

> **Early access only. Not for production use.** CC1407 support is still in development and is being improved continuously. Existing CC13xx support is unaffected.

> **Commands and OFDM.** This page covers wiring only. After wiring, use [BEAGLEBONE_BLACK.md](BEAGLEBONE_BLACK.md) to build and run. OFDM commands are in the [OFDM guide](../OFDM_GUIDE.md) and all other commands in [`ti_wisun_commands.md`](../../ti_wisun_commands.md). OFDM works only with a CC1407 RCP on a BeagleBone Black or PocketBeagle 2 host.

This is part of step 3 in the main [README](../../README.md). Wire the boards here, then continue with [BEAGLEBONE_BLACK.md](BEAGLEBONE_BLACK.md).

Use the **P9 header** on BeagleBone Black and the IC DIO signals listed below. BeagleBone Black is the SPI master; the IC is the SPI slave.

## Connections

| Signal | BeagleBone Black P9 header pin | IC signal | Direction |
| --- | --- | --- | --- |
| Power supply, 3.3 V | **P9_3 or P9_4** (DC_3.3V) | **3V3** | BeagleBone Black → IC |
| Interrupt, active low | **P9_12** | **SPI_INT** | IC → BeagleBone Black |
| SPI clock | **P9_22** | **SCLK** | BeagleBone Black → IC |
| Chip select | **P9_17 ** | **CS_N** | BeagleBone Black → IC |
| MOSI / PICO | **P9_18** | **PICO** | BeagleBone Black → IC |
| MISO / POCI | **P9_21** | **POCI** | IC → BeagleBone Black |
| Reset, active low | **P9_23** (GPIO1_17, global GPIO 49) | **RESET_N** | BeagleBone Black → IC |
| Common ground | **P9_1 or P9_2** | **GND** | Common reference |

### Power

Power the radio board from the BeagleBone Black 3.3 V rail (P9_3 or P9_4, ground on P9_1 or P9_2).

> **Recommendation:** power the radio board from the host (the BeagleBone Black 3.3 V supply above), not from an external debugger. A debugger supply that is switched on or off independently of the BeagleBone Black can drive SPI and INT signals into an unpowered board and cause unreliable SPI operation. With a single supply from the host, both boards power up and down together.

- The BeagleBone Black 3.3 V rail (P9_3, P9_4) is limited to about 250 mA in total. Confirm that the radio board stays within this budget.
- If you use a debugger for flashing, disconnect its target power (VTref/3V3 output) from the radio board during normal operation, and keep only its ground connected if it is still attached.


## Before powering on

- Confirm the actual IC DIO locations on your board schematic. DIO numbers are not physical board-header pin numbers.
- Verify compatible I/O voltages. BeagleBone Black digital pins use 3.3 V and are **not 5 V tolerant**.
- Connect ground and use short signal wires. Do not drive either board's I/O while it is unpowered.
- Connect ground first, then the 3.3 V supply from P9_3 or P9_4. Do not power the radio board from both the BeagleBone Black and an external debugger at the same time.

## Required configuration

- SPI0 pins must be configured for SPI, and P9_12 for GPIO input (kernel 4.x: `config-pin P9_12 gpio_pu`; kernel 6.x: see [BEAGLEBONE_BLACK.md](BEAGLEBONE_BLACK.md)). The RCP drives INT itself, so the pull-up only matters when nothing is connected.
- P9_23 as GPIO output for RESET_N (kernel 4.x: `config-pin P9_23 gpio`; kernel 6.x: nothing to do), see [BEAGLEBONE_BLACK.md](BEAGLEBONE_BLACK.md), section 4.

See [BEAGLEBONE_BLACK.md](BEAGLEBONE_BLACK.md) for build and run steps. Correct wiring alone does not establish chip-ready timing or reliable SPI operation.
