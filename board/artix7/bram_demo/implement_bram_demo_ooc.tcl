# Block-ROM demo: non-destructive Vivado 2026.1 out-of-context implementation
# of a small board-neutral top that exercises the verified 4-tile core.
# It has a real synchronous on-chip data path; physical board pinout is
# deliberately omitted until the exact FPGA development board is confirmed.
# Usage in Vivado Tcl Console:
#   set repo {C:/Users/Public/artix7_bram_demo}
#   set out {C:/Users/Public/Artix7_BRAM_Demo_Reports_v1}
#   set argv [list $repo $out]
#   set argc [llength $argv]
#   source "$repo/board/artix7/bram_demo/implement_bram_demo_ooc.tcl"

if {![info exists argc] || $argc != 2} {
  error "Usage: <repo_root> <fresh_output_dir>"
}
set repo [file normalize [lindex $argv 0]]
set out [file normalize [lindex $argv 1]]
set part xc7a100tcsg324-1
set demo [file join $repo board artix7 bram_demo]

if {[file exists $out]} {
  error "Output directory exists, choose a NEW one: $out"
}
set sources [list \
  [file join $repo rtl pe_array tile.v] \
  [file join $repo rtl top multi_top.v] \
  [file join $demo rom128.v] \
  [file join $demo artix7_bram_demo_top.v]]
set memfiles [list \
  [file join $demo mem acts128.mem] \
  [file join $demo mem weights128.mem] \
  [file join $demo mem golden_lenet.mem] \
  [file join $demo mem golden_smallcnn.mem]]
set xdc [file join $demo demo_100mhz.xdc]

foreach f [concat $sources $memfiles [list $xdc]] {
  if {![file isfile $f]} {error "Required source missing: $f"}
}
file mkdir $out
catch {close_project}
create_project -in_memory -part $part

# Verilog $readmemh uses relative paths; make them resolvable consistently.
cd $repo
read_verilog $sources
read_mem $memfiles
read_xdc [list $xdc]
synth_design -top artix7_bram_demo_top -part $part -mode out_of_context

set ramb [get_cells -hier -quiet -filter {REF_NAME =~ RAMB18* || REF_NAME =~ RAMB36*}]
if {[llength $ramb] == 0} {
  error "No BRAM inferred. Inspect the readmemh files and Vivado synthesis log."
}
puts "Inferred [llength $ramb] RAMB primitives for the embedded ROMs"
write_checkpoint -force [file join $out synth_bram_demo.dcp]
report_timing_summary -file [file join $out synth_timing_summary.txt]
report_utilization -file [file join $out synth_utilization.txt]
report_drc -file [file join $out synth_drc.txt]

opt_design
place_design
write_checkpoint -force [file join $out post_place.dcp]
report_timing_summary -file [file join $out post_place_timing_summary.txt]

phys_opt_design
route_design
write_checkpoint -force [file join $out post_route.dcp]
report_timing_summary -file [file join $out post_route_timing_summary.txt]
report_timing -delay_type max -max_paths 20 -file [file join $out post_route_critical_paths.txt]
report_utilization -file [file join $out post_route_utilization.txt]
report_route_status -file [file join $out post_route_status.txt]
report_drc -file [file join $out post_route_drc.txt]

puts "PASS: BRAM demo OOC implementation finished. Reports: $out"
puts "NO BITSTREAM: clock/LED/button pins and board I/O voltage need confirmed XDC."
