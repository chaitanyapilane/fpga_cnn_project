# Artix-7 BRAM-connected CNN self-test

**Scope:** self-contained **proof of physical integration**, not complete
LeNet or SmallCNN FPGA inference. This optional demonstration lives on the
separate `feat/artix7-bram-selftest-20261209` branch; it does not change
the corrected accelerator core or the original `main` branch.

## What it implements

- Original corrected 4-tile `multi_top` and registered 6-stage INT8 MAC,
  with registered EDF release logic.
- Clocked on-chip **128-bit ROM reads** for each activation and weight input.
  Independent read ports are implemented as replicated, initialized ROMs.
  All 8 ROM ports are intentionally active on the same cycle.
- A compact memory image concatenating **4 outputs from LeNet L1** (10
  beats/output: 40 addresses) and **4 from SmallCNN S2** (18 beats/output:
  72 addresses). Combined depth is 112 × 128 bits *per data type*.
- Golden signed INT32 expected values copied from the original committed
  reference vectors. On-chip compare logic rejects incorrect, duplicate,
  extra, or missing results.
- `test_done`, `test_pass`, `test_fail`, `progress_a[3:0]` and
  `progress_b[3:0]` are the only visible status signals apart from
  the 100 MHz clock and active-high synchronous reset.

This eliminates the original demo's 1,024-bit-wide activation/weight
top-level interface, with the caveat that it covers a tiny representative
subset, **not** both complete CNNs. A full demonstration requires a proper
streaming or external-memory subsystem and throughput validation.

## RTL simulation in WSL/Ubuntu

From the repository root:

```bash
python3 board/artix7/bram_demo/validate_demo_mem.py
bash scripts/verify_artix7_bram_demo.sh
bash scripts/verify_artix7.sh
```

The new wrapper's simulation checks all 8 signed dot products and waits
for `test_pass`. The existing regression suite must still pass.

## Synthesis + routed OOC measurement (Vivado 2026.1)

In the Vivado Tcl Console (after copying the complete repository to
a path without spaces):

```tcl
set repo {C:/Users/Public/artix7_bram_demo}
set out {C:/Users/Public/Artix7_BRAM_Demo_Reports_v1}
set argv [list $repo $out]
set argc [llength $argv]
source "$repo/board/artix7/bram_demo/implement_bram_demo_ooc.tcl"
```

The script verifies all four `.mem` files, applies a 10 ns clock
constraint before synthesis, checks that BRAM primitives were inferred,
and creates `synth_*.txt`, `post_place_*.txt`, `post_route_*.txt`
and routed checkpoints. It does **not** create a bitstream. A new report
directory must be used for every run.

## Hardware and remaining validation

The part is XC7A100T-CSG324-1. The **part number does not establish which
development board, external clock source or reset/LED pin mappings** are
physically connected. A complete board-specific XDC file is required before
bitstream generation. Confirm the exact board manufacturer/model and its
pinout first. Then map `clk`, `rst`, the three status pins and any desired
progress LEDs to verified board pins, and specify their I/O standards and
configuration voltage. Rerun full non-OOC synthesis, placement/routing and
timing before writing a bitstream.

Clock timing inside this OOC demo is only a preliminary measurement:
no real clock-pin `HD.CLK_SRC`, external I/O paths, or board constraints
have yet been modeled. Treat all results as **core-only** until a constrained
board implementation is verified.
