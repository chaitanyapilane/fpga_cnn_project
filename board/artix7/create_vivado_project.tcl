# Build a browsable Vivado PROJECT containing the entire corrected FPGA CNN
# Verilog hierarchy, regression testbenches, and associated .mem datasets.
#
# It intentionally DOES NOT launch a normal full-chip synth_1/impl_1 build:
# multi_top has more data ports than available physical pins. Use the
# verified board/artix7/implement_ooc.tcl for OOC synthesis and route.
#
# Vivado Tcl Console:
#   set repo {C:/Users/Public/artix7_impl_v4}
#   set project_dir {C:/Users/Public/FPGA_CNN_Vivado_Project_v1}
#   set argv [list $repo $project_dir]
#   set argc [llength $argv]
#   source "$repo/board/artix7/create_vivado_project.tcl"
#
if {![info exists argc] || $argc != 2} {
    error "Usage: <repo_root> <new_vivado_project_directory>"
}
set repo [file normalize [lindex $argv 0]]
set project_dir [file normalize [lindex $argv 1]]
set name fpga_cnn_artix7
set part xc7a100tcsg324-1

if {[file exists $project_dir]} {
    error "Project output directory already exists; choose a new directory: $project_dir"
}

set rtl_paths [list \
    [file join $repo rtl pe_array mac.v] \
    [file join $repo rtl pe_array tile.v] \
    [file join $repo rtl pe_array pe_array.v] \
    [file join $repo rtl scheduler scheduler.v] \
    [file join $repo rtl top multi_ctrl.v] \
    [file join $repo rtl top multi_top.v]]
set sim_paths [lsort [glob -nocomplain -directory [file join $repo tb] *.v]]
set sim_mem [lsort [glob -nocomplain -directory [file join $repo tb] *.mem]]
set sched_mem [lsort [glob -nocomplain -directory [file join $repo rtl scheduler] *.mem]]
set xdc_path [file join $repo board artix7 artix7_ooc.xdc]

foreach source [concat $rtl_paths $sim_paths $sim_mem $sched_mem [list $xdc_path]] {
    if {![file exists $source]} {
        error "Missing project source file: $source"
    }
}
if {[llength $sim_paths] == 0} {
    error "No testbench Verilog files in $repo/tb"
}

catch {close_sim}
catch {close_design}
catch {close_project}
create_project $name $project_dir -part $part
set_property target_language Verilog [current_project]

# Explicit RTL source hierarchy (do not accidentally synthesize behavioral
# multi_ctrl: the actual accelerator top is rtl/top/multi_top.v).
add_files -fileset sources_1 -norecurse $rtl_paths
set_property top multi_top [get_filesets sources_1]
update_compile_order -fileset sources_1

# Simulation-only testbenches and all exported memory/golden-vector inputs.
add_files -fileset sim_1 -norecurse $sim_paths
foreach f $sim_paths {
    set_property file_type SystemVerilog [get_files -of_objects [get_filesets sim_1] $f]
}
if {[llength $sim_mem] > 0} {
    add_files -fileset sim_1 -norecurse $sim_mem
}
if {[llength $sched_mem] > 0} {
    add_files -fileset sim_1 -norecurse $sched_mem
}
# main EDF simulation checks all 1280 CNN outputs against golden vectors
set_property top multi_top_tb [get_filesets sim_1]
update_compile_order -fileset sim_1

# OOC XDC is a 10ns clock only, NOT a valid pin/board timing file.
add_files -fileset constrs_1 -norecurse [list $xdc_path]

# The testbench calls $readmemh(\"tb/L1_a.mem\",...): xsim executes in its
# own work directory, so copy the tb/ subfolder there for relative lookups.
set sim_work [file join $project_dir "$name.sim" sim_1 behav xsim tb]
file mkdir $sim_work
foreach f $sim_mem {
    file copy -force -- $f [file join $sim_work [file tail $f]]
}
set scheduler_work [file join $project_dir "$name.sim" sim_1 behav xsim rtl scheduler]
file mkdir $scheduler_work
foreach f $sched_mem {
    file copy -force -- $f [file join $scheduler_work [file tail $f]]
}

# create_project and source/property commands update the persistent .xpr.
# Preserve a separate reproducible Tcl manifest as a helpful backup.
write_project_tcl -force [file join $project_dir recreate_project.tcl]
puts "==============================================================="
puts "Vivado project created: [file join $project_dir "$name.xpr"]"
puts "RTL top: multi_top"
puts "Simulation top: multi_top_tb"
puts "RTL sources: [llength $rtl_paths]"
puts "Testbenches: [llength $sim_paths]"
puts "Memory files staged: [llength $sim_mem] (+[llength $sched_mem] scheduler)"
puts "To simulate: launch_simulation -mode behavioral ; run all"
puts "For OOC synthesis+route: source board/artix7/implement_ooc.tcl"
puts "Do not run write_bitstream until a physical board wrapper exists."
puts "==============================================================="
