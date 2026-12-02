`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 07/28/2026 05:01:54 PM
// Design Name: 
// Module Name: Winograd_7pt_Scalar_ROM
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


module Winograd_7pt_Scalar_ROM #(
    parameter integer W = 10,
    parameter logic [W-1:0] C_CONST [0:8] = '{
        10'd144, // c0
        10'd144, // c1
        10'd682, // c2
        10'd312, // c3
        10'd125, // c4
        10'd801, // c5
        10'd455, // c6
        10'd910, // c7
        10'd223  // c8
    }
)(
    input  logic [3:0]     idx,
    output logic [W-1:0] scalar_val
);

    assign scalar_val = (idx < 9) ? C_CONST[idx] : '0;

endmodule
