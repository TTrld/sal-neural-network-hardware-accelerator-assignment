if {$argc > 2} {
    error "Usage: run_axi_lite_sim.tcl ?N? ?ACC_W?"
}

set n 8
if {$argc >= 1} {
    set n [lindex $argv 0]
}
set acc_width [expr {$n <= 1 ? 16 : 16 + int(ceil(log($n) / log(2)))}]
if {$argc == 2} {
    set acc_width [lindex $argv 1]
}
if {$n < 1 || $n > 120 || $acc_width < 16 || $acc_width > 32} {
    error "Require 1 <= N <= 120 and 16 <= ACC_W <= 32 for the 8-bit address map"
}

set script_dir [file dirname [file normalize [info script]]]
set t2_dir [file normalize [file join $script_dir ..]]
set repo_dir [file normalize [file join $t2_dir ..]]
set mac_file [file join $repo_dir T1 T1_MAC_unit T1_MAC_unit.srcs sources_1 new mac_unit.sv]
set wrapper_file [file join $t2_dir rtl mac_unit_axi_lite.sv]
set testbench_file [file join $script_dir mac_unit_axi_lite_tb.sv]
set build_root [file join $t2_dir build]
file mkdir $build_root

set timestamp [clock format [clock seconds] -format "%Y-%m-%d_%H-%M-%S"]
set base_build_dir [file join $build_root "axi_lite_$timestamp"]
set build_dir $base_build_dir
set suffix 1
while {[file exists $build_dir]} {
    set build_dir "${base_build_dir}_$suffix"
    incr suffix
}
file mkdir $build_dir

foreach source_file [list $mac_file $wrapper_file $testbench_file] {
    if {![file isfile $source_file]} {
        error "Required source file not found: $source_file"
    }
}

set project_name T2_AXI_LITE
set result_file [file join $build_dir result.txt]
create_project -force $project_name $build_dir -part xc7a35tcpg236-1

add_files -fileset sources_1 $mac_file
add_files -fileset sources_1 $wrapper_file
set_property top mac_unit_axi_lite [get_filesets sources_1]
set_property generic [list N=$n ACC_W=$acc_width] [get_filesets sources_1]
update_compile_order -fileset sources_1

launch_runs synth_1 -jobs 4
wait_on_run synth_1
set synth_status [get_property STATUS [get_runs synth_1]]
if {[string first "Complete" $synth_status] < 0} {
    error "Synthesis did not complete successfully: $synth_status"
}

add_files -fileset sim_1 $testbench_file
set_property top mac_unit_axi_lite_tb [get_filesets sim_1]
set_property generic [list \
    N=$n \
    ACC_W=$acc_width \
    ADDR_WIDTH=8 \
    RESULT_FILE=$result_file \
] [get_filesets sim_1]
update_compile_order -fileset sim_1

launch_simulation -simset sim_1 -mode behavioral
run all
if {![file isfile $result_file]} {
    error "Simulation did not produce result.txt"
}
set result_stream [open $result_file r]
set result_text [read $result_stream]
close $result_stream
if {[string first "OVERALL: PASS" $result_text] < 0} {
    error "AXI4-Lite test failed; inspect $result_file"
}

close_sim -force
close_project
puts "Synthesis and AXI4-Lite simulation passed for N=$n, ACC_W=$acc_width."
puts "Build directory: $build_dir"
puts "Test report: $result_file"
