# Artix-7 XC7A100T correction and validation record

This document applies to branch `fix/artix7-registered-mac-20261209`.
The original `main` history and any Ubuntu-only development commits are unchanged.

## Diagnosis of original three-stage RTL (Vivado 2026.1)

User-supplied synthesized, out-of-context timing report, 100 MHz target:
- WNS -9.216 ns; TNS -620.595 ns; 133/1338 failing endpoints.
- Worst stage: `tl[0].u/p_reg[15][0]` -> `tl[0].u/sum_reg[19]`.
- Data path delay 19.241 ns, 34 logic levels (19 CARRY4 + 15 LUTs).
- Resources: 5,561 slice LUTs, 1,670 flip-flops, four DSP48E1,
  zero BRAM. OOC clock applied after synthesis in that old run.
- 1,025 input ports and 240 output ports lacked I/O delay constraints.
  No top-level physical board wrapper or external-memory implementation
  was included in this measurement.

## Corrective changes in this branch

- Replaced one-clock serial 16-product reduction with four **registered**
  reduction layers. Signed INT8 products and signed accumulation preserved.
- The N=16 tile has six registered stages (multiply, reduce x4, accumulate);
  input beat throughput remains one per clock.
- First/last/valid control is pipelined with data.
- Updated `pe_array` owner change protection for the longer pipeline.
- Added a DSP inference hint for each registered 8x8 signed product; the actual
  Vivado DSP count must still be verified.
- Extended testbench drain times, made failure cases fatal, checked an
  additional long-beat case, and checked signed MAC/reset behavior.
- Added full regression script and independent golden-vector verifier;
  removed tracked stale simulation binaries; added CI and a clean OOC Tcl flow.
- Historical Yosys and Vivado baselines are **not** automatically valid for
  the new RTL or for another FPGA device.

## Verification results (GitHub Actions, Dec. 9 2026)

The regression suite passed:
- Tile: 20/20 signed-INT8 outputs bit-exact.
- PE array: all four tiles bit-exact; owner changes refused while busy.
- Conv1: 3456/3456 outputs against exported reference.
- 64-beat output edge case: one output with correct tag and signed sum.
- Multi-network EDF: 1024/1024 LeNet and 256/256 SmallCNN results correct.
  Makespan 3721 cycles; LeNet latency 2572 (<3000 deadline);
  SmallCNN latency 3720 (<4000 deadline).
- Static 2+2: 1280/1280 bit-exact; LeNet deadline expectedly missed.
- Behavioral multi-controller: 1280/1280 bit-exact.
- Nine additional exported layer datasets: all outputs bit-exact.
- Python syntax and pure-Python golden-vector consistency checks pass.
- Yosys `synth_xilinx` structural synthesis passes with 0 problems;
  approximate synthesized counts: 72 DSP48E1, 1,178 FDRE, 240 CARRY4,
  and 920 LUT1..6. These are **not** post-route Vivado results.
- Yosys-generated IBUF/OBUF counts come from wide top-level module ports,
  not a usable Nexys 4 pinout.

## Repeat in Ubuntu without modifying existing work

```bash
cd ~/fpga_cnn_project
git fetch origin
git worktree add --detach ~/fpga_cnn_artix7_fixed origin/fix/artix7-registered-mac-20261209
cd ~/fpga_cnn_artix7_fixed
python3 scripts/validate_golden.py
bash scripts/verify_artix7.sh
```

If `~/fpga_cnn_artix7_fixed` already exists, enter that folder rather than
running `git worktree add` again.

## Vivado 2026.1 — clean 100 MHz OOC synthesis

Copy this corrected project into Windows, for example:
```bash
mkdir -p "/mnt/c/Users/chaitanya pilane/Downloads/fpga_cnn_artix7_fixed"
cp -a ~/fpga_cnn_artix7_fixed/. "/mnt/c/Users/chaitanya pilane/Downloads/fpga_cnn_artix7_fixed/"
```

In the Vivado Tcl Console (not PowerShell):
```tcl
set repo {C:/Users/chaitanya pilane/Downloads/fpga_cnn_artix7_fixed}
set out {C:/Users/chaitanya pilane/Downloads/Artix7_Corrected_Reports_v1}
set argv [list $repo $out]
set argc [llength $argv]
source "$repo/board/artix7/synth_ooc.tcl"
```

This script applies `artix7_ooc.xdc` before synthesis, runs `synth_design
-mode out_of_context`, and writes reports and a synthesized checkpoint. It
intentionally refuses to reuse an output directory.

## Outstanding items: DO NOT claim a completed FPGA board implementation

1. Obtain new Vivado 2026.1 synthesis timing/utilization and report
   the inferred DSP/LUT utilization for the revised RTL.
2. Build an appropriate Nexys 4 board wrapper, memory interface and physical
   XDC pin constraints (there are more top-level data ports than board pins).
3. Run place, route, DRC and post-route timing. Record WNS >=0 ns,
   TNS=0 and no unconstrained relevant internal paths at 100 MHz.
4. Verify full implementation against the integer model on physical hardware
   if board-level inference is intended.
5. The `main` branch and the user's extra Ubuntu-only commits have not been
   rewritten or silently merged into this correction branch.

No final Artix-7 bitstream or 100 MHz hardware timing pass is claimed.
