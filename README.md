# Monte Carlo Fault Injection Framework for FPGA NTTs

This repository contains the Vivado Tcl simulation and fault-injection framework used to evaluate the **Fault Injection and Mitigation (`FIM`)** NTT architectures. Using a deterministic Linear Congruential Generator (LCG), the testbench injects single-bit (`SEU`/`SET`) and double-bit (`MBU`) upsets across active pipeline windows weighted by the **70% / 20% / 10%** FPGA resource distribution.

---

## 1. Repository Structure

| File | Role | Description |
| :--- | :--- | :--- |
| **`run_MC_sim.tcl`** | Top-Level Launcher | Opens the Vivado project, sets the target testbench and simulation fileset, launches `xsim`, and invokes `test_suite.tcl`. |
| **`test_suite.tcl`** | Campaign Engine & Config | Holds DUT architectural parameters, LCG seed, injection mode (`MODE`), category weights, and automated golden-reference verification. |
| **`ntt_fault_injection_report.txt`** | Detailed Run Log | Auto-generated cycle-by-cycle log recording every injection target, flipped bit position(s), and pass/fail outcome. |

---

## 2. Configuration Parameters

### A. Project & Testbench Settings (`run_MC_sim.tcl`)
Before running a campaign, verify that the project directory, top-level testbench name, and suite script path match your local workspace:

```tcl
set PROJ_DIR        "./vivado_ntt_fim"   ;# Path to Vivado .xpr directory
set PROJ_NAME       "ntt_fim.xpr"        ;# Vivado project filename
set TOP_TB_NAME     "test_CT_FIM"        ;# Top-level testbench module name
set SUITE_SCRIPT    "./test_suite.tcl"   ;# Fault-injection suite script
```

### B. DUT & Fault-Injection Settings (`test_suite.tcl`)
Adjust the architectural parameters and injection mode inside `test_suite.tcl` to match your target NTT flavor:

```tcl
set TB_PATH         "/test_CT_FIM"        ;# Top-level testbench instance path
set DUT_PATH        "/test_CT_FIM/dut"    ;# Path to NTT_FIM instance inside testbench

set N               8                    ;# Transform size (e.g., 8, 256, 1024)
set W               8                    ;# Datapath word width in bits
set PAR_B           4                    ;# Parallel butterfly lanes (P)
set TOTAL_STAGES    [expr {int(round(log($N) / log(2)))}] ;# Number of NTT stages
set NUM_PE          [expr {$PAR_B}]         ;# Butterfly processing elements
set NUM_ADDR        [expr {$PAR_B}]         ;# Address lines

set MAX_RUNS        10000                ;# Total Monte Carlo iterations
set LOG_FILE        "ntt_fault_injection_report.txt"
set SEED            123456               ;# Base LCG seed for deterministic replay
set MODE            1                    ;# 0: Single bitflip (SEU/SET), 1: Double bitflip (MBU)
```

---

## 3. How to Run

### Option A: Headless Batch Mode (Recommended for 10,000 Runs)
Running Vivado in batch mode avoids GUI waveform rendering overhead and significantly reduces total runtime:

```bash
vivado -mode batch -source run_MC_sim.tcl
```

### Option B: Vivado GUI / Tcl Console
Open Vivado and run the launcher directly from the bottom Tcl Console (or via **Tools $\rightarrow$ Run Tcl Script...**):

```tcl
source run_MC_sim.tcl
```

---

## 4. Expected Output & Result Interpretation

Upon completing all `MAX_RUNS` iterations, the framework writes per-run diagnostics to `ntt_fault_injection_report.txt` and prints the summary table below to the console:

```text
===================================================================================
                        FINAL FAULT TOLERANCE SUMMARY                              
===================================================================================
  Total Fault Injections Executed : 10000
  Successfully Corrected (PASS)   : 9222 (92.22%)
  Silent Data Corruption (FAILED) : 778 (7.78%)

  Category 1:  3000 (100.00%)
  Category 2 : 3680 (92.00%)
  Category 3:  2000 (100.00%)
  Category 4:  1000 (100.00%)
===================================================================================
```

### Understanding the Summary Metrics

* **Total Fault Injections Executed (`$MAX_RUNS`):** Number of active-window Monte Carlo trials executed.
* **Successfully Corrected (`PASS`):** Runs where the injected fault was either masked or detected and rectified on-the-fly (`Mod-3` + `ABFT` + `DMR AGU` + `1-Hot TMR FSM`) so the final output matches the golden polynomial with zero errors.
* **Silent Data Corruption (`FAILED`):** Runs where an unflagged error escaped to the final output.
  * When **`MODE = 0`** (Single-bit `SEU`/`SET`), `PASS` is **100.00%** and `FAILED` is **0.00%** across all four categories.
  * When **`MODE = 1`** (2-bit `MBU`), Categories 1, 3, and 4 remain at **100.00%**, while residual `SDC` occurs strictly in Category 2 when paired bitflips inside the modular multiplier cancel out modulo 3 ($\Delta \equiv 0 \pmod 3$).
* **Fault Category Breakdown:**
  * **Category 1:** Pipeline registers and bank memory buffers.
  * **Category 2:** Butterfly arithmetic datapath (`modmult`, `modadd`, `modsub`).
  * **Category 3:** Index tracking and Address Generation Unit (`AGU`).
  * **Category 4:** 1-hot encoded control FSM states.