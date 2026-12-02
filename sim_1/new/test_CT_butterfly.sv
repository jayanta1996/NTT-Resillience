`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 07/20/2026 01:47:34 PM
// Design Name: 
// Module Name: test_CT_butterfly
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


module test_CT_butterfly();

     parameter W = 8;
 
     localparam PERIOD = 10;
     localparam Q = 8'd251;
     localparam MU = 9'd259;    // 2^2W/Q -2 solving the overestimation value
     
     //Clk and reset
      logic clk, rst_n;
      always # (PERIOD/2) clk = ~clk;
        
     logic  enable;
     logic [W-1:0]  x_lo;       
     logic [W-1:0]  x_hi;       
     logic [W-1:0]  twiddle;
     logic [W-1:0]  y_lo;       
     logic [W-1:0]  y_hi;
     logic done_butterfly;
     
     CT_Butterfly #(W, Q, MU) ct_but (clk, rst_n, enable, x_lo, x_hi, twiddle, y_lo, y_hi, done_butterfly);
     
     initial begin
        clk = 0;
        rst_n = 0; enable = 0;
        #10 rst_n = 1;
        #30 enable = 1; x_lo = 8'd170; x_hi = 8'd135; twiddle = 8'd32;   //Not activating the correction
        #10 enable = 0;
        wait(done_butterfly);
        #100;
        $finish;
     end 
endmodule
