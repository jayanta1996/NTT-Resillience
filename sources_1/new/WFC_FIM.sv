`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 09/02/2026 10:04:31 AM
// Design Name: 
// Module Name: WFC_FIM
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


module WFC_FIM #(
    parameter integer W = 10,
    parameter logic [W-1:0] Q_MOD    = 10'd1009,
    parameter logic [W:0]   MU_CONST = 11'd1039, // Barrett mu = floor(2^(2W)/Q_MOD)
    parameter BT_MEM = "Winograd_bt.mem",
    parameter A_MEM = "Winograd_a.mem",
    parameter C_MEM = "Winograd_c.mem"
)(
    input  logic             clk,
    input  logic             rst_n,
    input  logic             start,
    input  logic [1:0]       kernel_mode, // 2'b00: 7-point, 2'b01: 9-point, 2'b10: 16-point
    
    // External Stream / Register Interface (Consumes single words up to max size 16)
    input  logic [W-1:0]     vec_in  [0:15],
    output logic [W-1:0]     vec_out [0:15],
    output logic             core_done
);
    logic [1:0] bt_rom [0:1023]; // Distributed LUT-ROM
    logic [1:0] a_rom [0:1023]; // Distributed LUT-ROM
    logic [W-1:0] c_rom [0:1023]; // Distributed LUT-ROM
    initial begin
        $readmemb(BT_MEM, bt_rom);
        $readmemb(A_MEM, a_rom);
        $readmemh(C_MEM, c_rom);
    end
    
    // -------------------------------------------------------------------------
    // Internal State Machine & Register Arrays
    // -------------------------------------------------------------------------
    //One-hot state encoding
    typedef enum logic [4:0] {
        ST_IDLE         = 5'b00001,
        ST_PRE_ADD      = 5'b00010 ,     // Execute B^T additions/subtractions
        ST_SCALAR_MUL   = 5'b00100,  // Execute Winograd scalar multiplications
        ST_POST_ADD     = 5'b01000,    // Execute A additions/subtractions
        ST_DONE         = 5'b10000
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

    // Working Registers
    logic [W-1:0] b_stage [0:17];
    logic [W-1:0] m_stage [0:17];
    logic [W-1:0] a_stage [0:17];
    
    // Accumulation and Counter Indexing
    logic [3:0] row_cnt;
    logic [4:0] col_cnt;
    logic [W-1:0] accum_reg;
    
    // LUT Signals (7-Point Mode)
    logic [1:0] bt_coeff;
    logic [1:0] a_coeff;
    logic [W-1:0] c_scalar;
    
    // Address Calculation Signals
    logic [4:0] base_offset;
    logic [4:0] max_col;
    logic [4:0] max_row;
    logic [10:0] read_addr;

    logic         addsub_en;
    logic         addsub_mode; // 1: Add, 0: Sub
    logic [W-1:0] addsub_a, addsub_b, addsub_y;
    logic         addsub_done, add_sub_fault;

    logic         mult_en;
    logic [W-1:0] mult_a, mult_b, mult_y;
    logic         mult_done, mult_fault;
    
    //Module Instantiation
    Mod_Add_Sub_residue #(W, Q_MOD) modaddsub 
        (.clk(clk), .rst_n(rst_n), .enable(addsub_en), .add_sub(addsub_mode), .a(addsub_a), .b(addsub_b), .y(addsub_y), .done_add_sub(addsub_done), .add_sub_fault(add_sub_fault));

    Mod_mult_residue #(W, Q_MOD, MU_CONST) modmult 
        (.clk(clk), .rst_n(rst_n), .enable(mult_en), .a(mult_a), .b(mult_b), .y(mult_y), .done_mult(mult_done), .mult_fault(mult_fault));
        
    // Dynamic Address & Offset Generation Logic
    always_comb begin
        case (kernel_mode)
            2'b00: begin // N = 7
                if (state == ST_PRE_ADD) begin base_offset = 5'd0; max_col = 5'd6; max_row = 5'd8;  end       // B^T 
                if (state == ST_SCALAR_MUL) begin base_offset = 5'd0;  max_col = 5'd8;              end    // C 
                if (state == ST_POST_ADD) begin base_offset = 5'd0; max_col = 5'd8; max_row = 5'd6; end      // A 
            end

            2'b01: begin // N = 9
                if (state == ST_PRE_ADD) begin base_offset = 5'd9; max_col = 5'd8; max_row = 5'd10;  end          // B^T 
                if (state == ST_SCALAR_MUL) begin base_offset = 5'd1; max_col = 5'd10;               end        // C 
                if (state == ST_POST_ADD) begin base_offset = 5'd7; max_col = 5'd10; max_row = 5'd8; end         // A 
            end

            2'b10: begin // N = 16
                if (state == ST_PRE_ADD) begin base_offset = 5'd20; max_col = 5'd15; max_row = 5'd8;  end      // B^T 
                if (state == ST_SCALAR_MUL) begin base_offset = 5'd2; max_col = 5'd17;                end        // C 
                if (state == ST_POST_ADD) begin base_offset = 5'd16; max_col = 5'd17; max_row = 5'd15;end         // A 
            end

            default: begin
                base_offset = 5'd0;
                max_col    = 5'd0;
            end
        endcase

        // Flat Address Translation: Offset + (Row * Num_Cols) + Col
        read_addr    = base_offset + (row_cnt * (max_col+1)) + col_cnt;
        bt_coeff = bt_rom[read_addr];
        a_coeff = a_rom[read_addr];
        c_scalar = c_rom[read_addr];
    end
    
    // Control FSM
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state    <= ST_IDLE;
        end else begin
            state <= next_state;
        end
    end

    always_comb begin
        next_state = state;
        core_done  = 1'b0;

        case (state)
            ST_IDLE: begin
                if (start) next_state = ST_PRE_ADD;
            end

            ST_PRE_ADD: begin
                if (row_cnt == max_row && col_cnt == max_col && addsub_done && !add_sub_fault) next_state = ST_SCALAR_MUL;
            end

            ST_SCALAR_MUL: begin
                if (col_cnt == max_col && mult_done && !mult_fault) next_state = ST_POST_ADD;
            end

            ST_POST_ADD: begin
                if (row_cnt == max_row && col_cnt == max_col && addsub_done && !add_sub_fault) next_state = ST_DONE;
            end

            ST_DONE: begin
                core_done  = 1'b1;
                next_state = ST_IDLE;
            end

            default: next_state = ST_IDLE;
        endcase
    end
    
    // Execution Unit Multiplexing & Data-Path Logic
    always_comb begin
        // Default assignments to prevent latches
        addsub_en   = 1'b0;
        addsub_mode = 1'b1; // Default Add
        addsub_a    = '0;
        addsub_b    = '0;
        mult_en     = 1'b0;
        mult_a      = '0;
        mult_b      = '0;

        case (state)
            ST_PRE_ADD: begin
                addsub_en   = 1'b1;
                addsub_mode = (bt_coeff == 2'b01) ? 1'b1 : 1'b0; // 2'b01: +1, 2'b10: -1
                addsub_a    = accum_reg;
                addsub_b    = (bt_coeff == 2'b00) ? '0 : vec_in[col_cnt];
            end

            ST_SCALAR_MUL: begin
                mult_en = 1'b1;
                mult_a  = b_stage[col_cnt];
                mult_b  = c_scalar;
            end

            ST_POST_ADD: begin
                addsub_en   = 1'b1;
                addsub_mode = (a_coeff == 2'b01) ? 1'b1 : 1'b0; // 2'b01: +1, 2'b10: -1
                addsub_a    = accum_reg;
                addsub_b    = (a_coeff == 2'b00) ? '0 : m_stage[col_cnt];
            end

            default: ;
        endcase
    end

    // Working Register Latching Logic
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            row_cnt   <= '0;
            col_cnt   <= '0;
            accum_reg <= '0;
            b_stage <= '{default: '0};
            m_stage <= '{default: '0};
            a_stage <= '{default: '0};
            vec_out <= '{default: '0};
        end else begin
            case (state)
                ST_IDLE: begin
                    row_cnt   <= '0;
                    col_cnt   <= '0;
                    accum_reg <= '0;
                end
                
                // -------------------------------------------------------------
                // ST_PRE_ADD: Pre-processing Matrix Transformation (B Matrix)
                // -------------------------------------------------------------
                ST_PRE_ADD: begin
                    if (addsub_done && !add_sub_fault) begin
                        if (col_cnt == max_col) begin
                            // Save full row result & reset accumulator
                            b_stage[row_cnt] <= addsub_y;
                            accum_reg        <= '0;
                            col_cnt          <= '0;

                            if (row_cnt == max_row) row_cnt <= '0; // Completed all rows for B-stage
                            else row_cnt <= row_cnt + 1'b1;
                        end else begin
                            accum_reg <= addsub_y;
                            col_cnt   <= col_cnt + 1'b1;
                        end
                    end
                end

                // -------------------------------------------------------------
                // ST_SCALAR_MUL: Pointwise Scalar Multiplications (C Scalars)
                // -------------------------------------------------------------
                ST_SCALAR_MUL: begin
                    if (mult_done && !mult_fault) begin
                        m_stage[col_cnt] <= mult_y;

                        if (col_cnt == max_col) begin
                            col_cnt   <= '0;
                            row_cnt   <= '0;
                            accum_reg <= '0;
                        end else begin
                            col_cnt <= col_cnt + 1'b1;
                        end
                    end 
                end

                // -------------------------------------------------------------
                // ST_POST_ADD: Post-processing Matrix Transformation (A Matrix)
                // -------------------------------------------------------------
                ST_POST_ADD: begin
                    if (addsub_done && !add_sub_fault) begin
                        if (col_cnt == max_col) begin
                            a_stage[row_cnt] <= addsub_y;
                            accum_reg        <= '0;
                            col_cnt          <= '0;

                            if (row_cnt == max_row) row_cnt <= '0; // Completed all rows for B-stage
                            else row_cnt <= row_cnt + 1'b1;
                        end else begin
                            accum_reg <= addsub_y;
                            col_cnt   <= col_cnt + 1'b1;
                        end
                    end 
                end

                // -------------------------------------------------------------
                // ST_DONE: Drive Final Output Buffer
                // -------------------------------------------------------------
                ST_DONE: begin
                    for (int i = 0; i < 16; i++) begin
                        vec_out[i] <= a_stage[i];
                    end
                end

                default: ;
            endcase
        end
    end

endmodule
