`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 01/26/2026 03:29:41 PM
// Design Name: 
// Module Name: test_mod_mult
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


module test_mod_mult( );

 parameter W = 8;
 
 localparam PERIOD = 10;
 localparam Q  = 8'd251;
 localparam MU = 9'd261;    // 2^64/Q solving the overestimation value
 
 //Clk and reset
  logic clk, rst_n;
  always # (PERIOD/2) clk = ~clk;
    
 logic  enable;
 logic [W-1:0]  a;       
 logic [W-1:0]  b;       
 logic [W-1:0]  y;
 logic done_mul;
 
 //Mod_mult #(W, Q, MU) modmult (clk, rst_n, enable, a,b,y,done_mul);
 Mod_mult #(W, Q, MU) modmult (clk, rst_n, enable, a,b,y,done_mul);
 
 initial begin
    clk = 0;
    rst_n = 0; enable <= 0;
    #10 rst_n = 1;
    @(posedge clk) enable <= 1; a= 8'd100; b= 8'd200;   //Not activating the correction
    @(posedge clk) enable <= 1; a= 8'd250; b= 8'd250;   //activating the correction
    @(posedge clk)enable <= 0;
    wait(done_mul);
    #100;
    $finish;
 end 



endmodule
