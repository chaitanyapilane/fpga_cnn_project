# Usage: vivado -mode batch -source board/pynq_z2/build_bitstream.tcl \
#   -tclargs C:/path/vivado_projects/pynq_z2_cnn/pynq_z2_cnn.xpr
if {$argc < 1} { error "Pass full .xpr file path" }
open_project [file normalize [lindex $argv 0]]
launch_runs synth_1 -jobs 4
wait_on_run synth_1
set synth_status [get_property STATUS [get_runs synth_1]]
puts "Synthesis status: $synth_status"
if {![string match "*Complete*" $synth_status]} {
    error "Synthesis did not complete; inspect synth_1 log."
}
launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1
set impl_status [get_property STATUS [get_runs impl_1]]
puts "Implementation status: $impl_status"
if {![string match "*Complete*" $impl_status]} {
    error "Implementation / bitstream failed; inspect impl_1 log."
}
open_run impl_1
set reports [file join [get_property DIRECTORY [current_project]] pynq_z2_reports]
file mkdir $reports
report_utilization -file "$reports/utilization.txt"
report_timing_summary -file "$reports/timing_summary.txt"
report_power -file "$reports/power_estimate.txt"
puts "Bitstream: [get_property DIRECTORY [get_runs impl_1]]/pynq_z2_demo_top.bit"
puts "Reports: $reports"
# Bitstream generation alone does not guarantee setup timing closure.
set paths [get_timing_paths -delay_type max -max_paths 1]
if {[llength $paths] == 0} {
    error "No setup timing paths returned; inspect timing_summary.txt before programming."
}
set wns [get_property SLACK [lindex $paths 0]]
puts "Worst setup slack: $wns ns"
if {$wns < 0.0} {
    error "Timing signoff FAILED (WNS=$wns ns). Bitstream exists, but the clock target is not met; inspect timing_summary.txt."
}
puts "Timing signoff PASS: worst setup slack is nonnegative."
