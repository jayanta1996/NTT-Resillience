# ==============================================================================
# Monte Carlo Fault Injection & Resilience Evaluation Script for CT_NTT_FIM
# ==============================================================================

# ------------------------------------------------------------------------------
# 1. Module & Hierarchy Parameters (Match your CT_NTT_FIM instantiation)
# ------------------------------------------------------------------------------
set TB_PATH         "/test_CT_FIM"        ;# Top-level testbench instance name
set DUT_PATH        "/test_CT_FIM/dut"    ;# Path to CT_NTT_FIM instance inside testbench 

set N               8                    ;# Number of points (default or set to 8)
set W               8                      ;# Bit width parameter W
set PAR_B           4
set TOTAL_STAGES    [expr {int(round(log($N) / log(2)))}]; # Stage count 
set NUM_PE          [expr {$PAR_B}]         ;# Butterfly channels (N/2)
set NUM_ADDR        [expr {$PAR_B}]         ;# Address lines

set MAX_RUNS        10000                    ;# Total Monte Carlo runs
set LOG_FILE        "ntt_fault_injection_report.txt"
set SEED            123456                 ;# Base seed for deterministic reproduction
set MODE            1                       ;# 0: Single bitflip , 1: Double bitflip

# ------------------------------------------------------------------------------
# 2. Statistics Tracking Counters
# ------------------------------------------------------------------------------
set pass_count   0
set fail_count   0
set mult_fault   0
set add_fault   0
set sub_fault   0
set addr_fault  0
set fsm_fault   0
set mult_fault_pass   0
set add_fault_pass   0
set sub_fault_pass   0
set addr_fault_pass  0
set fsm_fault_pass   0


# Open Output Log File
set log_fp [open $LOG_FILE "w"]
puts $log_fp "==================================================================================="
puts $log_fp "          CT_NTT_FIM MONTE CARLO FAULT INJECTION & RESILIENCE REPORT               "
puts $log_fp "==================================================================================="
if {$MODE == 0} {
    puts $log_fp [format "%-8s | %-6s | %-14s | %-10s | %-7s | %s" \
                "Run_ID" "Stage" "Fault_Target" "PE/Addr_Idx" "Bit_Pos" "Classification Outcome"]
} else {
    puts $log_fp [format "%-8s | %-6s | %-14s | %-10s | %-7s | %-7s | %s" \
                "Run_ID" "Stage" "Fault_Target" "PE/Addr_Idx" "Bit_Pos1" "Bit_Pos2" "Classification Outcome"]
}
puts $log_fp "-----------------------------------------------------------------------------------"

# ------------------------------------------------------------------------------
# 3. Pseudo-Random Generator (LCG for reproducible test vectors)
# ------------------------------------------------------------------------------
proc get_rand {min max} {
    global SEED
    set SEED [expr {($SEED * 1103515245 + 12345) & 0x7FFFFFFF}]
    return [expr {$min + ($SEED % ($max - $min + 1))}]
}

# ------------------------------------------------------------------------------
# 4. Main Monte Carlo Simulation Engine
# ------------------------------------------------------------------------------
for {set run 1} {$run <= $MAX_RUNS} {incr run} {

    # A. Restart Environment to Initial State
    puts "Time before: [current_time]"
    restart -quiet
    puts "Time after: [current_time]"
    remove_forces -all

    # B. Select random fault target & bit location
    set rand_stage    [get_rand 0 [expr {$TOTAL_STAGES - 1}]]
    set state_list [list "ADDR_IN" "EXEC" "ADDR_OUT"]
    # Stage 1: Major Category Roll (0 to 99)
    set category_roll [get_rand 0 99]
    set test_select [get_rand 0 2]

    if {$category_roll < 70} {
        # 70% Total Arithmetic Pool -> Split 23.33% each between Mult, Add and Sub 
        if { $test_select == 0} {
            set fault_type 0  ;# Multiplier (23.33% overall)
        } elseif { $test_select == 1}  {
            set fault_type 1  ;# Add (23.33% overall)
        } else {
            set fault_type 2  ;#Sub (23.33% overall)
        }
         
    } elseif {$category_roll < 90} {
        set fault_type 3      ;# Address (20% overall)
    } else {
        set fault_type 4      ;# FSM (10% overall)
    }
    
    set fault_str  ""
    set target_idx 0

    

    # C. Dispatch Fault Injection Task using Vivado set_value
    if {$fault_type == 0} {
        # Multiplier Fault
        incr mult_fault
        set target_idx [get_rand 0 [expr {$NUM_PE - 1}]]
        set rand_bit_pos1  [get_rand 0 [expr {$W - 1}]]
        set rand_bit_pos2  [get_rand 0 [expr {$W - 1}]]
        set fault_str  "MULT_OUT"

        set_value $TB_PATH/fi_mode $MODE
        set_value $TB_PATH/fi_type 0
        set_value $TB_PATH/fi_target_stage $rand_stage
        set_value $TB_PATH/fi_target_idx $target_idx
        set_value $TB_PATH/fi_bit_pos1 $rand_bit_pos1
        set_value $TB_PATH/fi_bit_pos2 $rand_bit_pos2
        
    } elseif {$fault_type == 1} {
        # Add Fault
        incr add_fault
        set target_idx [get_rand 0 [expr {$NUM_PE - 1}]]
        set rand_bit_pos1  [get_rand 0 [expr {$W - 1}]]
        set rand_bit_pos2  [get_rand 0 [expr {$W - 1}]]
        set is_add     1
        set fault_str  "ADD_OUT"

        set_value $TB_PATH/fi_mode $MODE
        set_value $TB_PATH/fi_type 1
        set_value $TB_PATH/fi_is_add $is_add
        set_value $TB_PATH/fi_target_stage $rand_stage
        set_value $TB_PATH/fi_target_idx $target_idx
        set_value $TB_PATH/fi_bit_pos1 $rand_bit_pos1
        set_value $TB_PATH/fi_bit_pos2 $rand_bit_pos2
    
    } elseif {$fault_type == 2} {
        # Sub Fault
        incr sub_fault
        set target_idx [get_rand 0 [expr {$NUM_PE - 1}]]
        set rand_bit_pos1  [get_rand 0 [expr {$W - 1}]]
        set rand_bit_pos2  [get_rand 0 [expr {$W - 1}]]
        set is_add     0
        set fault_str  "SUB_OUT"

        set_value $TB_PATH/fi_mode $MODE
        set_value $TB_PATH/fi_type 1
        set_value $TB_PATH/fi_is_add $is_add
        set_value $TB_PATH/fi_target_stage $rand_stage
        set_value $TB_PATH/fi_target_idx $target_idx
        set_value $TB_PATH/fi_bit_pos1 $rand_bit_pos1
        set_value $TB_PATH/fi_bit_pos2 $rand_bit_pos2

    } elseif {$fault_type == 3} {
        # Address Fault
        incr addr_fault
        set target_idx [get_rand 0 [expr {$NUM_ADDR - 1}]]
        set rand_bit_pos1  [get_rand 0 [expr {$W - 1}]]
        set rand_bit_pos2  [get_rand 0 [expr {$W - 1}]]
        set is_data    [get_rand 0 1]
        set rand_idx   [get_rand 0 [expr {[llength $state_list] - 1}]]
        set rand_state [lindex $state_list $rand_idx]
        set fault_str  [expr {$is_data ? "ADDR_DATA" : "ADDR_TW"}]

        set_value $TB_PATH/fi_mode $MODE
        set_value $TB_PATH/fi_type 2
        set_value $TB_PATH/fi_is_data $is_data
        set_value $TB_PATH/fi_state_val $rand_state
        set_value $TB_PATH/fi_target_stage $rand_stage
        set_value $TB_PATH/fi_target_idx $target_idx
        set_value $TB_PATH/fi_bit_pos1 $rand_bit_pos1
        set_value $TB_PATH/fi_bit_pos2 $rand_bit_pos2
    } else {
        # FSM Fault
        incr fsm_fault
        set rand_state [lindex $state_list [expr {int(rand() * [llength $state_list])}]]
        set target_idx [get_rand 0 2]
        set rand_bit_pos1  [get_rand 0 3]
        set rand_bit_pos2  [get_rand 0 3]
        set fault_str  "FSM"

        set_value $TB_PATH/fi_mode $MODE
        set_value $TB_PATH/fi_type 3
        set_value $TB_PATH/fi_target_stage $rand_stage
        set_value $TB_PATH/fi_state_val $rand_state
        set_value $TB_PATH/fi_target_idx $target_idx
        set_value $TB_PATH/fi_bit_pos1 $rand_bit_pos1
        set_value $TB_PATH/fi_bit_pos2 $rand_bit_pos2
    }

    # Pulse trigger high and low to execute task in SV
    set_value $TB_PATH/fi_trigger 0
    run 5 ns
    set_value $TB_PATH/fi_trigger 1
    run 5 ns
    set_value $TB_PATH/fi_trigger 0

    # D. Run Simulation to CT_NTT_FIM completion (wait for done_NTT)
    run -all

    # E. Sample Status Flags from Testbench and Hardware ALED logic
    # Assumes testbench flags:
    #   tb_top.output_mismatch   -> 1 if data_out does not equal golden transform output
    #   tb_top.dut_error_detected -> 1 if parity/ALED check caught an address/data error
    #set error_detected [get_value -radix bin $TB_PATH/error_detected]
    set mismatch       [get_value -radix bin $TB_PATH/mismatch]
    set error_detected [get_value -radix bin $TB_PATH/error_detected]
    set outcome ""

    # F. Categorize Fault Resilience Outcome
    if {$mismatch == 0 } {
        set outcome "PASS (CORRECTED)"
        incr pass_count
        
        if {$fault_type == 0} {
            incr mult_fault_pass
        } elseif {$fault_type == 1} {
            incr add_fault_pass
        } elseif {$fault_type == 2} {
            incr sub_fault_pass
        } elseif {$fault_type == 3} {
            incr addr_fault_pass
        } elseif {$fault_type == 4} {
            incr fsm_fault_pass
        }

    } else {
        set outcome "FAILED (SDC)"
        incr fail_count
    }

    # G. Log Execution Metrics
    if {$MODE == 0} {
        puts $log_fp [format "%-8d | %-6d | %-14s | %-10d | %-7d | %s" \
                        $run $rand_stage $fault_str $target_idx $rand_bit_pos1 $outcome]
    } else {
        
        puts $log_fp [format "%-8d | %-6d | %-14s | %-10d | %-7d | %-7d | %s" \
                        $run $rand_stage $fault_str $target_idx $rand_bit_pos1 $rand_bit_pos2 $outcome]
    }
    
    

    flush stdout
    flush $log_fp
}

# ------------------------------------------------------------------------------
# 5. Summary Statistics & Metric Exports
# ------------------------------------------------------------------------------
set total_valid [expr {$pass_count + $fail_count}]
set pass_pct    [expr {($pass_count * 100.0) / $total_valid}]
set fail_pct    [expr {($fail_count * 100.0) / $total_valid}]
set category_1_pct  [expr {($add_fault_pass + $sub_fault_pass) * 100.0/ ($add_fault + $sub_fault)}]
set category_2_pct  [expr {($mult_fault_pass + $add_fault_pass + $sub_fault_pass) * 100.0/ ($mult_fault + $add_fault + $sub_fault)}]
set category_3_pct  [expr {($addr_fault_pass * 100.0)/ $addr_fault}]
set category_4_pct  [expr {($fsm_fault_pass * 100)/ $fsm_fault}]

set summary_str "
===================================================================================
                        FINAL FAULT TOLERANCE SUMMARY                              
===================================================================================
  Total Fault Injections Executed : $MAX_RUNS
  Successfully Corrected (PASS)   : $pass_count ([format "%.2f" $pass_pct]%)
  Silent Data Corruption (FAILED) : $fail_count ([format "%.2f" $fail_pct]%)

  Category 1:  [expr {($add_fault_pass + $sub_fault_pass)/2} ] ([format "%.2f" $category_2_pct]%)
  Category 2 : [expr {($mult_fault_pass + $add_fault_pass + $sub_fault_pass)/2} ] ([format "%.2f" $category_1_pct]%)
  Category 3:  $addr_fault_pass ([format "%.2f" $category_3_pct]%)
  Category 4:  $fsm_fault_pass ([format "%.2f" $category_4_pct]%)
==================================================================================="

puts $summary_str
puts $log_fp $summary_str

close $log_fp

# At the end of test_suite.tcl
puts "\[INFO\] Test suite finished successfully!"
close_sim
exit 0