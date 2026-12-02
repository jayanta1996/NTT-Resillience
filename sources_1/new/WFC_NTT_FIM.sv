`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 09/02/2026 10:14:31 AM
// Design Name: 
// Module Name: WFC_NTT_FIM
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


module WFC_NTT_FIM #(
    parameter integer W = 32,
    parameter integer N = 1008,
    parameter logic [W-1:0] Q_MOD    = 32'hFFFF_FFF1,
    parameter logic [W:0]   MU_CONST = 33'h1_0000_0001
)(
    input  logic                   clk,
    input  logic                   rst_n,
    input  logic                   start,
    
    // Memory Bus Interface
    input  logic [2*W-1:0]         data_in,
    output logic [$clog2(N/2)-1:0] rw_address,
    output logic [2*W-1:0]         data_out,
    output logic                   write_en,
    output logic                   done_NTT
);

    typedef enum logic [7:0] {
        ST_IDLE         = 8'b00000001,
        ST_STAGE_7      = 8'b00000010,   // 144 transforms of size 7
        ST_STAGE_9      = 8'b00000100,   // 112 transforms of size 9
        ST_STAGE_16     = 8'b00001000 ,  // 63 transforms of size 16
        ST_LOAD_VEC     = 8'b00010000,  // Load transform vector into WFC registers
        ST_EXEC_WFC     = 8'b00100000,  // Execute Winograd Folded Core
        ST_STORE_VEC    = 8'b01000000, // Write back results to memory
        ST_DONE         = 8'b10000000
    } state_t;
    
    // Triplicated Registers with Synthesis Attributes
    (* DONT_TOUCH = "TRUE" *) state_t state_r1, state_r2, state_r3;
    state_t state, next_state;
    
    // Majority Voter Logic (Combinational)
    // Computes voted current_state to mask any SEU on r1, r2, or r3
    always_comb begin
        state = state_t'((state_r1 & state_r2) | 
                         (state_r2 & state_r3) | 
                         (state_r1 & state_r3));
    end
    state_t state, next_state, current_stage;
    
    // Control Registers & Counters
    logic [1:0] kernel_mode;  // 2'b00: 7-pt, 2'b01: 9-pt, 2'b10: 16-pt
    logic [7:0] outer_cnt;    // Iteration count for current stage (up to 144)
    logic [3:0] inner_cnt;    // Dual-word index within current WFC batch
    
    // Winograd Folded Core Data Registers
    logic [W-1:0] vec_reg [0:15];
    logic [W-1:0] res_reg [0:15];
    logic wfc_start, wfc_done;

    //Module Instantiation
    WFC_FIM #(W, Q_MOD, MU_CONST) WFC 
        (.clk(clk), .rst_n(rst_n), .start(wfc_start), .kernel_mode(kernel_mode), .vec_in(vec_reg), .vec_out(res_reg), .core_done(wfc_done));
      
    // Address Generation Logic (CRT PFA Indexing)
    // Dual-word address mapping for 2-packed coefficients
    logic [15:0] crt_elem_idx;
    always_comb begin
        case (current_stage)
            ST_STAGE_7: begin
                // outer_cnt spans [0..143], inner_cnt spans [0..3] (7 points packed into 4 dual-words)
                crt_elem_idx = ((outer_cnt % 9) * 112 + (outer_cnt / 9) * 63 + (inner_cnt * 2) * 144) % N;
            end
            ST_STAGE_9: begin
                // outer_cnt spans [0..111], inner_cnt spans [0..4] (9 points packed into 5 dual-words)
                crt_elem_idx = ((outer_cnt % 7) * 144 + (outer_cnt / 7) * 63 + (inner_cnt * 2) * 112) % N;
            end
            ST_STAGE_16: begin
                // outer_cnt spans [0..62], inner_cnt spans [0..7] (16 points packed into 8 dual-words)
                crt_elem_idx = ((outer_cnt % 7) * 144 + (outer_cnt / 7) * 112 + (inner_cnt * 2) * 63) % N;
            end
            default: crt_elem_idx = '0;
        endcase

        // Map element index (0 to 1007) to dual-word memory address (0 to 503)
        rw_address = crt_elem_idx[15:1];
    end  
    
    // FSM State Register
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state         <= ST_IDLE;
            current_stage <= ST_STAGE_7;
        end else begin
            state <= next_state;
            
            // Track active PFA stage
            if (state == ST_STAGE_7)       current_stage <= ST_STAGE_7;
            else if (state == ST_STAGE_9)  current_stage <= ST_STAGE_9;
            else if (state == ST_STAGE_16) current_stage <= ST_STAGE_16;
        end
    end

    always_comb begin
        next_state = state;
        done_NTT   = 1'b0;
        write_en   = 1'b0;
        wfc_start  = 1'b0;
        
        case (current_stage)
            ST_STAGE_7:  kernel_mode = 2'b00;
            ST_STAGE_9:  kernel_mode = 2'b01;
            ST_STAGE_16: kernel_mode = 2'b10;
            default:     kernel_mode = 2'b00;
        endcase

        case (state)
            ST_IDLE: begin
                if (start) next_state = ST_STAGE_7;
            end

            // --- Stage Transitions ---
            ST_STAGE_7:  next_state = ST_LOAD_VEC;
            ST_STAGE_9:  next_state = ST_LOAD_VEC;
            ST_STAGE_16: next_state = ST_LOAD_VEC;

            // --- Execution Cycle ---
            ST_LOAD_VEC: begin
                case (kernel_mode)
                    2'b00: if (inner_cnt == 4-1) next_state = ST_EXEC_WFC; // 7-point (4 words)
                    2'b01: if (inner_cnt == 5-1) next_state = ST_EXEC_WFC; // 9-point (5 words)
                    2'b10: if (inner_cnt == 8-1) next_state = ST_EXEC_WFC; // 16-point (8 words)
                endcase
            end

            ST_EXEC_WFC: begin
                wfc_start = 1'b1;
                if (wfc_done) next_state = ST_STORE_VEC;
            end

            ST_STORE_VEC: begin
                write_en = 1'b1;
                case (kernel_mode)
                    2'b00: begin
                        if (inner_cnt == 4-1) begin
                            if (outer_cnt == 144-1) next_state = ST_STAGE_9;
                            else                    next_state = ST_LOAD_VEC;
                        end
                    end
                    2'b01: begin
                        if (inner_cnt == 5-1) begin
                            if (outer_cnt == 112-1) next_state = ST_STAGE_16;
                            else                    next_state = ST_LOAD_VEC;
                        end
                    end
                    2'b10: begin
                        if (inner_cnt == 8-1) begin
                            if (outer_cnt == 63-1)  next_state = ST_DONE;
                            else                    next_state = ST_LOAD_VEC;
                        end
                    end
                endcase
            end

            ST_DONE: begin
                done_NTT   = 1'b1;
                next_state = ST_IDLE;
            end
        endcase
    end

    // -------------------------------------------------------------------------
    // Memory Addressing & Data Streaming Logic
    // -------------------------------------------------------------------------
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            outer_cnt <= '0;
            inner_cnt <= '0;
            data_out  <= '0;
            for (int i = 0; i < 16; i++) vec_reg[i] <= '0;
        end else begin
            case (state)
                ST_STAGE_7, ST_STAGE_9, ST_STAGE_16: begin
                    inner_cnt <= '0;
                end

                ST_LOAD_VEC: begin
                    // Store dual-word into array
                    vec_reg[{inner_cnt, 1'b0}] <= data_in[W-1:0];
                    vec_reg[{inner_cnt, 1'b1}] <= data_in[2*W-1:W];
                    inner_cnt <= inner_cnt + 1'b1;
                end

                ST_EXEC_WFC: begin
                    inner_cnt <= '0;
                end

                ST_STORE_VEC: begin
                    // Pack array results to memory word
                    data_out  <= {res_reg[{inner_cnt, 1'b1}], res_reg[{inner_cnt, 1'b0}]};
                    inner_cnt <= inner_cnt + 1'b1;

                    // Advance outer counter when finishing a vector
                    if ((kernel_mode == 2'b00 && inner_cnt == 4-1) ||
                        (kernel_mode == 2'b01 && inner_cnt == 5-1) ||
                        (kernel_mode == 2'b10 && inner_cnt == 8-1)) begin
                        
                        inner_cnt <= '0;
                        if ((kernel_mode == 2'b00 && outer_cnt == 144-1) ||
                            (kernel_mode == 2'b01 && outer_cnt == 112-1) ||
                            (kernel_mode == 2'b10 && outer_cnt == 63-1)) begin
                            outer_cnt <= '0; // Reset for next stage
                        end else begin
                            outer_cnt <= outer_cnt + 1'b1;
                        end
                    end
                end

                default: begin
                    inner_cnt <= '0;
                end
            endcase
        end
    end

endmodule

