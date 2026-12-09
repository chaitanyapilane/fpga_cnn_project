# Nexys A7-100T / Nexys 4 DDR — actual FPGA CNN result-stream demo

This branch extends the already verified 100 MHz `multi_top` core with a
**real I/O-constrained, on-chip-ROM-fed board top**. It is meant for the
Digilent **Nexys A7-100T or Nexys 4 DDR** with
`xc7a100tcsg324-1` (not for a different Artix-7 pinout).

## What is implemented

- Four independent synchronous on-chip BRAM ROM banks, each 3,712
  packed 256-bit beats = **14,848** total operand beats.
- Real original signed INT8 `L1_a/w.mem` (LeNet) and `S2_a/w.mem`
  (SmallCNN) quantized operand data. The generator predicts the
  previously verified deterministic EDF issue schedule. It **never**
  precomputes FPGA output values.
- Existing dynamic EDF dispatch, four INT8 MAC tiles, tag FIFO,
  real 100 MHz clock, physical pushbutton reset.
- Four independent BRAM result buffers (320 tag/value pairs per tile).
- UART sends **all 1,280 32-bit compute results** to the host,
  which verifies them against the original `L1_exp.mem` and
  `S2_exp.mem` golden vectors, including duplicates/missing tags.
- LED[0] heartbeat; LED[1] UART activity; LED[2] all results
  captured; LED[3] timeout / ROM exhausted / buffer overflow.

**Scope**: This is a full *two-layer workload FPGA demonstration*
(LeNet L1 + SmallCNN S2), **not a fully compiled multi-layer LeNet
or SmallCNN inference engine**. The operand ROMs are preloaded at
bitstream generation, not an arbitrary host-programmable input stream.
Actual board functionality must be verified with the host program.

## 0. Supported hardware and requirements

- Digilent Nexys A7-100T or Nexys 4 DDR.
- Vivado 2026.1 with device `xc7a100tcsg324-1` support.
- Python 3.12 on Windows (or Python 3 on Linux).
- USB cable connected to Nexys USB-UART/JTAG port and the actual board.
- Digilent official pin file: https://github.com/Digilent/digilent-xdc/blob/master/Nexys-A7-100T-Master.xdc

The two boards share the applicable pinout according to Digilent.
Other board models require their own XDC and validation.

## 1. Generate operand ROMs (do this before Vivado)

For example, with repo at `C:\Users\Public\artix7_nexys_demo`:

```powershell
cd C:\Users\Public\artix7_nexys_demo
py -3.12 board\nexys_a7\generate_demo_rom.py
```

Expected:
- per-lane ROMs of 3,712 256-bit words;
- `board/nexys_a7/generated/lane0_rom.mem` through
  `lane3_rom.mem`;
- generated Verilog `demo_rom_lanes.v`;
- per-lane schedule traces for independent simulation tests.

**Memory cost**: 3,801,088 bits of packed activation+weight ROM;
Xilinx block RAM use is expected to be near the XC7A100T limit.
The *actual* mapped RAMB18/RAMB36 and post-route timing must
be read from Vivado; do not assume that it fits.

## 2. Build complete full-chip FPGA .bit file in Vivado

Run the following inside Vivado's **Tcl Console**:

```tcl
set repo {C:/Users/Public/artix7_nexys_demo}
set out {C:/Users/Public/Nexys_A7_CNN_Build_v1}
set argv [list $repo $out]
set argc [llength $argv]
source "$repo/board/nexys_a7/build_bitstream.tcl"
```

Use a new output directory on each attempt; the script preserves old
checkpoints/reports. The flow is synthesis, opt, place, phys-opt,
route, timing, DRC, and **only after positive timing**
`write_bitstream`. Its final target is
`$out/nexys_a7_cnn_demo.bit`.

**Not guaranteed**: Vivado route or bitstream will succeed. This RTL
cannot be compiled by our CI because Vivado is not installed there.
If BRAM utilization, DRC, placement, or post-route timing fails,
the script stops; share the actual tool error and reports.

## 3. Program an actual compatible board

In Vivado Hardware Manager:
- Open Hardware Manager -> Open Target -> Auto Connect.
- Select `xc7a100t_0`, then Program Device.
- Choose `nexys_a7_cnn_demo.bit` from the successful run.

Do not use the old `multi_top` OOC routed DCP as a board bitstream.

## 4. Receive and verify all results over USB-UART

```powershell
py -3.12 -m pip install pyserial
cd C:\Users\Public\artix7_nexys_demo
py -3.12 board\nexys_a7\verify_uart.py --list
py -3.12 board\nexys_a7\verify_uart.py --port COM6
```

Replace COM6 with the enumerated USB-UART port. Once the program
is listening, press the **CPU RESET** button on the Nexys board.
After running the 100 MHz CNN workload, the FPGA transmits:

```
CNNA7\n
<1280 binary records; 6 bytes each>
END!\n
```

Each record is `<uint16 tag LE><int32 signed result LE>`.
The verifier checks every tag, every signed output value, exact
counts and duplicate outputs. Only a full bit-exact match prints
**PASS**. The UART output is binary: do not expect a readable
string in a normal terminal beyond the header/footer.

## 5. Software RTL regression (without board)

CI workflow `nexys-a7-demo.yml` executes:

```bash
python3 board/nexys_a7/generate_demo_rom.py
cd board/nexys_a7/generated
iverilog -g2012 -s nexys_a7_demo_tb -o nexys_demo.vvp \
  ../../../rtl/pe_array/tile.v ../../../rtl/top/multi_top.v \
  ../nexys_a7_cnn_demo.v demo_rom_lanes.v ../nexys_a7_demo_tb.v
vvp nexys_demo.vvp
```

The test checks the actual EDF address stream against the generator
trace, all 1,280 bit-exact outputs and a UART header.

## Validated local Vivado 2026.1 full-chip implementation (Dec. 9, 2026)

User-provided complete console log confirms the **Nexys A7 full-chip**
`nexys_a7_cnn_demo` ran `synth_design`, `opt_design`,
`place_design`, `phys_opt_design`, `route_design`,
`report_timing_summary`, `report_drc` and
`write_bitstream` successfully on `xc7a100tcsg324-1` at
a 10.000 ns clock period.

- **Build v1**: routed setup WNS +0.090 ns; bitgen completed.
- **Build v2**: routed setup WNS +0.105 ns;
  route-estimated hold WHS +0.011 ns; setup TNS 0;
  hold THS 0; zero unrouted or partially routed nets;
  bitstream-generation prerequisite DRC **0 errors**.
- Synthesis of the full-chip design inferred 112 RAMB36E1 and
  92 DSP48E1 cells (roughly 83% of 135 BRAM tiles and 38% of
  240 DSP blocks); obtain *routed* utilization from the saved
  `post_route_utilization.txt` before publishing a final utilization claim.
- v2 resulting file (confirmed by user's **local** Vivado log,
  not uploaded as binary):
  `C:/Users/Public/Nexys_A7_CNN_Build_v2/nexys_a7_cnn_demo.bit`.
  The adjacent `routed.dcp`, `post_route_timing.txt`,
  `post_route_drc.txt`, `methodology.txt` were also generated.

**No FPGA hardware programming or physical UART readback has
been demonstrated**. The full board pin timing, unconstrained
paths, timing exceptions and methodology violations should be
audited from the generated reports. Timing margin is narrow;
the positive WNS applies to the reported constraints.
Do not mark the hardware test COMPLETE or merge the draft PR
until actual target board type is verified and the Windows
serial verifier prints all 1280 outputs bit-exact with zero errors.

## Precise verification status

1. **Verified previously:** standalone multi_top OOC synthesis, route
   and +0.420 ns routed WNS at 100 MHz; bit-exact RTL simulations.
2. **New implementation:** board-specific wrapper, ROM dataset
   preprocessor, UART, host verifier, FPGA XDC and build flow.
3. **Verified Dec. 9, 2026 on user's machine:** Vivado full-chip
   route WNS +0.105 ns at 100 MHz, 0 route errors, bitgen DRC
   0 errors, and a generated .bit file in local build v2.
4. **Still pending:** review the generated detailed timing/methodology
   reports, verify actual Digilent board variant, program the FPGA,
   and independently validate all 1280 physical UART results.

Do not confuse the earlier OOC timing closure with final full-chip
closure: very high BRAM utilization and memory routing can change
timing and board feasibility significantly.
