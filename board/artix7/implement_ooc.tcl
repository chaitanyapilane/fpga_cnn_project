# Artix-7 OOC RTL: synthesize, optimize, place, and route the CNN accelerator.
# Deliberately no write_bitstream: the multi_top memory ports have no physical
# board interface or complete input/output timing constraints.
#
# Run in Vivado 2026.1 Tcl Console:
#   set repo {C:/Users/Public/artix7_dispatch_v3}
#   set out {C:/Users/Public/Artix7_Impl_Reports_v1}
#   set argv [list $repo $out]
#   set argc [llength $argv]
#   source "$repo/board/artix7/implement_ooc.tcl"
#
# Command-line alternative:
#   vivado -mode batch -source board/artix7/implement_ooc.tcl -tclargs <repo> <new_out>
#
# Use a NEW output directory each run to protect prior reports and checkpoints.

if {![info exists argc] || $argc != 2} {
  error "Usage: <repository_root> <new_output_directory>"
}
set repo [file normalize [lindex $argv 0]]
set out [file normalize [lindex $argv 1]]
set synth_script [file join $repo board artix7 synth_ooc.tcl]
if {![file exists $synth_script]} {
  error "Missing synthesis script: $synth_script"
}
# This script applies create_clock BEFORE synthesis, checks that the FPGA
# source files exist, refuses an existing output dir, and writes synth reports.
source $synth_script

puts "=== Artix-7 OOC: logic optimization ==="
opt_design
write_checkpoint -force [file join $out artix7_post_opt.dcp]
report_timing_summary -file [file join $out post_opt_timing_summary.txt]

puts "=== Artix-7 OOC: placement ==="
place_design
write_checkpoint -force [file join $out artix7_post_place.dcp]
report_timing_summary -file [file join $out post_place_timing_summary.txt]
report_utilization -file [file join $out post_place_utilization.txt]

puts "=== Artix-7 OOC: physical optimization ==="
phys_opt_design
write_checkpoint -force [file join $out artix7_post_phys_opt.dcp]
report_timing_summary -file [file join $out post_phys_opt_timing_summary.txt]

puts "=== Artix-7 OOC: routing ==="
route_design
write_checkpoint -force [file join $out artix7_post_route.dcp]
report_timing_summary -file [file join $out post_route_timing_summary.txt]
report_timing -delay_type max -max_paths 20 -file [file join $out post_route_critical_paths.txt]
report_utilization -file [file join $out post_route_utilization.txt]
report_route_status -file [file join $out post_route_status.txt]
report_drc -file [file join $out post_route_drc.txt]

puts ""
puts "====================================================================="
puts "Artix-7 OOC place and route completed. Inspect:"
puts "  [file join $out post_route_timing_summary.txt]"
puts "  [file join $out post_route_utilization.txt]"
puts "  [file join $out post_route_status.txt]"
puts "  [file join $out post_route_drc.txt]"
puts "No FPGA bitstream is generated; this is not a board-ready implementation."
puts "====================================================================="
