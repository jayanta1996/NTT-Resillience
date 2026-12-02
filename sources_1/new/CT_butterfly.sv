`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 07/19/2026 10:14:07 AM
// Design Name: 
// Module Name: CT_Butterfly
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


module CT_Butterfly #(
    parameter W = 32,
    parameter Q = 32'd17,
    parameter MU = 32'd35 
)(
    input clk,
    input rst_n,
    input enable,
    
    input  [W-1:0] x_lo,
    input  [W-1:0] x_hi,
    input  [W-1:0] twiddle,
    output [W-1:0] y_lo,
    output [W-1:0] y_hi,
    
    output done_butterfly
    );
    
    //Internal delays
//    localparam MULT_LATENCY = 10;
//    localparam ADDSUB_LATENCY = 3;
    
    //Internal wires
    logic [W-1:0] res_mult;
    logic done_mult;
    logic done_add, done_sub;
    
    //Module Instantiation
    Mod_mult # (W, Q, MU) modmult 
        (.clk(clk), .rst_n(rst_n), .enable(enable), .a(twiddle), .b(x_hi), .y(res_mult), .done_mult(done_mult));
    
    Mod_Add_Sub #(W, Q) modadd
        (.clk(clk), .rst_n(rst_n), .enable(done_mult), .add_sub(1'b1), .a(x_lo), .b(res_mult), .y(y_lo), .done_add_sub(done_add));
    
    Mod_Add_Sub #(W, Q) modsub
        (.clk(clk), .rst_n(rst_n), .enable(done_mult), .add_sub(1'b0), .a(x_lo), .b(res_mult), .y(y_hi), .done_add_sub(done_sub));
    
    assign done_butterfly = done_add & done_sub;
endmodule