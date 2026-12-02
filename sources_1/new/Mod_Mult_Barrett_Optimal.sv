`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 09/07/2026 03:42:44 PM
// Design Name: 
// Module Name: Mod_Mult_Barrett_Optimal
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


module Mod_Mult_Barrett_Optimal #(
    parameter W = 32,
    parameter logic [W-1:0] Q_MOD  = 32'd8380417,
    parameter logic [2*W-1:0]  MU_CONST = 64'h225C17D04
)(
    input  logic             clk,
    input  logic             rst_n,
    input  logic             enable,
    input  logic [W-1:0]     a,
    input  logic [W-1:0]     b,
    output logic [W-1:0]     y,
    output logic             done_mult
);
    // Split MU_CONST into two 32-bit parts
    localparam [31:0] MU_HI = MU_CONST[63:32];
    localparam [31:0] MU_LO = MU_CONST[31:0];
    
    // ==========================================
    // Control & Data Alignment Pipeline
    // ==========================================
    logic [8:0] valid_sr;
    
    always_ff @(posedge clk) begin
        if (!rst_n) begin
            valid_sr <= '0;
        end else begin
            valid_sr <= {valid_sr[7:0], enable};
        end
    end

    // ==========================================
    // PHASE 1: Native 32x32 Multiply (4 Cycles)
    // P = A * B
    // ==========================================
    //(* use_dsp = "yes" *) logic [31:0] a_reg, b_reg;
    (* use_dsp = "yes" *) logic [63:0] p_raw;
    assign p_raw = $unsigned(a) * $unsigned(b); 

    (* use_dsp = "yes" *) logic [63:0] p_pipe [0:3]; 
    
    always_ff @(posedge clk) begin
        // The synthesis tool will absorb these registers into the 
        // AREG, BREG, MREG, and PREG of 4 cascaded DSP48E2 slices.
        //a_reg <= $unsigned(a);
        //b_reg <= $unsigned(b);
        //p_raw <= a_reg * b_reg;
        p_pipe[0] <= p_raw;
        p_pipe[1] <= p_pipe[0];
        p_pipe[2] <= p_pipe[1];
        p_pipe[3] <= p_pipe[2]; 
    end
    
    // We need to delay P_lo to align with Phase 3
    logic [31:0] p_lo_sr [0:3];
    always_ff @(posedge clk) begin
        p_lo_sr[0] <= p_pipe[3][31:0];
        for (int i=1; i<4; i++) p_lo_sr[i] <= p_lo_sr[i-1];
    end

    // ==========================================
    // PHASE 2: Quotient Estimation (3 Cycles)
    // Q_est = (P_hi * mu) >> 64
    // ==========================================
    // We only need the top 32 bits of P. 
    //(* mult_style = "lut", use_dsp = "no" *) logic [95:0] q_est_raw; // 32-bit * 64-bit
    (* use_dsp = "yes" *) logic [31:0] p_hi_reg;
    assign p_hi_reg = p_pipe[3][63:32];
    (* use_dsp = "yes" *) logic [63:0] q_hi_part; // P_hi * MU_HI
    assign q_hi_part = $unsigned(p_hi_reg) * $unsigned(MU_HI);
    (* use_dsp = "yes" *) logic [63:0] q_lo_part; // P_hi * MU_LO
    assign q_lo_part = $unsigned(p_hi_reg) * $unsigned(MU_LO);
    //assign q_est_raw = $unsigned(p_pipe[3][63:32]) * $unsigned(MU_CONST);
    
    (* use_dsp = "yes" *) logic [95:0] q_est_pipe [0:2];
    
    always_ff @(posedge clk) begin
        // Multiplies top 32 bits of P by the 64-bit constant mu
        //p_hi_reg <= p_pipe[3][63:32];
        //q_hi_part <= $unsigned(p_hi_reg) * $unsigned(MU_HI);
        //q_lo_part <= $unsigned(p_hi_reg) * $unsigned(MU_LO);
        q_est_pipe[0] <= q_hi_part[63:32] + q_lo_part[63];
        q_est_pipe[1] <= q_est_pipe[0];
        q_est_pipe[2] <= q_est_pipe[1];
    end

    logic [31:0] q_est;
    assign q_est = q_est_pipe[2][95:64]; // Shift right by 64

    // ==========================================
    // PHASE 3: Fused Multiply-Subtract (1 Cycles)
    // R = P_lo - (Q_est * q)
    // ==========================================
    // By writing it this way, the synthesis tool infers the DSP C-port.
    // DSP operation: C - (A * B)
    (* use_dsp = "yes" *) logic [31:0] r_raw;
    logic [31:0] r_pipe;
    
    always_ff @(posedge clk) begin
        // Cycle 8: Compute the multiplier part (MREG)
        r_pipe <= $unsigned(q_est) * $unsigned(Q_MOD);
        
        // Cycle 9: Compute the subtraction using the delayed P_lo (PREG / C-Port)
        r_raw  <= p_lo_sr[3] - r_pipe;
    end

    // ==========================================
    // Output Assignment (RNS Guarantee)
    // ==========================================
    // Because your inputs are strictly RNS (A < q, B < q), the Barrett 
    // approximation error is at most 1. We only need one conditional subtract.
    always_ff @(posedge clk) begin
        if (!rst_n) begin
            y <= '0;
            done_mult <= 1'b0;
        end else begin
            if (r_raw >= Q_MOD) begin 
                y <= r_raw - Q_MOD;
                done_mult <= valid_sr[8];
            end 
            else begin  
                y <= r_raw;
                done_mult <= valid_sr[8];
            end 
        end
    end

endmodule

