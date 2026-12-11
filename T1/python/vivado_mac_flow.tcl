if {$argc != 4} {
    error "Usage: vivado_mac_flow.tcl build_dir vectors_file N ACC_W"
}

set build_dir [file normalize [lindex $argv 0]]
set vectors_file [file normalize [lindex $argv 1]]
set n [lindex $argv 2]
set acc_width [lindex $argv 3]
set script_dir [file dirname [file normalize [info script]]]
set unit_dir [file normalize [file join $script_dir .. T1_MAC_unit]]
set rtl_file [file join $unit_dir T1_MAC_unit.srcs sources_1 new mac_unit.sv]
set testbench_file [file join $unit_dir T1_MAC_unit.srcs sim_1 new mac_unit_vector_tb.sv]
set project_name mac_unit

if {![file isfile $rtl_file]} {
    error "RTL source not found: $rtl_file"
}
if {![file isfile $testbench_file]} {
    error "Vector testbench not found: $testbench_file"
}
if {![file isfile $vectors_file]} {
    error "Input vectors not found: $vectors_file"
}

create_project -force $project_name $build_dir -part xc7a35tcpg236-1

add_files -fileset sources_1 $rtl_file
set_property top mac_unit [get_filesets sources_1]
set_property generic [list N=$n ACC_W=$acc_width] [get_filesets sources_1]
update_compile_order -fileset sources_1

launch_runs synth_1 -jobs 4
wait_on_run synth_1
set synth_status [get_property STATUS [get_runs synth_1]]
if {[string first "Complete" $synth_status] < 0} {
    error "Synthesis did not complete successfully: $synth_status"
}
puts "Synthesis completed for N=$n, ACC_W=$acc_width."

set utilization_report [file join $build_dir utilization.rpt]
open_run synth_1
report_utilization -file $utilization_report
close_design

set resource_rows {}
set utilization_stream [open $utilization_report r]
while {[gets $utilization_stream line] >= 0} {
    if {[regexp {^\|[[:space:]]*(Slice LUTs\*?|Slice Registers|Block RAM Tile|DSPs|Bonded IOB)[[:space:]]*\|[[:space:]]*([0-9,]+)[[:space:]]*\|[[:space:]]*[0-9,]+[[:space:]]*\|[[:space:]]*[0-9,]+[[:space:]]*\|[[:space:]]*([0-9,]+)[[:space:]]*\|[[:space:]]*([0-9.]+)[[:space:]]*\|$} $line -> resource used available percent]} {
        lappend resource_rows [list [string trimright $resource *] $used $available $percent]
    }
}
close $utilization_stream
if {[llength $resource_rows] != 5} {
    error "Could not read all FPGA resource rows from $utilization_report"
}

add_files -fileset sim_1 $testbench_file
set_property top mac_unit_vector_tb [get_filesets sim_1]
set result_file [file join $build_dir result.txt]
set_property generic [list \
    N=$n \
    ACC_W=$acc_width \
    VECTOR_FILE=$vectors_file \
    RESULT_FILE=$result_file \
] [get_filesets sim_1]
update_compile_order -fileset sim_1

launch_simulation -simset sim_1 -mode behavioral
set sim_dir [file join $build_dir "${project_name}.sim" sim_1 behav xsim]
if {![file isdirectory $sim_dir]} {
    error "Vivado simulation directory not found: $sim_dir"
}
run all
if {![file isfile $result_file]} {
    error "Simulation did not produce result.txt; inspect $sim_dir/simulate.log"
}
set result_stream [open $result_file r]
set result_text [read $result_stream]
close $result_stream
if {[string first "OVERALL: PASS" $result_text] < 0} {
    error "RTL comparison failed; inspect $result_file"
}

set result_stream [open $result_file a]
puts $result_stream ""
puts $result_stream "FPGA resource utilization (post-synthesis, part [get_property PART [current_project]])"
puts $result_stream "Resource | Used | Available | Utilization (%)"
foreach resource_row $resource_rows {
    lassign $resource_row resource used available percent
    puts $result_stream "$resource | $used | $available | $percent"
}
close $result_stream

close_sim -force

puts "Simulation completed successfully; report: $result_file"
puts "Utilization report: $utilization_report"
close_project
