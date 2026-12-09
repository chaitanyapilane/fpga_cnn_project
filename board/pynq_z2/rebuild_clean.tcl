# Clean, isolated PYNQ-Z2 build: refuses to reuse an existing project directory.
# Usage (Vivado Tcl Console):
#   set argv [list {C:/path/to/fpga_cnn_project} {C:/path/to/NEW_clean_build} EDF]
#   set argc [llength $argv]
#   source "$repo/board/pynq_z2/rebuild_clean.tcl"
# Usage (PowerShell with Vivado on PATH):
#   vivado.bat -mode batch -source board/pynq_z2/rebuild_clean.tcl -tclargs $repo $build EDF
if {$argc < 2} {
    error "Usage: rebuild_clean.tcl REPO_DIR NEW_PROJECT_DIR ?EDF|STATIC?"
}
set repo [file normalize [lindex $argv 0]]
set out [file normalize [lindex $argv 1]]
if {[file exists $out]} {
    error "Refusing to overwrite/reuse $out. Choose a new, empty build directory."
}
if {[llength [get_parts -quiet xc7z020clg400-1]] != 1} {
    error "Zynq XC7Z020 device not installed."
}
set tile_path [file join $repo rtl pe_array tile.v]
if {![file isfile $tile_path]} {
    error "Missing source: $tile_path"
}
set fh [open $tile_path r]
set tile_source [read $fh]
close $fh
if {[string first {pipelined_sum_root = partial_sum[1];} $tile_source] < 0} {
    error "Registered reduction pipeline missing; update rtl/pe_array/tile.v from pynq-z2-board-port."
}
puts "VERIFIED: registered MAC reduction pipeline present in $tile_path"

# create_project.tcl closes its project after saving it.
source [file join $repo board pynq_z2 create_project.tcl]
open_project [file join $out pynq_z2_cnn.xpr]
if {[get_property PART [current_project]] ne "xc7z020clg400-1"} {
    error "Project FPGA part mismatch."
}
if {[get_property TOP [get_filesets sources_1]] ne "pynq_z2_demo_top"} {
    error "Wrong top module in project."
}
puts "VERIFIED: project has correct target, top and source files."
puts "Fresh project path: $out"

launch_runs synth_1 -jobs 4
wait_on_run synth_1
set synth_status [get_property STATUS [get_runs synth_1]]
puts "SYNTHESIS: $synth_status"
if {![string match "*Complete*" $synth_status]} {
    error "Synthesis failed; inspect [file join $out pynq_z2_cnn.runs synth_1 runme.log]"
}

launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1
set impl_status [get_property STATUS [get_runs impl_1]]
puts "IMPLEMENTATION: $impl_status"
if {![string match "*Complete*" $impl_status]} {
    error "Implementation/bitstream failed; inspect [file join $out pynq_z2_cnn.runs impl_1 runme.log]"
}

open_run impl_1
set report_dir [file join $out pynq_z2_reports]
file mkdir $report_dir
report_timing_summary -file [file join $report_dir timing_summary.txt]
report_timing -delay_type max -max_paths 10 -input_pins -file [file join $report_dir critical_paths.txt]
report_clock_interaction -file [file join $report_dir clock_interaction.txt]
report_drc -file [file join $report_dir drc.txt]
report_utilization -file [file join $report_dir utilization.txt]
report_power -file [file join $report_dir power_estimate.txt]
puts "Reports: $report_dir"
puts "Bitstream: [file join $out pynq_z2_cnn.runs impl_1 pynq_z2_demo_top.bit]"

set worst [get_timing_paths -delay_type max -max_paths 1]
if {[llength $worst] == 0} {
    error "No setup timing path returned. Timing signoff not possible; inspect reports."
}
set wns [get_property SLACK [lindex $worst 0]]
puts "Worst setup slack: $wns ns"
if {$wns < 0.0} {
    error "TIMING FAILED: WNS=$wns ns. Bitstream generated, but must not be treated as a validated 100-MHz implementation. Read critical_paths.txt."
}
puts "TIMING PASSED: WNS=$wns ns (review DRC and functional tests before programming)."
