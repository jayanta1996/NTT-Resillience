`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 07/28/2026 04:25:17 PM
// Design Name: 
// Module Name: Winograd_7pt_A_LUT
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


module Winograd_7pt_A_LUT (
    input  logic [2:0] row_idx,    // Output row y[0..6] (0 to 6)
    input  logic [3:0] col_idx,    // Winograd product m[0..8] (0 to 8)
    output logic [1:0] coeff_code  // 2'b00: 0, 2'b01: +1, 2 me'b10: -1, 2'b11: +2
);

    // Encoding Table:
    // Row 0: y0 = m0 + m1 + m2 + m3 + m4 + m5 + m6 + m7 + m8
    // Row 1: y1 = m0 + m1 + m2 + m3 + m4 + 0  + 0  + m7 + m8
    // Row 2: y2 = m0 + m1 - m2 + 0  + 0  + m5 + m6 + m7 - m8
    // Row 3: y3 = m0 + m1 + m2 - m3 - m4 + 0  + 0  - m7 - m8
    // Row 4: y4 = m0 + m1 - m2 + 0  + 0  - m5 - m6 - m7 + m8
    // Row 5: y5 = m0 - m1 - m2 + m3 - m4 + 0  + 0  + m7 + m8
    // Row 6: y6 = m0 - m1 + m2 - m3 + m4 + 0  + 0  - m7 - m8

    always_comb begin
        case ({row_idx, col_idx})
            // Row 0 (y0)
            {3'd0, 4'd0}: coeff_code = 2'b01; // +1
            {3'd0, 4'd1}: coeff_code = 2'b01;
            {3'd0, 4'd2}: coeff_code = 2'b01;
            {3'd0, 4'd3}: coeff_code = 2'b01;
            {3'd0, 4'd4}: coeff_code = 2'b01;
            {3'd0, 4'd5}: coeff_code = 2'b01;
            {3'd0, 4'd6}: coeff_code = 2'b01;
            {3'd0, 4'd7}: coeff_code = 2'b01;
            {3'd0, 4'd8}: coeff_code = 2'b01;

            // Row 1 (y1)
            {3'd1, 4'd0}: coeff_code = 2'b01;
            {3'd1, 4'd1}: coeff_code = 2'b01;
            {3'd1, 4'd2}: coeff_code = 2'b01;
            {3'd1, 4'd3}: coeff_code = 2'b01;
            {3'd1, 4'd4}: coeff_code = 2'b01;
            {3'd1, 4'd5}: coeff_code = 2'b00; // 0
            {3'd1, 4'd6}: coeff_code = 2'b00; // 0
            {3'd1, 4'd7}: coeff_code = 2'b01;
            {3'd1, 4'd8}: coeff_code = 2'b01;

            // Row 2 (y2)
            {3'd2, 4'd0}: coeff_code = 2'b01;
            {3'd2, 4'd1}: coeff_code = 2'b01;
            {3'd2, 4'd2}: coeff_code = 2'b10; // -1
            {3'd2, 4'd3}: coeff_code = 2'b00;
            {3'd2, 4'd4}: coeff_code = 2'b00;
            {3'd2, 4'd5}: coeff_code = 2'b01;
            {3'd2, 4'd6}: coeff_code = 2'b01;
            {3'd2, 4'd7}: coeff_code = 2'b01;
            {3'd2, 4'd8}: coeff_code = 2'b10; // -1

            // Row 3 (y3)
            {3'd3, 4'd0}: coeff_code = 2'b01;
            {3'd3, 4'd1}: coeff_code = 2'b01;
            {3'd3, 4'd2}: coeff_code = 2'b01;
            {3'd3, 4'd3}: coeff_code = 2'b10; // -1
            {3'd3, 4'd4}: coeff_code = 2'b10; // -1
            {3'd3, 4'd5}: coeff_code = 2'b00;
            {3'd3, 4'd6}: coeff_code = 2'b00;
            {3'd3, 4'd7}: coeff_code = 2'b10; // -1
            {3'd3, 4'd8}: coeff_code = 2'b10; // -1

            // Row 4 (y4)
            {3'd4, 4'd0}: coeff_code = 2'b01;
            {3'd4, 4'd1}: coeff_code = 2'b01;
            {3'd4, 4'd2}: coeff_code = 2'b10;
            {3'd4, 4'd3}: coeff_code = 2'b00;
            {3'd4, 4'd4}: coeff_code = 2'b00;
            {3'd4, 4'd5}: coeff_code = 2'b10;
            {3'd4, 4'd6}: coeff_code = 2'b10;
            {3'd4, 4'd7}: coeff_code = 2'b10;
            {3'd4, 4'd8}: coeff_code = 2'b01;

            // Row 5 (y5)
            {3'd5, 4'd0}: coeff_code = 2'b01;
            {3'd5, 4'd1}: coeff_code = 2'b10;
            {3'd5, 4'd2}: coeff_code = 2'b10;
            {3'd5, 4'd3}: coeff_code = 2'b01;
            {3'd5, 4'd4}: coeff_code = 2'b10;
            {3'd5, 4'd5}: coeff_code = 2'b00;
            {3'd5, 4'd6}: coeff_code = 2'b00;
            {3'd5, 4'd7}: coeff_code = 2'b01;
            {3'd5, 4'd8}: coeff_code = 2'b01;

            // Row 6 (y6)
            {3'd6, 4'd0}: coeff_code = 2'b01;
            {3'd6, 4'd1}: coeff_code = 2'b10;
            {3'd6, 4'd2}: coeff_code = 2'b01;
            {3'd6, 4'd3}: coeff_code = 2'b10;
            {3'd6, 4'd4}: coeff_code = 2'b01;
            {3'd6, 4'd5}: coeff_code = 2'b00;
            {3'd6, 4'd6}: coeff_code = 2'b00;
            {3'd6, 4'd7}: coeff_code = 2'b10;
            {3'd6, 4'd8}: coeff_code = 2'b10;

            default: coeff_code = 2'b00;
        endcase
    end

endmodule
