# Out-of-context Artix-7 module synthesis with the 100 MHz constraint
# applied BEFORE synthesis. This is not a board pinout or a bitstream flow.
#
# From Vivado Tcl Console:
#   set argv [list {C:/path/to/fpga_cnn_artix7} {C:/path/to/artix7_reports}]
#   set argc [llength $argv]
#   source "$repo/board/artix7/synth_ooc.tcl"
#
# Or: vivado -mode batch -source board/artix7/synth_ooc.tcl -tclargs <repo> <report_dir>
if {![info exists argc] || $argc != 2} {
  error "Usage: <repository_root> <new_report_directory>"
}
set repo [file normalize [lindex $argv 0]]
set out [file normalize [lindex $argv 1]]
set part xc7a100tcsg324-1

foreach item [list \
  [file join $repo rtl pe_array tile.v] \
  [file join $repo rtl top multi_top.v] \
  [file join $repo board artix7 artix7_ooc.xdc]] {
  if {![file exists $item]} {error "Missing source or constraint: $item"}
}
if {[file exists $out]} {
  error "Output directory already exists; use a new directory to keep reports reproducible: $out"
}
file mkdir $out
if {[catch {close_design}]} {}
catch {close_project}
create_project -in_memory -part $part

read_verilog [list [file join $repo rtl pe_array tile.v] \
                   [file join $repo rtl top multi_top.v]]
# read_xdc expects a Tcl LIST of files; [list ...] preserves spaces in paths.
read_xdc [list [file join $repo board artix7 artix7_ooc.xdc]]

synth_design -top multi_top -part $part -mode out_of_context
if {[llength [get_clocks -quiet core_clk]] != 1} {
  error "100 MHz timing clock is missing after synthesis"
}
report_clocks -file [file join $out clocks.txt]
report_utilization -file [file join $out utilization.txt]
report_timing_summary -file [file join $out timing_summary.txt]
report_timing -delay_type max -max_paths 10 -file [file join $out critical_paths.txt]
report_drc -file [file join $out drc.txt]
write_checkpoint -force [file join $out artix7_multi_top_synth.dcp]

set p [get_timing_paths -max_paths 1]
if {[llength $p] > 0} {
  set slack [get_property SLACK [lindex $p 0]]
  puts "Artix-7 synthesis WNS: $slack ns at 100 MHz"
  if {$slack < 0} {
    puts "WARNING: Timing failed after OOC synthesis; no 100 MHz hardware claim."
  } else {
    puts "OOC synthesis setup timing is met; route and physical pin constraints remain unverified."
  }
}
puts "OOC synthesized checkpoint and reports in: $out"
