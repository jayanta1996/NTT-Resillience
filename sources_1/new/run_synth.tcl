# ==============================================================================
# Vivado Automated Synthesis & Reporting Script
# ==============================================================================

# ------------------------------------------------------------------------------
# 1. Configuration & Variables
# ------------------------------------------------------------------------------
set TOP_MODULE   "Stockham_NTT_FIM"              ;# Change to your top module name
set XDC_FILE     "Synthesis.xdc"       ;# Constraint file
set REPORT_DIR   "reports"             ;# Directory where reports will be saved
set N_JOBS       8                     ;# Parallel CPU threads to use

# RTL Generic / Parameter Overrides
set PARAM_N   131072
set PARAM_P   256
set PARAM_W   32
#set PARAM_Q   "8'd251"
#set PARAM_MU  "9'd261"
set PARAM_Q   "32'hFFFF_FFF1"
set PARAM_MU  "33'h1_0000_0001"

# Auto-detect .xpr project file in current directory
set PROJ_FILES [glob -nocomplain *.xpr */*.xpr */*/*.xpr ../*.xpr ../../*.xpr]

if {[llength $PROJ_FILES] > 0} {
    set PROJ_FILE [file normalize [lindex $PROJ_FILES 0]]
    puts "\[INFO\] Auto-detected project file: $PROJ_FILE"
} else {
    puts "\[ERROR\] No .xpr project file found in current, sub, or parent directories!"
    exit 1
}

puts "=================================================="
puts " STARTING FRESH SYNTHESIS RUN"
puts " Project    : $PROJ_FILE"
puts " Top Module : $TOP_MODULE"
puts " Constraint : $XDC_FILE"
puts "=================================================="

# ------------------------------------------------------------------------------
# 2. Open Project & Set Top Module
# ------------------------------------------------------------------------------
open_project $PROJ_FILE

puts "\[INFO\] Setting top module to: $TOP_MODULE"
set_property top $TOP_MODULE [get_filesets sources_1]

puts "\[INFO\] Overriding top-level parameters..."
set_property generic "N=$PARAM_N W=$PARAM_W Q=$PARAM_Q MU=$PARAM_MU PAR_B=$PARAM_P" [get_filesets sources_1]

update_compile_order -fileset sources_1

# ------------------------------------------------------------------------------
# 3. Associate & Set Constraint File
# ------------------------------------------------------------------------------
if {[file exists $XDC_FILE]} {
    # Add file to constrs_1 fileset if not already present
    if {[lsearch -exact [get_files -of_objects [get_filesets constrs_1]] [file normalize $XDC_FILE]] == -1} {
        add_files -fileset constrs_1 $XDC_FILE
    }
    set_property target_constrs_file [file normalize $XDC_FILE] [get_filesets constrs_1]
    puts "\[INFO\] Target constraint set to: $XDC_FILE"
} else {
    puts "\[WARNING\] $XDC_FILE not found in working directory. Using existing project constraints."
}

# ------------------------------------------------------------------------------
# 4. Clean / Reset Previous Synthesis Run
# ------------------------------------------------------------------------------
if {[get_runs -quiet synth_1] != ""} {
    puts "\[INFO\] Cleaning previous synthesis run (reset_run synth_1)..."
    reset_run synth_1
}

# ------------------------------------------------------------------------------
# 5. Launch Fresh Synthesis
# ------------------------------------------------------------------------------
puts "\[INFO\] Launching synthesis with $N_JOBS parallel jobs..."

# Configure synthesis run for Out-Of-Context (OOC) execution
set_property -name {STEPS.SYNTH_DESIGN.ARGS.MORE OPTIONS} -value {-mode out_of_context} -objects [get_runs synth_1]
launch_runs synth_1 -jobs $N_JOBS
wait_on_run synth_1

# Verify successful completion
set run_status [get_property STATUS [get_runs synth_1]]
set run_progress [get_property PROGRESS [get_runs synth_1]]

if {$run_progress != "100%"} {
    puts "\[ERROR\] Synthesis failed or was cancelled! Status: $run_status"
    close_project
    exit 1
}

# ------------------------------------------------------------------------------
# 6. Open Synthesized Design & Generate Reports
# ------------------------------------------------------------------------------
puts "\[INFO\] Synthesis completed successfully. Opening design for report generation..."
open_run synth_1

# Create output directory for reports
file mkdir $REPORT_DIR

# --- AREA & UTILIZATION REPORT ---
# Includes detailed hierarchy breakdown of LUTs, FFs, BRAMs, URAMs, and DSPs
set UTIL_REPORT "$REPORT_DIR/${TOP_MODULE}_utilization.rpt"
report_utilization -file $UTIL_REPORT -hierarchical -hierarchical_depth 10
report_design_analysis -logic_level_distribution -max_paths 1000 -file logic_depth.txt
puts "\[INFO\] Area report generated: $UTIL_REPORT"

# --- TIMING SUMMARY REPORT ---
# Details Worst Negative Slack (WNS), Total Negative Slack (TNS), and clock paths
set TIMING_REPORT "$REPORT_DIR/${TOP_MODULE}_timing.rpt"
report_timing_summary -file $TIMING_REPORT -max_paths 10 -delay_type max -report_unconstrained
puts "\[INFO\] Timing report generated: $TIMING_REPORT"

# Close project cleanly
close_project
puts "=================================================="
puts " SYNTHESIS & REPORTING COMPLETE"
puts "=================================================="