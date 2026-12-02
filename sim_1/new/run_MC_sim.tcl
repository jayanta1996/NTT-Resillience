# Default Configuration
set proj_file  "/home/jayanta/jayanta/NTT_Resillience/NTT_Resillience_2019/NTT_Resillience_2019.xpr"
set tb_name    "test_CT_FIM"
set suite_name "test_suite.tcl"

# Parse Terminal Arguments (-tclargs)
for {set i 0} {$i < $argc} {incr i} {
    set arg [lindex $argv $i]
    if {$arg == "-tb"} {
        incr i
        set tb_name [lindex $argv $i]
    } elseif {$arg == "-suite"} {
        incr i
        set suite_name [lindex $argv $i]
    } elseif {$arg == "-proj"} {
        incr i
        set proj_file [lindex $argv $i]
    }
}

# Auto-detect .xpr file if not provided
if {$proj_file == ""} {
    set proj_files [glob -nocomplain *.xpr */*.xpr */*/*.xpr ../*.xpr]
    if {[llength $proj_files] > 0} {
        set proj_file [lindex $proj_files 0]
        puts "\[INFO\] Auto-detected project file: $proj_file"
    } else {
        puts "\[ERROR\] No .xpr project file found in current or adjacent directories!"
        exit 1
    }
}

puts "=================================================="
puts " RUNNING VIVADO AUTOMATION"
puts " Project    : $proj_file"
puts " Testbench  : $tb_name"
puts " Suite Script: $suite_name"
puts "=================================================="

# 1. Open Vivado Project
open_project $proj_file

# 2. Close any lingering simulation object from a previous crashed run
catch {close_sim -force -quiet}

# 3. Update Top Module to Requested Testbench
set_property top $tb_name [get_filesets sim_1]
update_compile_order -fileset sim_1
set_property xsim.simulate.log_all_signals false [get_filesets sim_1]
set_property xsim.simulate.saif_all_signals false [get_filesets sim_1]

# 4. Clean out corrupt cached elaboration snapshots
reset_simulation -simset sim_1 -mode behavioral


# 3. Launch Simulation
launch_simulation -simset sim_1 -mode behavioral

# 4. Source the Requested Test Suite
if {[file exists $suite_name]} {
    puts "\[INFO\] Sourcing test suite script: $suite_name"
    source $suite_name
} else {
    puts "\[ERROR\] Test suite script '$suite_name' not found!"
    close_project
    exit 1
}

# 8. Clean Exit
close_sim -force -quiet
close_project
exit 0