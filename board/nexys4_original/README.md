# ORIGINAL Digilent Nexys 4 (2013, non-DDR) — FPGA CNN demo

This directory is the **correct physical pinout** for the board labeled
**"NEXYS4"** in the user's photo. It is **not** the Nexys4 DDR board or
the Nexys A7. Digilent's official master constraints for Nexys 4 rev B:
https://github.com/Digilent/digilent-xdc/blob/master/Nexys-4-Master.xdc

## Hardware compatibility

| Signal | Original Nexys 4 pin | Newer Nexys A7 pin |
|--------|----------------------|--------------------|
| 100 MHz clock | E3 | E3 |
| CPU RESET, active low | C12 | C12 |
| LED0 | **T8** | H17 |
| LED1 | **V9** | K15 |
| LED2 | **R8** | J13 |
| LED3 | **T6** | N14 |
| USB UART TX from FPGA to PC | D4 | D4 |

The previous `board/nexys_a7/nexys_a7_demo.xdc` **must not be used**
with the pictured original Nexys 4 board. Some of the incorrect LED
pins are wired to the original board's external CellularRAM. That
could drive unrelated memory signals. Use this directory's XDC instead.

The original Nexys 4 still uses FPGA part `xc7a100tcsg324-1`,
so the existing CNN MAC and EDF RTL are unchanged.

## Get the board-specific source on Windows

The branch is `feat/original-nexys4-board-20261210`.
Put its repository contents into:
`C:\Users\Public\artix7_nexys4_original`.

Generate the exact original L1/S2 operands (requires the original
`tb/*.mem` datasets):

```powershell
cd C:\Users\Public\artix7_nexys4_original
py -3.12 board\nexys_a7\generate_demo_rom.py
```

The name `board/nexys_a7` remains for shared, board-independent
ROM generation and datapath RTL. We do **not** rename the source files
or modify the verified quantized workload. Only the physical
pin constraints and build script differ for the original board.

## Build on Vivado 2026.1 (Tcl Console)

```tcl
catch {close_sim}
catch {close_design}
catch {close_project}

set repo {C:/Users/Public/artix7_nexys4_original}
set out {C:/Users/Public/Nexys4_Original_CNN_Build_v1}
set argv [list $repo $out]
set argc [llength $argv]
source "$repo/board/nexys4_original/build_bitstream.tcl"
```

`out` must point to a brand-new directory. The build imports
`rtl/pe_array/tile.v`,
`rtl/top/multi_top.v`,
`board/nexys_a7/nexys_a7_cnn_demo.v`, and
`board/nexys_a7/generated/demo_rom_lanes.v`. The board-dependent
constraints come from **`board/nexys4_original/nexys4_original_cnn_demo.xdc`**.

If synthesis, route, timing or DRC fail, there is no verified bitstream;
retain the generated report and share the first Vivado ERROR.

On success the new board-specific output is:
`C:/Users/Public/Nexys4_Original_CNN_Build_v1/nexys4_original_cnn_demo.bit`.

The prior Nexys A7 bitstream success and +0.105 ns WNS are **not**
a measured result for this new Nexys 4-specific placement and routing.

## Program and validate hardware

1. Connect the Nexys4 USB PROG/JTAG micro-USB to the PC; select USB
   power on the board's power jumper if running from USB; switch power
   ON. Check the board/manual for available power modes.
2. Vivado Hardware Manager → Open Target → Auto Connect → select the
   discovered `xc7a100t_0` device → Program Device with the
   **newly created** `nexys4_original_cnn_demo.bit`.
3. Run Windows host verification:

   ```powershell
   py -3.12 -m pip install pyserial
   cd C:\Users\Public\artix7_nexys4_original
   py -3.12 board\nexys_a7\verify_uart.py --list
   py -3.12 board\nexys_a7\verify_uart.py --port COM6
   ```

   Replace `COM6` with the actual USB UART port. Press and release
   the CPU RESET button after starting the host verifier.

4. Expected only after successful physical readback:
   `PASS: 1280/1280 real FPGA CNN outputs match ...`

LED0 heartbeat, LED1 active UART, LED2 all 1280 outputs captured,
LED3 timeout/error. The host rather than LED2 checks actual golden
bit-exact values.

## Verification status

- Existing CNN RTL regression and full binary UART simulation PASS
  on GitHub Actions using the common, board-independent source.
- The prior `nexys_a7` full-chip bitstream was successfully built
  for **different pin constraints**, not for this photographed board.
- Original Nexys4 XDC pin mapping verified against Digilent Rev B
  reference; a **new** Vivado build and actual hardware run are needed.
- This runs the LeNet L1 and SmallCNN S2 **layer workloads**, not
  complete fully configurable end-to-end trained classifiers.

Keep the older board bitstream for archival comparison; do not program
it on the original Nexys4.
