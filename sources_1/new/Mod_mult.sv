`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 07/30/2026 10:35:03 AM
// Design Name: 
// Module Name: Mod_mult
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


module Mod_mult #(
    parameter W = 32,
    parameter logic [W-1:0] Q  = 32'hFFFF_FFF1,
    parameter logic [W:0]  MU = 33'h1_0000_0001
)(
    input  logic                 clk,
    input  logic                 rst_n,
    input  logic                 enable,
    input  logic 		[W-1:0]  a,       
    input  logic 		[W-1:0]  b,       
    output logic        [W-1:0]  y,
    output logic                 done_mult
);

    // --- 1. Calculate Product ---
    logic [2*W-1:0] p;
    always_comb p = $unsigned(a) * $unsigned(b);

    // --- 2. Barrett Reduction Signals ---
    logic [3*W:0]   p_mu_product; 
    logic [W:0]     q_est;        
    logic [W:0]     r_raw;        
    logic [W:0]     r_corr;  
        
    // --- Reduction Logic ---
    assign  p_mu_product = p * MU;
    assign  q_est        = p_mu_product >> (2*W); 
    assign  r_raw        = p[W:0] - (q_est * Q);
    always_comb begin
        // Conditional Correction & Tracking
        if (r_raw >= {1'b0, Q}) begin
             r_corr = r_raw - {1'b0, Q};
             if (r_corr >= {1'b0, Q}) begin 
                 r_corr = r_corr - {1'b0, Q};
             end
        end 
        else begin
             r_corr = r_raw;
        end
    end

    // --- 4. Registered Output ---
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            y          <= 0;
            done_mult  <= 0;
        end
        else begin
            done_mult  <= 0; // Default pulse low
            if (enable) begin
                done_mult  <= 1'b1;
                y          <= r_corr[W-1:0];
            end
        end
    end

endmodule
