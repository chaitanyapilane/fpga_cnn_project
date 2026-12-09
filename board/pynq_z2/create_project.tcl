# Usage: vivado -mode batch -source board/pynq_z2/create_project.tcl \
#   -tclargs C:/path/fpga_cnn_project C:/path/vivado_projects/pynq_z2_cnn EDF
# Change EDF to STATIC to compile SPLIT=2. Regenerates project only (not bitstream).
if {$argc < 2} {
    error "Usage: create_project.tcl REPO_DIR PROJECT_DIR ?EDF|STATIC?"
}
set repo [file normalize [lindex $argv 0]]
set out [file normalize [lindex $argv 1]]
set policy "EDF"
if {$argc > 2} { set policy [string toupper [lindex $argv 2]] }
if {$policy ni {EDF STATIC}} { error "Third argument must be EDF or STATIC" }
if {$policy eq "EDF"} { set split 0 } else { set split 2 }

foreach rel {
    rtl/pe_array/tile.v
    rtl/top/multi_top.v
    board/pynq_z2/rtl/pynq_z2_demo_top.v
    board/pynq_z2/pynq_z2.xdc
    board/pynq_z2/data/L1_a_demo.mem
    board/pynq_z2/data/L1_w_demo.mem
    board/pynq_z2/data/S2_a_demo.mem
    board/pynq_z2/data/S2_w_demo.mem
    board/pynq_z2/data/L1_exp_demo.mem
    board/pynq_z2/data/S2_exp_demo.mem
} {
    if {![file exists "$repo/$rel"]} { error "Missing: $repo/$rel" }
}

catch {close_project}
file mkdir $out
create_project pynq_z2_cnn $out -part xc7z020clg400-1 -force
set_property target_language Verilog [current_project]
add_files -fileset sources_1 [list \
    "$repo/rtl/pe_array/tile.v" \
    "$repo/rtl/top/multi_top.v" \
    "$repo/board/pynq_z2/rtl/pynq_z2_demo_top.v"]
foreach name {L1_a L1_w S2_a S2_w L1_exp S2_exp} {
    add_files -fileset sources_1 [list "$repo/board/pynq_z2/data/${name}_demo.mem"]
}
add_files -fileset constrs_1 [list "$repo/board/pynq_z2/pynq_z2.xdc"]
set_property top pynq_z2_demo_top [get_filesets sources_1]
set_property generic "SPLIT=$split" [get_filesets sources_1]
update_compile_order -fileset sources_1
puts "PYNQ-Z2 demo project: [current_project]"
puts "FPGA: [get_property PART [current_project]]; policy: $policy (SPLIT=$split)"
# Project source registration is persisted when closing the created project.
close_project
puts "Project file: $out/pynq_z2_cnn.xpr"
