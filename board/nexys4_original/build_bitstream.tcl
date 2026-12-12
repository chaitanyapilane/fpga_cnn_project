# Full-chip ORIGINAL 2013 Digilent Nexys4 (non-DDR) build from the existing ROM.
# WARNING: Use only the original Digilent Nexys4 non-DDR. LED pins differ from A7/DDR.
# Unlike the older OOC multi_top, this top has real physical clock/LED/UART pins.
#
# Before Vivado, run from repo root:
#   py -3.12 board/nexys_a7/generate_demo_rom.py
#
# In Vivado 2026.1 Tcl Console:
#   set repo {C:/Users/Public/artix7_nexys4_original}
#   set out {C:/Users/Public/Nexys4_Original_CNN_Build_v1}
#   set argv [list $repo $out]
#   set argc [llength $argv]
#   source "$repo/board/nexys4_original/build_bitstream.tcl"
#
# The output path MUST be NEW. If timing, DRC, routing, or resources fail,
# Vivado throws an error and NO successful bitstream claim can be made.
if {![info exists argc] || $argc != 2} {
    error "Usage: <repository_root> <new_output_directory>"
}
set repo [file normalize [lindex $argv 0]]
set out [file normalize [lindex $argv 1]]
set part xc7a100tcsg324-1
set root [file join $repo board nexys_a7]
set generated [file join $root generated]
set rtl [list \
  [file join $repo rtl pe_array tile.v] \
  [file join $repo rtl top multi_top.v] \
  [file join $root nexys_a7_cnn_demo.v] \
  [file join $generated demo_rom_lanes.v]]
set xdc [file join $repo board nexys4_original nexys4_original_cnn_demo.xdc]

foreach f [concat $rtl [list $xdc] [glob -nocomplain -directory $generated lane?_rom.mem]] {
    if {![file exists $f]} {error "Missing required file: $f"}
}
for {set t 0} {$t < 4} {incr t} {
    if {![file exists [file join $generated lane${t}_rom.mem]]} {
        error "Missing lane$t ROM. First run generate_demo_rom.py"
    }
}
if {[file exists $out]} {
    error "New output directory needed: $out"
}
file mkdir $out
catch {close_sim}
catch {close_design}
catch {close_project}
create_project -in_memory -part $part
# Relative $readmemh paths in the generated RTL resolve here.
cd $generated
read_verilog $rtl
read_xdc [list $xdc]

puts "=== SYNTHESIS ==="
synth_design -top nexys_a7_cnn_demo -part $part
report_utilization -file [file join $out synth_utilization.txt]
report_timing_summary -file [file join $out synth_timing.txt]
report_drc -file [file join $out synth_drc.txt]
write_checkpoint -force [file join $out synth.dcp]

puts "=== OPTIMIZATION ==="
opt_design
puts "=== PLACEMENT ==="
place_design
write_checkpoint -force [file join $out placed.dcp]
report_timing_summary -file [file join $out placed_timing.txt]
puts "=== PHYSICAL OPTIMIZATION ==="
phys_opt_design
puts "=== ROUTING ==="
route_design
write_checkpoint -force [file join $out routed.dcp]
report_route_status -file [file join $out post_route_status.txt]
report_utilization -file [file join $out post_route_utilization.txt]
report_timing_summary -file [file join $out post_route_timing.txt]
report_timing -delay_type max -max_paths 20 -file [file join $out critical_paths.txt]
report_drc -file [file join $out post_route_drc.txt]
report_methodology -file [file join $out methodology.txt]

# Fail this DSP-pipelining validation build if the actual mapped netlist
# still contains unpipelined DSP inputs or the previous BRAM reset hazard.
# These reports do not waive or lower any Vivado DRC severity.
report_drc -checks [get_drc_checks DPIP-1] \
    -name CNN_DSP_Input_Pipeline -file [file join $out post_route_dsp_pipeline.txt]
set n_dpip [llength [get_drc_violations -name CNN_DSP_Input_Pipeline DPIP*]]
puts "DPIP-1 violations after routing: $n_dpip"
if {$n_dpip != 0} {
    error "DPIP-1 still has $n_dpip unpipelined DSP input findings; inspect post_route_dsp_pipeline.txt before generating a bitstream."
}
report_drc -checks [get_drc_checks REQP-1839] \
    -name CNN_BRAM_Reset -file [file join $out post_route_bram_reset.txt]
set n_reqp [llength [get_drc_violations -name CNN_BRAM_Reset REQP*]]
puts "REQP-1839 violations after routing: $n_reqp"
if {$n_reqp != 0} {
    error "REQP-1839 still has $n_reqp BRAM reset findings; inspect post_route_bram_reset.txt."
}

set setup_paths [get_timing_paths -delay_type max -max_paths 1]
if {[llength $setup_paths] == 0} {error "No constrained setup path; refuse to write bitstream"}
set setup_wns [get_property SLACK [lindex $setup_paths 0]]
if {$setup_wns < 0} {
  error "Post-route setup WNS $setup_wns ns < 0; no bitstream was written."
}
set hold_paths [get_timing_paths -delay_type min -max_paths 1]
if {[llength $hold_paths] > 0} {
    set hold_whs [get_property SLACK [lindex $hold_paths 0]]
    if {$hold_whs < 0} {error "Post-route hold WHS $hold_whs ns < 0; no bitstream."}
}
puts "Post-route internal/core + board timing is nonnegative: WNS=$setup_wns ns"

# Critical DRCs and unplaced/unrouted signals are also enforced by Vivado.
# Do not override DRC severity.
write_bitstream -force [file join $out nexys4_original_cnn_demo.bit]
puts "Hardware-specific ORIGINAL Nexys4 bitstream generated: [file join $out nexys4_original_cnn_demo.bit]"
puts "Bitstream generation does not mean programming or hardware test succeeded."
