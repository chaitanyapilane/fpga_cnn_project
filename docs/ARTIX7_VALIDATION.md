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

## Second Vivado 2026.1 OOC synthesis (Dec. 9, 2026)

The user provided a second set of Vivado reports for the six-stage MAC
revision **before** registered release-time dispatcher optimization. These
reports are for `xc7a100tcsg324-1` under a 10.000 ns clock.

| Metric | Original three-stage | Registered six-stage |
|---|---:|---:|
| WNS (ns) | -9.216 | -1.199 |
| TNS (ns) | -620.595 | -42.038 |
| Failing endpoints | 133 | 55 |
| Slice LUTs | 5,561 | 504 |
| Slice registers | 1,670 | 583 |
| DSP48E1 | 4 | 96 |
| BRAM tiles | 0 | 0 |

The original 34-level `p_reg -> sum_reg` carry path has disappeared from
the worst-path list. The new worst path is `now_reg[2]` to `cbeat_reg[15]/R`
via the serial four-tile EDF arbitration. Its estimated synthesized data
path is 10.558 ns (routing 7.568 ns, logic 2.990 ns) and WNS is -1.199ns.

To remove the `now` counter comparator from that critical path, commit
`68702f2` introduces registered `readyA` and `readyB` dispatch
eligibility flags while preserving the original release cycles and EDF
priority. Testbenches assert no dispatch occurs before its arrival cycle,
including parameterized 0/1/staggered release times.

The **registered-dispatcher** revision was subsequently rerun in Vivado.
The third clean synthesis meets the specified **100 MHz post-synthesis
internal clock timing** constraint. Final physical place-and-route/board
implementation is still required before claiming actual FPGA timing closure.

## Third Vivado 2026.1 OOC synthesis — registered EDF dispatcher (Dec. 9, 2026)

User-supplied reports from Vivado 2026.1 for `xc7a100tcsg324-1` at
10.000 ns clock period (`Artix7_Reports_v3`):

| Metric | Original 3-stage | Six-stage v2 | Registered EDF v3 |
|---|---:|---:|---:|
| Setup WNS (ns) | -9.216 | -1.199 | **+0.109** |
| Setup TNS (ns) | -620.595 | -42.038 | **0.000** |
| Setup failing endpoints | 133 | 55 | **0 / 5503** |
| Worst hold slack (ns) | 0.237 | 0.202 | **+0.202** |
| Slice LUTs | 5561 | 504 | **521** |
| Slice registers | 1670 | 583 | **584** |
| DSP48E1 | 4 | 96 | **96** |
| Block RAM tiles | 0 | 0 | **0** |

Vivado reports: "All user specified timing constraints are met."
The registered eligibility change removed the prior `now_reg` to
`cbeat_reg` worst path. New worst path is
`cbeat_reg[2]/C` -> `m_addr1__2/A[2]` (DSP48E1),
through address-generation combinational logic; 10 logic levels,
9.445 ns estimated data delay (2.486 ns logic, 6.959 ns estimated
route). The small +0.109 ns margin is **not** a routed timing guarantee.

Unchanged constraints/limitations: 1,025 input ports without input
delay and 240 output ports without output delay in this standalone
OOC core. DRC contains 229 **warnings**, not fatal violations:
CFGBVS-1 (1), DPIP-1 (188), DPOP-1 (4), DPOP-2 (36).
The wide top-level ports are not bonded to physical device pins;
no realistic on-board activation/weight memory interface, constraints
or post-route bitstream is included. DSP/other resource inference is
Vivado 2026.1 and specific to this OOC configuration.

Next steps: use a realistic block-memory or streamed board wrapper
and physical XDC, run fully constrained place and route, and compare
post-route WNS/TNS and exact inference against test vectors.

The OOC report still contains 1,025 ports with no input delay and 240
ports without output delay. DRC: 229 warnings (CFGBVS-1:1, DSP input
pipelining DPIP-1:188, DSP output pipelining DPOP-1:4, DPOP-2:36);
these are not 229 fatal errors and must be evaluated in the context of
a real board-level integration.

## Open complete corrected RTL project in Vivado 2026.1

Use `board/artix7/create_vivado_project.tcl` to create an ordinary
browsable GUI project with all six RTL sources, all Verilog testbenches,
and the full `tb/*.mem` golden-vector datasets. It selects the
synthesizable `multi_top` as design top and `multi_top_tb` as
simulation top, and stages memory files into the XSim work directory
so the existing $readmemh("tb/...") calls find them.

In Ubuntu, update the corrected GitHub branch safely and copy to
`C:/Users/Public/artix7_vivado_full` on Windows.

In Vivado's Tcl Console, from a new session (a new output directory
must not already exist):

```tcl
set repo {C:/Users/Public/artix7_vivado_full}
set project_dir {C:/Users/Public/FPGA_CNN_Vivado_Project_v1}
set argv [list $repo $project_dir]
set argc [llength $argv]
source "$repo/board/artix7/create_vivado_project.tcl"
launch_simulation -mode behavioral
run all
```

This project includes the *full FPGA RTL source hierarchy* and the
selected golden-vector simulation. Python model/training files are
preserved in the repository but are not Vivado synthesizable RTL.

**Do not run an ordinary full-chip bitstream implementation of
`multi_top`:** the activation/weight and result buses outnumber
physical pins. For a proper accelerator *OOC* place-and-route study,
use `implement_ooc.tcl` in a separate fresh run, then optionally
`open_checkpoint` on `artix7_post_route.dcp` for the device view.
This does not produce a valid board bitstream or connect external
signals. Full board use requires a memory interface, specific board
XDC and host communication/verification.

## Repeatable post-synthesis **OOC** physical implementation

The included script `board/artix7/implement_ooc.tcl` calls the checked
100 MHz `synth_ooc.tcl` first, then runs `opt_design`,
`place_design`, `phys_opt_design`, and `route_design`.
It records stage checkpoints and post-opt/post-place/post-route
timing, utilization, route status and DRC reports.

Use the latest corrected branch on the Windows machine. In the
Vivado Tcl Console run:

```tcl
set repo {C:/Users/Public/artix7_impl_v4}
set out {C:/Users/Public/Artix7_Impl_Reports_v1}
set argv [list $repo $out]
set argc [llength $argv]
source "$repo/board/artix7/implement_ooc.tcl"
```

Do not reuse `out`; the script refuses an existing output directory.
If the flow fails, record the stage/error from the console and preserve
the output folder for diagnosis rather than suppressing errors.

**This is OOC module implementation only.** It does not instantiate
physical memory, UART/AXI, or valid FPGA pin assignments for the
wide `m_a`, `m_w`, `m_addr` and result interfaces. Outputs are
a timing study and placed/routed checkpoint for this artificial
OOC design, **not a board-programmable bitstream**. Relevant I/O
delays and interface requirements must be included in any integrated
board timing claim. Routed setup WNS must be nonnegative for the
fully constrained design before claiming final 100 MHz closure.

## Verified physical **out-of-context** implementation (user reports, Dec. 9, 2026)

Vivado 2026.1, part `xc7a100tcsg324-1`, clock `core_clk` 10.000 ns,
routed checkpoint `C:/Users/Public/Artix7_Impl_Reports_v2/artix7_post_route.dcp`.
The following values were checked against the uploaded original stage reports:

| Stage | Setup WNS (ns) | Hold WHS (ns) | Setup failing endpoints |
|---|---:|---:|---:|
| Synthesis | +0.109 | +0.202 | 0 |
| `opt_design` | +0.108 | +0.202 | 0 |
| `place_design` | +0.540 | +0.083 | 0 |
| `phys_opt_design` | +0.540 | +0.083 | 0 |
| `route_design` | **+0.420** | **+0.058** | **0 / 5,512** |

Post-route setup TNS=0.000 ns, hold THS=0.000 ns, worst pulse-width
slack +3.750 ns and no failing endpoints. The routed internal
worst-setup path is `cbeat_reg[2]/C` (FDRE) to
`tl[3].tq_reg_0_7_6_11/RAMA/WE` (RAMD32).
Path delay 8.963 ns: 2.962 ns logic (33.0%) and 6.001 ns
routed interconnect (67.0%); 12 logic levels.

Post-route fabric resources: 501 LUTs (0.79%), 594 slice registers
(0.47%), 96 DSP48E1 (40.0%), 0 BRAM tiles, 195 occupied slices
(1.23%). The tag queue uses distributed RAM, not BRAM.

Routing status: 4,207/4,207 *routable* nets fully routed, zero
routing-error nets; 6,200 logical nets total, of which 1,993 do
not need routing (including 1,262 implicitly routed ports).
This is valid core OOC routing, not evidence that all top-level
I/O signals were connected to FPGA package pins.

Post-route DRC: **199 warnings** and no report-listed errors.
CFGBVS-1 x1, DPIP-1 x189, DPOP-1 x4, DPOP-2 x4, RTSTAT-10 x1.
RTSTAT-10 says 236 top-level output net bits have no routable
loads: `m_addr[55:0]`, `res_tag[47:0]`,
`res_val[127:0]`, `res_valid[3:0]`.
Also, `check_timing` reports 1,025 top-level inputs without
input delays and 240 top-level outputs without output delays.
OOC clock source/partition pin information was not supplied in
this flow, so board-level clock-skew and interface timing cannot
be certified.

**Validated conclusion:** The isolated accelerator successfully
placed and routed and satisfied the reported **internal** 100 MHz
timing constraints, with +0.420 ns post-route WNS. This is not
a full board timing closure, a usable bitstream or a tested CNN
hardware inference. The real next milestone is board-wrapper
integration with a concrete activation/weight memory/streaming
interface and proper board-specific clock, I/O and timing
constraints, followed by fully constrained route and hardware
testing.

## Outstanding items: DO NOT claim a completed FPGA board implementation

1. **Completed:** Vivado 2026.1 synthesized 100 MHz clock constraint;
   report WNS +0.109ns and TNS 0.000ns, 521 LUT, 584 FF, 96 DSP48E1.
2. Build an appropriate Nexys 4 board wrapper, memory interface and physical
   XDC pin constraints (there are more top-level data ports than board pins).
3. **Completed for OOC core only:** place, route and post-route timing;
   setup WNS +0.420 ns, TNS 0 and 0 of 4,207 routable nets unrouted.
   **Still pending for the complete board system:** constrain every relevant
   external interface and rerun post-route timing with its real clock network.
4. Verify full implementation against the integer model on physical hardware
   if board-level inference is intended.
5. The `main` branch and the user's extra Ubuntu-only commits have not been
   rewritten or silently merged into this correction branch.

No final Artix-7 bitstream or 100 MHz hardware timing pass is claimed.
