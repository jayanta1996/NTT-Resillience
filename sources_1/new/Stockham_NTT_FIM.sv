`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 08/24/2026 02:12:47 PM
// Design Name: 
// Module Name: Stockham_NTT_FIM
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


module Stockham_NTT_FIM #(
    parameter N = 8,
    parameter W = 8,
    parameter Q = 8'd251,
    parameter MU = 9'd261,
    parameter PAR_B = 4 //max value N/2
)(
    input logic clk,
    input logic rst_n,
    input logic enable,
    output logic done_NTT,
    output logic ping_pong, //to indicate the memory ping pong
    
    //Memory parallel bus architecture
    input logic [W-1:0] data_in [2*PAR_B-1:0],
    output logic [$clog2(N)-1:0] rw_address [2*PAR_B-1:0],
    output logic  [W-1:0] data_out [2*PAR_B-1:0],
    output logic          write_en,
      
    input logic [W-1:0] data_tw [PAR_B-1:0],
    output logic [$clog2(N/2)-1:0] tw_address [PAR_B-1:0]
);
    //Internal parameters
    localparam STAGE = $clog2(N);
    localparam BATCH = N/(2*PAR_B);
    localparam STRIDE = N/2;
    
    // One-Hot State Encoding
    typedef enum logic [3:0] {
        IDLE     = 4'b0001,
        ADDR_IN  = 4'b0010,
        EXEC     = 4'b0100,
        ADDR_OUT = 4'b1000
    } state_t;
    
    // Triplicated Registers with Synthesis Attributes
    (* DONT_TOUCH = "TRUE" *) state_t state_r1, state_r2, state_r3;
    state_t current_state, delayed_state, next_state;
    
    // Majority Voter Logic (Combinational)
    // Computes voted current_state to mask any SEU on r1, r2, or r3
    always_comb begin
        current_state = state_t'((state_r1 & state_r2) | 
                                 (state_r2 & state_r3) | 
                                 (state_r1 & state_r3));
    end
    
    //FSM block
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state_r1      <= IDLE;
            state_r2      <= IDLE;
            state_r3      <= IDLE;
        end 
        else begin
            `ifndef SYNTHESIS
                // Automatic Scrubbing: Assigning next_state to all 3 registers 
                // completely overwrites and erases any bit-flip on every clock edge.
                if (fi_enable_fsm) begin
                    state_r1      <= state_t'(next_state ^ fi_state_mask[0]);
                    state_r2      <= state_t'(next_state ^ fi_state_mask[1]);
                    state_r3      <= state_t'(next_state ^ fi_state_mask[2]);
                end
                else begin
                    state_r1 <= next_state;
                    state_r2 <= next_state;
                    state_r3 <= next_state;
                end 
            `else
                state_r1      <= next_state;
                state_r2      <= next_state;
                state_r3      <= next_state;
            `endif
        end
    end

    `ifndef SYNTHESIS
        logic fsm_seu_error;
        always_comb begin
            // Flags '1' if any single triplicated register differs from the majority voted state
            fsm_seu_error = (state_r1 != current_state) || 
                            (state_r2 != current_state) || 
                            (state_r3 != current_state);
        end
    `endif
        
    //Internal Wires
    logic [W-1:0] x_lo [PAR_B-1:0];
    logic [W-1:0] x_hi [PAR_B-1:0];
    logic [W-1:0] tw   [PAR_B-1:0];
    logic [W-1:0] y_lo [PAR_B-1:0];
    logic [W-1:0] y_hi [PAR_B-1:0];
    logic [W-1:0] y_lo_corr [PAR_B-1:0];
    logic [W-1:0] y_hi_corr [PAR_B-1:0];
    logic [$clog2(N)-1:0] rw_address_in   [2*PAR_B-1:0];
    logic [$clog2(N/2)-1:0] tw_address_in [PAR_B-1:0];
    logic [PAR_B-1:0] enable_butterfly;
    logic             done_butterfly;
    logic [W-1:0] res_mult [PAR_B-1:0];
    logic [PAR_B-1:0] done_mult;
    logic [PAR_B-1:0] mult_fault;
    logic [PAR_B-1:0] done_add;
    logic [PAR_B-1:0] done_sub;
    
    //Module Instantiation
    generate 
        genvar b;
        for (b= 0; b < PAR_B; b++) begin  :g_pe
            Mod_mult_residue # (W, Q, MU) modmult 
                (.clk(clk),
                 .rst_n(rst_n),
                 .enable(enable_butterfly[b]),
                 .a(tw[b]),
                 .b(x_hi[b]),
                 .y(res_mult[b]),
                 .done_mult(done_mult[b]),
                 .mult_fault(mult_fault[b]) );

            `ifndef SYNTHESIS     
                assign g_pe[b].modmult.r_corr = (fi_enable_mult[b]) ? (g_pe[b].modmult.r_corr ^ fi_mask) : g_pe[b].modmult.r_corr;
            `endif
            
            Mod_Add_Sub #(W, Q) modadd
                (.clk(clk),
                 .rst_n(rst_n),
                 .enable(done_mult[b]),
                 .add_sub(1'b1),    //Add
                 .a(x_lo[b]),
                 .b(res_mult[b]),
                 .y(y_lo[b]),
                 .done_add_sub(done_add[b]) );
            
            Mod_Add_Sub #(W, Q) modsub
                (.clk(clk),
                 .rst_n(rst_n),
                 .enable(done_mult[b]),
                 .add_sub(1'b0),
                 .a(x_lo[b]),
                 .b(res_mult[b]),
                 .y(y_hi[b]),
                 .done_add_sub(done_sub[b]) );
        end
   endgenerate
   
   always_ff @(posedge clk) begin
        if (!rst_n) begin
            done_butterfly <= 1'b0;
        end else begin
            done_butterfly <= (|done_add) & (|done_sub);
        end
    end
   
   logic done_butterfly_confirm;
   logic address_valid;
   logic [1:0] address_check;
   logic [$clog2(STAGE)-1:0] stage_cnt;
   logic [$clog2(BATCH):0] batch_cnt;

   `ifndef SYNTHESIS  
    logic bitflip;
   `endif

   abft_stage_accumulator_pipe #(N, PAR_B, W, Q, MU) fi_dece
        (.clk(clk),
         .rst_n(rst_n),
         .start_accum(done_butterfly),
         .x_lo(x_lo),
         .x_hi(x_hi),
         .tw(tw),
         .y_lo(y_lo),
         .y_hi(y_hi),
         .res_mult(res_mult),
         .mult_fault(mult_fault),
         .addr_in_data(rw_address_in),
         .addr_in_tw(tw_address_in),
         .addr_check(address_check),
         .stage_cnt(stage_cnt),
         .batch_cnt(batch_cnt),
         .y_lo_corr(y_lo_corr),
         .y_hi_corr(y_hi_corr),
         .addr_out_data(rw_address),
         .addr_out_tw(tw_address),
         .stage_valid(done_butterfly_confirm),
         .fault_detected(bitflip),
         .address_valid(address_valid));
    
    //Stage counter
    always_ff @(posedge clk) begin
        if (!rst_n) begin
            delayed_state <= IDLE;
            stage_cnt     <= '0;
            batch_cnt     <= '0;
        end else begin
             delayed_state <= current_state; // Uses clean voted state
            
            if (address_valid && current_state == ADDR_OUT) begin
                if (batch_cnt == BATCH-1) begin
                    batch_cnt <= 0; // Reset
                    if (stage_cnt == STAGE-1) begin
                        stage_cnt <= 0; // Reset
                    end
                    else begin 
                        stage_cnt <= stage_cnt + 1;
                    end
                end
                else begin
                    batch_cnt <=  batch_cnt + 1;
                end
            end
        end
    end
    assign ping_pong = stage_cnt[0];
    
    always_comb begin
        if (current_state == EXEC && current_state != delayed_state) begin
            enable_butterfly = '1;
        end 
        else enable_butterfly = '0;
    end
   
    // Next State & Memory Output Control
    always_comb begin
        next_state = current_state;
        write_en = 0;
        
        case (current_state)
            IDLE: begin
                if (enable) next_state = ADDR_IN;
            end

            ADDR_IN : begin
                automatic int distance = stage_cnt;
                for (int i=0; i < PAR_B; i++) begin   
                    automatic int global_idx   = (batch_cnt * PAR_B) + i;
                    automatic int group_idx    = global_idx >> distance;
                    automatic int group_offset = global_idx & ((1 << distance) - 1);
                    automatic int base_idx     = group_idx << (distance+1);
                    
                    //Address calculation
                    rw_address_in[2*i] = base_idx | group_offset;
                    rw_address_in[2*i+1] = rw_address_in[2*i] | (1 << distance);
                    tw_address_in[i]  = group_idx << ($clog2(N) - 1 - stage_cnt);
                end 
                
                if (address_valid) begin 
                    write_en = 0;
                    next_state = EXEC;
                end 
                else next_state = ADDR_IN;
            end

            EXEC: begin
                for (int i = 0; i < PAR_B; i++) begin 
                    x_lo[i] = data_in[2*i];
                    x_hi[i] = data_in[2*i+1];
                    tw[i]   = data_tw[i]; 
                end
                if (done_butterfly_confirm) begin 
                    next_state = ADDR_OUT;
                    for (int i= 0; i <PAR_B; i++) begin 
                        data_out[2*i]   = y_lo_corr[i];
                        data_out[2*i+1] = y_hi_corr[i];
                    end
                end
                else next_state = EXEC; 
            end

            ADDR_OUT: begin
                for (int i=0; i < PAR_B; i++) begin   
                    automatic int global_idx   = (batch_cnt * PAR_B) + i;
                    
                    //Address calculation
                    rw_address_in[2*i] = global_idx;
                    rw_address_in[2*i+1] = global_idx + STRIDE;
                end 

                if (address_valid) begin
                    write_en = 1;
                    if (stage_cnt == STAGE-1 
                        && batch_cnt == BATCH-1) next_state = IDLE;
                    else                      next_state = ADDR_IN;
                end
                else next_state = ADDR_OUT; 
            end

            default : next_state = IDLE;
        endcase
    end
    always_comb begin
        address_check = '0;
        if (current_state == ADDR_IN) address_check = 2'b01;
        else if (current_state == ADDR_OUT) address_check = 2'b10;
    end

    always_ff @(posedge clk) begin
        if (!rst_n) done_NTT <= 0;
        else begin 
            if (current_state == IDLE) done_NTT <= 0;
            else if (current_state == ADDR_OUT && stage_cnt == STAGE-1 && batch_cnt == BATCH-1) begin
                if (address_valid) done_NTT <= 1;
            end 
        end 
    end 
    // Testbench injection controls (optimized out during actual FPGA synthesis)
    `ifndef SYNTHESIS
        logic [N/2-1:0] fi_enable_mult = '0;
        logic [N/2-1:0] fi_enable_add = '0;
        logic [N/2-1:0] fi_enable_sub = '0;
        logic [N/2-1:0] fi_enable_addr_data = '0;
        logic [N/2-1:0] fi_enable_addr_tw = '0;
        logic           fi_enable_fsm = '0;
        logic [W-1:0]   fi_mask   = '0;
        logic [3:0]     fi_state_mask [0:2] = '{default : 0};
    `endif
    
    // Fault injection register update
    `ifndef SYNTHESIS
        always_comb begin
            for (int i = 0; i < N/2; i++) begin 
                // If fault injection is triggered for this specific BF, flip bits
                y_lo[i] = (fi_enable_add[i]) ? (y_lo[i] ^ fi_mask) : y_lo[i];
                y_hi[i] = (fi_enable_sub[i]) ? (y_hi[i] ^ fi_mask) : y_hi[i];
                rw_address_in[i] = (fi_enable_addr_data[i]) ? (rw_address_in[i] ^ fi_mask) : rw_address_in[i];
                tw_address_in[i] = (fi_enable_addr_tw[i]) ? (tw_address_in[i] ^ fi_mask) : tw_address_in[i];
            end 
        end
    `endif
    
endmodule

