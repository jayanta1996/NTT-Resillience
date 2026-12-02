`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 07/29/2026 01:57:18 PM
// Design Name: 
// Module Name: test_GT_WFC_NTT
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


module test_GT_WFC_NTT();

    parameter W = 10;
    parameter N = 1008;
 
     localparam PERIOD = 10;
     localparam Q = 10'd1009;
     localparam MU = 11'd1037;    // 2^2W/Q -2 solving the overestimation value
     localparam ADDR_OFF = $clog2(N/2);
     
     //Clk and reset
      logic clk, rst_n;
      always # (PERIOD/2) clk = ~clk;
        
     logic  enable;
     logic done_NTT;
     
     //Memory instance
     logic [W-1:0] data_mem [0:N-1];
     logic [2*W-1:0] data_in ;
     logic [ADDR_OFF -1:0] rw_address;
     logic  [2*W-1:0] data_out;
     logic          write_en; 
     always_ff @(posedge clk) begin
        if (write_en) begin
            data_mem[2*rw_address +1] <= data_out[2*W-1:W];
            data_mem[2*rw_address] <= data_out[W-1:0];
        end
        else begin
            data_in[2*W-1:W] <= data_mem[2*rw_address + 1];
            data_in[W-1:0]   <= data_mem[2*rw_address];
        end
     end    
     
     //Write to memory
     task write_data_mem (
        input int N,
        input int Q
    );
        for (int i = 0; i < N; i++) begin
            data_mem[i] = W'($urandom) % Q;
        end
    endtask
    
     //Module Instance
     WFC_NTT #(W, N, Q, MU) wfc_ntt (clk, rst_n, enable, data_in, rw_address, data_out, write_en, done_NTT );
     
     initial begin
        clk = 0;
        rst_n = 0; enable = 0;
        #10 rst_n = 1; write_data_mem (N, Q); 
        #30 enable = 1;
        #10 enable = 0;
        wait(done_NTT);
        #100;
        $finish;
     end 
     
endmodule