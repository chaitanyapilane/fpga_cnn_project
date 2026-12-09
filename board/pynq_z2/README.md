# PYNQ-Z2 FPGA port — four-tile INT8 CNN accelerator

**Status:** board-level design and scripts added; actual Vivado build, programming, and physical measurements are **NOT yet verified**. Original Artix-7 RTL/testbenches are preserved.

Target: **PYNQ-Z2 / Zynq XC7Z020-1CLG400C**, external PL clock **125 MHz** with on-chip MMCM generating **100 MHz** for the compute fabric (the simulator bypasses the MMCM), Vivado **2026.1**.

## What is implemented

- `rtl/top/multi_top.v` preserves the original scheduling interface. On this board-port branch, `rtl/pe_array/tile.v` uses a **registered** 16-product reduction tree instead of a one-cycle serial accumulator chain. The N=16 tile now has six pipeline stages (one multiply, four reduction, one accumulate) instead of three; throughput remains one input beat/cycle. All regression tests and Vivado timing must be rerun.
- Four parallel signed-INT8 16-product tiles, with the existing output-level dispatcher and tagging.
- Four synchronous ROM reader instances, each with independent access to small initialized LeNet and SmallCNN operand memories.
- First **8 LeNet L1 outputs (10 beats each)** and **8 SmallCNN S2 outputs (18 beats each)** from the existing `tb/*.mem` vectors, pre-checked against their integer golden references.
- A synthesizable on-chip scoreboard validates tags, values, duplicates, counts, and deadlines.
- LD0 heartbeat, LD1 running, LD2 pass, LD3 fail/missed-deadline. BTN1 resets/restarts.
- `mark_debug` registers: `dbg_cycle`, `dbg_makespan`, `dbg_lenet_latency`, `dbg_smallcnn_latency`, counts, deadlines, pass/error. Inspect using Vivado ILA if you add a debug core.

This is a **representative-layer FPGA hardware demo**, not full end-to-end CNN classification, DDR streaming, AXI/IP integration, or the complete 1,280-output benchmark.

## Windows PowerShell

```powershell
cd "$env:USERPROFILE\Downloads"
git clone --branch pynq-z2-board-port https://github.com/chaitanyapilane/fpga_cnn_project.git
cd fpga_cnn_project
py board\pynq_z2\generate_vectors.py

# Installed separately: Icarus Verilog (iverilog and vvp)
New-Item -ItemType Directory -Force board\pynq_z2\build | Out-Null
iverilog -g2012 -s pynq_z2_demo_tb -o board\pynq_z2\build\edf.vvp rtl\pe_array\tile.v rtl\top\multi_top.v board\pynq_z2\rtl\pynq_z2_demo_top.v board\pynq_z2\tb\pynq_z2_demo_tb.v
Push-Location board\pynq_z2\data
vvp ..\build\edf.vvp
Pop-Location
```

### Recommended: clean timing-validation build

After fetching the latest `pynq-z2-board-port` source, run `board/pynq_z2/rebuild_clean.tcl` with a **new directory** each time, to prevent stale incremental checkpoints and failed run-directory deletions from interfering with a changed RTL design. It checks that the pipelined `tile.v` contains `pipelined_sum_root = partial_sum[1];`, creates a fresh Zynq project, builds and saves critical-path, clock-interaction, DRC, utilization and timing-summary reports, then returns an error if worst setup slack is negative. **Passing bitstream generation is not timing closure.**

Example from Vivado Tcl Console (update paths as necessary):

```tcl
set repo {C:/Users/chaitanya pilane/Downloads/pynq_z2_latest/fpga_cnn_project-pynq-z2-board-port}
set build {C:/Users/chaitanya pilane/vivado_projects/pynq_z2_cnn_clean_v2}
set argv [list $repo $build EDF]
set argc [llength $argv]
source "$repo/board/pynq_z2/rebuild_clean.tcl"
```

Inspect `$build/pynq_z2_reports/critical_paths.txt` and `timing_summary.txt`. Only program hardware after functional verification, DRC review, and nonnegative setup slack.

### Create the Vivado project

From the repository root in PowerShell, with `vivado.bat` on PATH:

```powershell
$repo = (Get-Location).Path.Replace('\','/')
$build = "$env:USERPROFILE/vivado_projects/pynq_z2_cnn".Replace('\','/')
vivado -mode batch -source board/pynq_z2/create_project.tcl -tclargs $repo $build EDF
vivado -mode batch -source board/pynq_z2/build_bitstream.tcl -tclargs "$build/pynq_z2_cnn.xpr"
```

The first script creates a new project targeting `xc7z020clg400-1`. The second performs synthesis, implementation, bitstream generation, and writes timing/utilization/power estimates to `$build/pynq_z2_reports`.

For **static 2+2** comparison, create a **different** project directory and replace the last argument `EDF` with `STATIC`. Do not mix the two project runs.

If the `vivado` command is not on PATH, launch **Vivado Tcl Shell** or use the full path to `vivado.bat` (for example, `C:\Xilinx\Vivado\2026.1\bin\vivado.bat` if installed there).

### Program the board

1. Set boot mode for **JTAG**, power the PYNQ-Z2, and connect the board's **PROG/UART** micro-USB port to Windows.
2. Launch Vivado GUI → **Open Hardware Manager** → **Open Target** → **Auto Connect**.
3. Program `pynq_z2_demo_top.bit` from the `impl_1` run.
4. BTN1 resets/restarts; LD1 indicates running; LD2 indicates completed and correct/deadlines met; LD3 indicates mismatch, timeout or missed deadline.
5. Confirm timing closure and resource fit from generated reports before treating the demonstration as validated.

### Timing-signoff warning (December 2026)

Vivado successfully generated a bitstream on XC7Z020, but the most recent user-supplied *pre-balanced-tree* implementation screenshot shows WNS -11.462 ns, TNS -5805.347 ns and 2,098 failing endpoints. It **does not meet 100 MHz timing** and is **not hardware-signoff evidence**. A clean build of the earlier single-cycle balanced reduction still produced **WNS -11.529 ns**. Its worst path, from `accelerator/tl[1].u/p_reg[8][1]` to `sum_reg[19]`, was 21.503 ns (34 levels), showing that a balanced combinational expression alone did not break the critical path. The **new registered** reduction pipeline has not yet been synthesized, routed or timing-verified. The original multi-network performance numbers must not be labeled as PYNQ-Z2 measured results until rerun. New regression tests for the pipelined MAC and PYNQ board demo are available in `.github/workflows/pynq-z2-rtl.yml`; CI has not yet reported results. The board RTL now clocks the scheduler, synchronous ROM readers and scoreboard from the same 100 MHz MMCM output. Report and inspect the true worst timing path after rerunning implementation.

**No UART data output** is implemented by this first board-level wrapper. The built-in USB-UART is PS-connected; the board-level RTL uses LEDs and optional ILA instead.

## Constraints

The XDC pin assignments (H16 clock, D20 BTN1, R14/P14/N16/M14 LEDs) are based on AMD/Xilinx PYNQ-Z2 constraints:
https://github.com/Xilinx/xup_fpga_vivado_flow/blob/main/source/pynq-z2/lab5/uart_led_pins_pynq.xdc

## Known next steps

1. Run RTL simulation and inspect outputs.
2. Fix any synthesis/implementation errors on your installed Vivado version.
3. Confirm actual board clocks, LED behavior and sample latencies.
4. For all 1,280 outputs and complete networks, design a PS/DDR/AXI streaming memory system and add remaining CNN layers, requantization, pooling and classifier. Those features are not claimed in this port.
