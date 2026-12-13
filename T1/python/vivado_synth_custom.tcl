if {$argc < 1 || $argc > 2} {
    error "Usage: vivado_synth_custom.tcl N ?ACC_W?"
}

set n [lindex $argv 0]
if {![string is integer -strict $n] || $n < 1} {
    error "N must be a positive integer."
}

set levels [expr {$n > 1 ? int(ceil(log($n) / log(2))) : 0}]
set min_acc_width [expr {16 + $levels}]
if {$argc == 2} {
    set acc_width [lindex $argv 1]
    if {![string is integer -strict $acc_width] || $acc_width < $min_acc_width} {
        error "ACC_W must be an integer of at least $min_acc_width for N=$n."
    }
} else {
    set acc_width $min_acc_width
}

set script_dir [file dirname [file normalize [info script]]]
set repo_root [file normalize [file join $script_dir .. ..]]
set rtl_file [file join $repo_root T1 T1_MAC_unit T1_MAC_unit.srcs sources_1 new mac_unit.sv]
if {![file isfile $rtl_file]} {
    error "MAC RTL source not found: $rtl_file"
}

set build_root [file join $script_dir build]
file mkdir $build_root
set run_id [clock format [clock seconds] -format "%Y%m%d_%H%M%S"]
set build_dir [file join $build_root "synth_n${n}_${run_id}_[pid]"]

create_project mac_unit_custom $build_dir -part xc7a35tcpg236-1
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

open_run synth_1
write_verilog -force [file join $build_dir "mac_unit_n${n}.v"]
report_utilization -file [file join $build_dir utilization.rpt]

puts "Synthesis complete: N=$n, ACC_W=$acc_width"
puts "Build directory: $build_dir"
puts "The synthesized design and project are left open in Vivado."
