`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 07/28/2026 04:27:21 PM
// Design Name: 
// Module Name: Winograd_7pt_BT_LUT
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


module Winograd_7pt_BT_LUT (
    input  logic [3:0] row_idx,    // Output b[0..8] (0 to 8)
    input  logic [2:0] col_idx,    // Input x[0..6] (0 to 6)
    output logic [1:0] coeff_code  // 2'b00: 0, 2'b01: +1, 2'b10: -1
);

    // Encoding Table:
    // Row 0: b0 = x0 + x1 + x2 + x3 + x4 + x5 + x6
    // Row 1: b1 = 0  + x1 + x2 + x3 + x4 + x5 + x6
    // Row 2: b2 = 0  + x1 - x2 + 0  + 0  - x5 + x6
    // Row 3: b3 = 0  + 0  - x2 + x3 + x4 - x5 + 0
    // Row 4: b4 = 0  + x1 + 0  - x3 - x4 + 0  + x6
    // Row 5: b5 = 0  + x1 + x2 + x3 - x4 - x5 - x6
    // Row 6: b6 = 0  + x1 - x2 + 0  + 0  + x5 - x6
    // Row 7: b7 = 0  + 0  - x2 + x3 - x4 + x5 + 0
    // Row 8: b8 = 0  + x1 + 0  - x3 + x4 + 0  - x6

    always_comb begin
        case ({row_idx, col_idx})
            // Row 0 (b0)
            {4'd0, 3'd0}: coeff_code = 2'b01; // +1
            {4'd0, 3'd1}: coeff_code = 2'b01;
            {4'd0, 3'd2}: coeff_code = 2'b01;
            {4'd0, 3'd3}: coeff_code = 2'b01;
            {4'd0, 3'd4}: coeff_code = 2'b01;
            {4'd0, 3'd5}: coeff_code = 2'b01;
            {4'd0, 3'd6}: coeff_code = 2'b01;

            // Row 1 (b1)
            {4'd1, 3'd0}: coeff_code = 2'b00; // 0
            {4'd1, 3'd1}: coeff_code = 2'b01;
            {4'd1, 3'd2}: coeff_code = 2'b01;
            {4'd1, 3'd3}: coeff_code = 2'b01;
            {4'd1, 3'd4}: coeff_code = 2'b01;
            {4'd1, 3'd5}: coeff_code = 2'b01;
            {4'd1, 3'd6}: coeff_code = 2'b01;

            // Row 2 (b2)
            {4'd2, 3'd0}: coeff_code = 2'b00;
            {4'd2, 3'd1}: coeff_code = 2'b01;
            {4'd2, 3'd2}: coeff_code = 2'b10; // -1
            {4'd2, 3'd3}: coeff_code = 2'b00;
            {4'd2, 3'd4}: coeff_code = 2'b00;
            {4'd2, 3'd5}: coeff_code = 2'b10; // -1
            {4'd2, 3'd6}: coeff_code = 2'b01;

            // Row 3 (b3)
            {4'd3, 3'd0}: coeff_code = 2'b00;
            {4'd3, 3'd1}: coeff_code = 2'b00;
            {4'd3, 3'd2}: coeff_code = 2'b10;
            {4'd3, 3'd3}: coeff_code = 2'b01;
            {4'd3, 3'd4}: coeff_code = 2'b01;
            {4'd3, 3'd5}: coeff_code = 2'b10;
            {4'd3, 3'd6}: coeff_code = 2'b00;

            // Row 4 (b4)
            {4'd4, 3'd0}: coeff_code = 2'b00;
            {4'd4, 3'd1}: coeff_code = 2'b01;
            {4'd4, 3'd2}: coeff_code = 2'b00;
            {4'd4, 3'd3}: coeff_code = 2'b10;
            {4'd4, 3'd4}: coeff_code = 2'b10;
            {4'd4, 3'd5}: coeff_code = 2'b00;
            {4'd4, 3'd6}: coeff_code = 2'b01;

            // Row 5 (b5)
            {4'd5, 3'd0}: coeff_code = 2'b00;
            {4'd5, 3'd1}: coeff_code = 2'b01;
            {4'd5, 3'd2}: coeff_code = 2'b01;
            {4'd5, 3'd3}: coeff_code = 2'b01;
            {4'd5, 3'd4}: coeff_code = 2'b10;
            {4'd5, 3'd5}: coeff_code = 2'b10;
            {4'd5, 3'd6}: coeff_code = 2'b10;

            // Row 6 (b6)
            {4'd6, 3'd0}: coeff_code = 2'b00;
            {4'd6, 3'd1}: coeff_code = 2'b01;
            {4'd6, 3'd2}: coeff_code = 2'b10;
            {4'd6, 3'd3}: coeff_code = 2'b00;
            {4'd6, 3'd4}: coeff_code = 2'b00;
            {4'd6, 3'd5}: coeff_code = 2'b01;
            {4'd6, 3'd6}: coeff_code = 2'b10;

            // Row 7 (b7)
            {4'd7, 3'd0}: coeff_code = 2'b00;
            {4'd7, 3'd1}: coeff_code = 2'b00;
            {4'd7, 3'd2}: coeff_code = 2'b10;
            {4'd7, 3'd3}: coeff_code = 2'b01;
            {4'd7, 3'd4}: coeff_code = 2'b10;
            {4'd7, 3'd5}: coeff_code = 2'b01;
            {4'd7, 3'd6}: coeff_code = 2'b00;

            // Row 8 (b8)
            {4'd8, 3'd0}: coeff_code = 2'b00;
            {4'd8, 3'd1}: coeff_code = 2'b01;
            {4'd8, 3'd2}: coeff_code = 2'b00;
            {4'd8, 3'd3}: coeff_code = 2'b10;
            {4'd8, 3'd4}: coeff_code = 2'b01;
            {4'd8, 3'd5}: coeff_code = 2'b00;
            {4'd8, 3'd6}: coeff_code = 2'b10;

            default: coeff_code = 2'b00;
        endcase
    end

endmodule
