`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 06/02/2026 10:10:04 AM
// Design Name: 
// Module Name: test_modaddsub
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


module test_modaddsub();
    
    localparam W = 8;
    localparam PERIOD = 10;
    
    //Clk and reset
    logic clk, rst_n;
    always # (PERIOD/2) clk = ~clk;
        
    logic  enable;
    logic add_sub;
    logic [W-1:0]  a;       
    logic [W-1:0]  b;       
    logic [W-1:0]  y;
    logic done;
     
    Mod_Add_Sub modaddsub (clk, rst_n, enable, add_sub, a,b,y,done);
     
     initial begin
        clk = 0;
        rst_n = 0; enable = 0;
        #10 rst_n = 1;
        #35 enable = 1; a= 8'd170; b= 8'd120; add_sub = 1;  //Testing the addition +q
        #10 enable = 1; a= 8'd170; b= 8'd120; add_sub = 0;  //testing the subtraction <q
        #10 enable = 1; a= 8'd90; b= 8'd120; add_sub = 0;   //Testing the subtraction -q
        #10 enable = 0;
        wait(done);
        #100;
        $finish;
     end 
endmodule
