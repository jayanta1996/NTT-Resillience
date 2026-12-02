`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 07/31/2026 10:51:34 AM
// Design Name: 
// Module Name: test_CT_NTT_FIM
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


module test_CT_FIM( );

    parameter W = 8;
    parameter N = 8;
    parameter P = 4;
 
     localparam PERIOD = 10;
     localparam Q = 8'd251;
     localparam MU = 9'd261;    // 2^2W/Q solving the overestimation value
     localparam ADDR_OFF = $clog2(N);
     
     
     //Clk and reset
      logic clk, rst_n;
      always # (PERIOD/2) clk = ~clk;
        
     logic  enable;
     logic done_NTT;
     
     //Memory instance
     logic [W-1:0] data_mem [N-1:0] = '{8, 245, 153, 74, 198, 115, 221, 189};
     logic [W-1:0] data_in [N-1:0] ;
     logic [ADDR_OFF -1:0] rw_address [N-1:0];
     logic  [W-1:0] data_out [N-1:0];
     logic          write_en; 
     always_ff @(posedge clk) begin
        if (write_en) begin
            for (int i = 0; i < N/2; i++) begin
                data_mem[rw_address[2*i]] <= data_out[2*i];
                data_mem[rw_address[2*i+1]] <= data_out[2*i+1];
            end 
        end
        else begin
            for (int i = 0; i < N/2; i++) begin
                data_in[2*i+1] <= data_mem[rw_address[2*i+1]];
                data_in[2*i]   <= data_mem[rw_address[2*i]];
            end 
        end
     end    
     
     logic [W-1:0] twiddle_mem [0:N/2-1] = '{173, 134, 188, 26};
     logic [W-1:0] data_tw[N/2-1:0];
     logic [$clog2(N/2)-1:0] tw_address [N/2-1:0];
     always_ff @(posedge clk) begin
        for (int i = 0; i < N/2; i++) begin
            data_tw[i] <= twiddle_mem[tw_address[i]];
        end
     end 
     
     // FSM
     typedef enum logic [3:0] {
        IDLE     = 4'b0001,
        ADDR_IN  = 4'b0010,
        EXEC     = 4'b0100,
        ADDR_OUT = 4'b1000
    } state_t;
     
    /* //Write to memory
    task write_data_mem (
        input int N,
        input int Q
    );
        for (int i = 0; i < N; i++) begin
            data_mem[i] = 
        end
    endtask

    task write_tw_mem (
        input int N,
        input int Q
    );
        for (int i = 0; i < N/2; i++) begin
            twiddle_mem[i] = 
        end
    endtask*/
    
    // Task to wait for the target stage and inject a 1-cycle bit flip
    task inject_mult_bitflip_at_stage(
        input int target_stage,
        input int bf_idx,
        input int bit_pos
    );
        // Named block creates an isolated thread container
        begin : fi_guard_mult
            fork
                // Thread 1: Target execution
                begin
                    wait(ct_ntt.stage_cnt == target_stage);
                    wait(ct_ntt.enable_butterfly);

                    ct_ntt.fi_enable_mult[bf_idx] <= 1'b1;
                    ct_ntt.fi_mask                <= (1'b1 << bit_pos);

                    @(posedge clk);
                    ct_ntt.fi_enable_mult[bf_idx] <= 1'b0;
                    ct_ntt.fi_mask                <= '0;
                    
                    $display("[FI_SUCCESS] Fault injected at time %0t", $time);
                    disable fi_guard_mult; // Exit the entire fi_guard block immediately
                end

                // Thread 2: Safety Watchdog (prevents hanging if stage never occurs)
                begin
                    wait(done_NTT);
                    $display("[FI_ABORT] done_NTT asserted before stage %0d was hit!", target_stage);
                    
                    // Ensure signals are cleanly deasserted
                    ct_ntt.fi_enable_mult[bf_idx] <= 1'b0;
                    ct_ntt.fi_mask                <= '0;
                    disable fi_guard_mult; // Exit cleanly
                end
            join_any
        end
    endtask

    task inject_mult_double_bitflip_at_stage(
        input int target_stage,
        input int bf_idx,
        input int bit_pos1,
        input int bit_pos2
    );
        begin : fi_guard_mult_double
            fork
                begin
                    wait(ct_ntt.stage_cnt == target_stage);
                    wait(ct_ntt.enable_butterfly);

                    ct_ntt.fi_enable_mult[bf_idx] <= 1'b1;
                    // Set both bit positions in the fault mask
                    ct_ntt.fi_mask                <= (1'b1 << bit_pos1) | (1'b1 << bit_pos2);

                    @(posedge clk);
                    ct_ntt.fi_enable_mult[bf_idx] <= 1'b0;
                    ct_ntt.fi_mask                <= '0;

                    $display("[FI_SUCCESS] Fault injected at time %0t", $time);
                    disable fi_guard_mult_double; // Exit the entire fi_guard block immediately
                end
                begin
                    wait(done_NTT);
                    $display("[FI_ABORT] done_NTT asserted before stage %0d was hit!", target_stage);
                    
                    // Ensure signals are cleanly deasserted
                    ct_ntt.fi_enable_mult[bf_idx] <= 1'b0;
                    ct_ntt.fi_mask                <= '0;
                    disable fi_guard_mult_double; // Exit cleanly
                end
            join_any
        end
    endtask
    
    // Task to wait for the target stage and inject a 1-cycle bit flip
    task inject_addsub_bitflip_at_stage(
        input bit addsub,
        input int target_stage,
        input int bf_idx,
        input int bit_pos
    );
        begin : fi_guard_addsub        
            fork
                begin
                    wait(ct_ntt.stage_cnt == target_stage);
                    wait(ct_ntt.done_add);

                    // Dynamic variable index works PERFECTLY with standard logic assignments!
                    if (addsub) ct_ntt.fi_enable_add[bf_idx] <= 1'b1;
                    else        ct_ntt.fi_enable_sub[bf_idx] <= 1'b1;
                    ct_ntt.fi_mask           <= (1'b1 << bit_pos);
                
                    @(posedge clk);
                    ct_ntt.fi_enable_add[bf_idx] <= 1'b0;
                    ct_ntt.fi_enable_sub[bf_idx] <= 1'b0;
                    ct_ntt.fi_mask           <= '0;

                    $display("[FI_SUCCESS] Fault injected at time %0t", $time);
                    disable fi_guard_addsub; // Exit the entire fi_guard block immediately
                end
                begin
                    wait(done_NTT);
                    $display("[FI_ABORT] done_NTT asserted before stage %0d was hit!", target_stage);
                    ct_ntt.fi_enable_add[bf_idx] <= 1'b0;
                    ct_ntt.fi_enable_sub[bf_idx] <= 1'b0;
                    ct_ntt.fi_mask           <= '0;
                    disable fi_guard_addsub;
                end
            join_any
        end
    endtask

    task inject_addsub_double_bitflip_at_stage(
        input bit addsub,
        input int target_stage,
        input int bf_idx,
        input int bit_pos1,
        input int bit_pos2
    );
        begin : fi_guard_addsub_double
            fork
                begin
                    wait(ct_ntt.stage_cnt == target_stage);
                    wait(ct_ntt.done_add);
                    // Dynamic variable index works PERFECTLY with standard logic assignments!
                    if (addsub) ct_ntt.fi_enable_add[bf_idx] <= 1'b1;
                    else        ct_ntt.fi_enable_sub[bf_idx] <= 1'b1;
                    ct_ntt.fi_mask           <= (1'b1 << bit_pos1) | (1'b1 << bit_pos2);
                
                    @(posedge clk);
                
                    ct_ntt.fi_enable_add[bf_idx] <= 1'b0;
                    ct_ntt.fi_enable_sub[bf_idx] <= 1'b0;
                    ct_ntt.fi_mask           <= '0;

                    $display("[FI_SUCCESS] Fault injected at time %0t", $time);
                    disable fi_guard_addsub_double; // Exit the entire fi_guard block immediately
                end
                begin
                    wait(done_NTT);
                    $display("[FI_ABORT] done_NTT asserted before stage %0d was hit!", target_stage);
                    ct_ntt.fi_enable_add[bf_idx] <= 1'b0;
                    ct_ntt.fi_enable_sub[bf_idx] <= 1'b0;
                    ct_ntt.fi_mask           <= '0;
                    disable fi_guard_addsub_double;
                end
            join_any
        end
    endtask
    
    // Task to inject a single-bit SEU into a specific TMR branch
    task inject_state_seu (
        input int     target_stage,
        input state_t state,
        input int     branch_idx,    // 0 = r1, 1 = r2, 2 = r3
        input int     bit_pos        // 0 to 3
    );
        begin : fi_guard_seu
            fork
                begin
                    wait(ct_ntt.stage_cnt == target_stage);
                    wait(ct_ntt.current_state == state);
                
                    // Set mask on target branch (dynamic variable indices work natively)
                    ct_ntt.fi_enable_fsm <= 1'b1;
                    ct_ntt.fi_state_mask[branch_idx] <= (1'b1 << bit_pos);
                
                    @(posedge clk);
                    // Clear mask to allow TMR auto-scrubbing on the following cycle
                    ct_ntt.fi_enable_fsm <= 1'b0;
                    ct_ntt.fi_state_mask[branch_idx] <= '0;

                    $display("[FI_SUCCESS] Fault injected at time %0t", $time);
                    disable fi_guard_seu; // Exit the entire fi_guard block immediately
                end
                begin
                    wait(done_NTT);
                    $display("[FI_ABORT] done_NTT asserted before stage %0d was hit!", target_stage);
                    ct_ntt.fi_enable_fsm <= 1'b0;
                    ct_ntt.fi_state_mask[branch_idx] <= '0;
                    disable fi_guard_seu;
                end
            join_any
        end
    endtask

    task inject_state_seu_double (
        input int     target_stage,
        input state_t state,
        input int     branch_idx,    // 0 = r1, 1 = r2, 2 = r3
        input int     bit_pos1,        // 0 to 3
        input int     bit_pos2        // 0 to 3
    );
        begin : fi_guard_seu_double
            fork
                begin
                    wait(ct_ntt.stage_cnt == target_stage);
                    wait(ct_ntt.current_state == state);
                
                    // Set mask on target branch (dynamic variable indices work natively)
                    ct_ntt.fi_enable_fsm <= 1'b1;
                    ct_ntt.fi_state_mask[branch_idx] <= (1'b1 << bit_pos1) | (1'b1 << bit_pos2);
                
                    @(posedge clk);
                
                    // Clear mask to allow TMR auto-scrubbing on the following cycle
                    ct_ntt.fi_enable_fsm <= 1'b0;
                    ct_ntt.fi_state_mask[branch_idx] <= '0;

                    $display("[FI_SUCCESS] Fault injected at time %0t", $time);
                    disable fi_guard_seu_double; // Exit the entire fi_guard block immediately
                end
                begin
                    wait(done_NTT);
                    $display("[FI_ABORT] done_NTT asserted before stage %0d was hit!", target_stage);
                    ct_ntt.fi_enable_fsm <= 1'b0;
                    ct_ntt.fi_state_mask[branch_idx] <= '0;
                    disable fi_guard_seu_double;
                end
            join_any
        end
    endtask
    
    
    // Task to bitflip address either data or twiddle at certain stage and state
    task inject_address_bitflip (
        input int target_stage,
        input state_t state,
        input int idx,  // idx = [0, N/2]
        input bit data,
        input int bit_pos
    );
        begin : fi_guard_addr
            fork
                begin
                    wait(ct_ntt.stage_cnt == target_stage);
                    wait(ct_ntt.current_state == state );

                    // Dynamic variable index works PERFECTLY with standard logic assignments!
                    if (data) ct_ntt.fi_enable_addr_data[idx] <= 1'b1;
                    else         ct_ntt.fi_enable_addr_tw[idx] <= 1'b1;
                    ct_ntt.fi_mask           <= (1'b1 << bit_pos);
                
                    @(posedge clk);
                    ct_ntt.fi_enable_addr_data[idx] <= 1'b0;
                    ct_ntt.fi_enable_addr_tw[idx] <= 1'b0;
                    ct_ntt.fi_mask           <= '0;

                    $display("[FI_SUCCESS] Fault injected at time %0t", $time);
                    disable fi_guard_addr; // Exit the entire fi_guard block immediately
                end
                begin
                    $display("[FI_ABORT] done_NTT asserted before stage %0d was hit!", target_stage);
                    ct_ntt.fi_enable_addr_data[idx] <= 1'b0;
                    ct_ntt.fi_enable_addr_tw[idx] <= 1'b0;
                    ct_ntt.fi_mask           <= '0;
                    disable fi_guard_addr;
                end
            join_any
        end
    endtask

    task inject_address_bitflip_double (
        input int target_stage,
        input state_t state,
        input int idx,  // idx = [0, N/2]
        input bit data,
        input int bit_pos1,
        input int bit_pos2
    );
        begin : fi_guard_addr_double
            fork
                begin
                    wait(ct_ntt.stage_cnt == target_stage);
                    wait(ct_ntt.current_state == state );
                    // Dynamic variable index works PERFECTLY with standard logic assignments!
                    if (data) ct_ntt.fi_enable_addr_data[idx] <= 1'b1;
                    else         ct_ntt.fi_enable_addr_tw[idx] <= 1'b1;
                    ct_ntt.fi_mask           <= (1'b1 << bit_pos1) | (1'b1 << bit_pos2);
                
                    @(posedge clk);
                
                    ct_ntt.fi_enable_addr_data[idx] <= 1'b0;
                    ct_ntt.fi_enable_addr_tw[idx] <= 1'b0;
                    ct_ntt.fi_mask           <= '0;

                    $display("[FI_SUCCESS] Fault injected at time %0t", $time);
                    disable fi_guard_addr_double; // Exit the entire fi_guard block immediately
                end
                begin
                    $display("[FI_ABORT] done_NTT asserted before stage %0d was hit!", target_stage);
                    ct_ntt.fi_enable_addr_data[idx] <= 1'b0;
                    ct_ntt.fi_enable_addr_tw[idx] <= 1'b0;
                    ct_ntt.fi_mask           <= '0;
                    disable fi_guard_addr_double;
                end
            join_any
        end
    endtask

    logic [W-1:0] golden_output [0:N-1] = '{
                                                163, 87, 60, 135,
                                                173, 5, 182,  205  
                                            };
    logic [N-1:0] mismatch_idx;
    logic mismatch;
    logic error_detected;
    logic timeout_occurred;
    always_ff @(posedge clk) begin
        if (!rst_n) begin 
            mismatch_idx <= '0;
            error_detected <= 0;
        end 
        else begin
            if(done_NTT) begin 
                for(int i = 0; i < N; i++) begin
                    if (data_mem[i] == golden_output[i]) begin mismatch_idx[i] <= 0; end 
                    else mismatch_idx[i] <= 1;
                end
            end 
            
            if (ct_ntt.bitflip || ct_ntt.fsm_seu_error || ct_ntt.fi_dece.raw_address_fault) begin
                error_detected <= 1;
            end 
        end
    end
    assign mismatch = |mismatch_idx;

    // Control variables driven by Vivado TCL script
    int   fi_mode         = 0;  //Mode: 0 Single bitflip, Mode: 1 Double bitflip
    int   fi_type         = 0; // 0: MULT, 1: ADDSUB, 2: ADDR
    int   fi_target_stage = 0;
    int   fi_target_idx   = 0;
    int   fi_bit_pos1     = 0;
    int   fi_bit_pos2     = 0;
    bit   fi_is_add       = 0;
    bit   fi_is_data      = 0;
    state_t   fi_state_val  ; 
    bit   fi_trigger      = 0;

    // Execute appropriate task whenever TCL toggles fi_trigger
    always @(posedge fi_trigger) begin
        fork
            begin
                if (!fi_mode) begin
                    case (fi_type)
                        0: inject_mult_bitflip_at_stage(fi_target_stage, fi_target_idx, fi_bit_pos1);
                        1: inject_addsub_bitflip_at_stage(fi_is_add, fi_target_stage, fi_target_idx, fi_bit_pos1);
                        2: inject_address_bitflip(fi_target_stage, fi_state_val, fi_target_idx, fi_is_data, fi_bit_pos1);
                        3: inject_state_seu(fi_target_stage, fi_state_val, fi_target_idx, fi_bit_pos1);
                    endcase
                end else begin
                    case (fi_type)
                        0: inject_mult_double_bitflip_at_stage(fi_target_stage, fi_target_idx, fi_bit_pos1, fi_bit_pos2);
                        1: inject_addsub_double_bitflip_at_stage(fi_is_add, fi_target_stage, fi_target_idx, fi_bit_pos1, fi_bit_pos2);
                        2: inject_address_bitflip_double(fi_target_stage, fi_state_val, fi_target_idx, fi_is_data, fi_bit_pos1, fi_bit_pos2);
                        3: inject_state_seu_double(fi_target_stage, fi_state_val, fi_target_idx, fi_bit_pos1, fi_bit_pos2);
                    endcase
                end
            end
        join_none
    end 

     
    //Module Instance
    CT_NTT_FIM #(N, W, Q, MU, P) ct_ntt (clk, rst_n, enable, done_NTT, data_in, rw_address, data_out, write_en, data_tw, tw_address );
     
    initial begin
        clk = 0;
        rst_n = 0; enable = 0; timeout_occurred = 0;
        #10 rst_n = 1;
//        write_data_mem (N, Q);
//        write_tw_mem (N, Q);
        #10;
        @(negedge clk);
        enable = 1;
        @(negedge clk);
        enable = 0;
        /*inject_mult_bitflip_at_stage(
            .target_stage(0),   //target stage
            .bf_idx(2),         //butterfly index
            .bit_pos(2)         //bit position
        );*/
        /*inject_addsub_bitflip_at_stage(
            .addsub(0),         //1: add lo path, 0: sub hi path
            .target_stage(0),   //target stage
            .bf_idx(2),         //butterfly index
            .bit_pos(2)         //bit position
        );*/
        /*inject_address_bitflip(
            .target_stage(2),   //target stage
            .state(ADDR_IN),       //which state
            .idx(0),            //which butterfly
            .data(1),        //data or twiddle address
            .bit_pos(1)         //which bit posotion
        );*/
        /*inject_state_seu(
            .target_stage(2),   //target stage
            .state(ADDR_IN),       //which state  
            .branch_idx(1),         //which branch
            .bit_pos(2)         //bit position  
        );*/
        fork
            begin
                wait(done_NTT);
                #100;
                $stop;
            end
            begin
                // Set timeout slightly above normal execution time (e.g., 2000 ns if normal is 555 ns)
                #1500;
                $display("[WATCHDOG TIMEOUT] done_NTT never arrived!");
                timeout_occurred = 1'b1;
                $stop; // Force stop so Tcl can recover
            end
        join_any
        disable fork;
     end 
     
endmodule