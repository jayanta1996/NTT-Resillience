`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 01/15/2026 10:11:27 AM
// Design Name: 
// Module Name: Mod_Add_Sub
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: Performs modular Addition or Subtraction w.r.t modulus q( prime or power of 2) basedon selector add_sub
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////

module Mod_Add_Sub #(
    parameter W = 8,
    parameter logic [W-1:0] Q  = 8'd251
)(
    input  logic                 clk,
    input  logic                 rst_n,
    input  logic                 enable,
    input  logic                 add_sub, // 1: Add, 0: Sub
    input  logic 		[W-1:0]  a,
    input  logic 		[W-1:0]  b,
    output logic        [W-1:0]  y,
    output logic                 done_add_sub
);

    logic signed [W:0] sum_raw;
    logic signed [W:0] diff_raw;

    // --- Combinational Calculation ---
    always_comb begin
        // Calculate raw Sum and Difference (A + B) and (A - B)
        // Extend A and B to W+1 bits to capture any overflow/carry
        sum_raw  = a + b;
        diff_raw = a - b; 
    end

    // --- Registered Output Logic ---
    always_ff @(posedge clk) begin
        if (!rst_n) begin
            y            <= 0;
            done_add_sub <= 0;
        end
        else begin
            done_add_sub <= 0; // Default low (pulsed)

            if (enable) begin
                done_add_sub <= 1'b1; // Operation finishes in 1 cycle now

                    if (add_sub) begin
                        // ADD: If sum >= modulus, subtract modulus. Otherwise keep sum.
                        if (sum_raw >= Q)
                            y <= sum_raw - Q;
                        else
                            y <= sum_raw[W-1:0];
                    end
                    else begin
                        // SUB: If result is negative, add modulus. Otherwise keep result.
                        if (diff_raw[W]) // Check sign bit
                            y <= diff_raw + Q;
                        else
                            y <= diff_raw[W-1:0];
                    end
                end
            end
        end

endmodule
