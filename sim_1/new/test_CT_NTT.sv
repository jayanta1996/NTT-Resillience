`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 07/21/2026 02:37:07 PM
// Design Name: 
// Module Name: test_CT_NTT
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


module test_CT_NTT( );

    parameter W = 8;
    parameter N = 8;
 
     localparam PERIOD = 10;
     localparam Q = 8'd251;
     localparam MU = 9'd261;    // 2^2W/Q solving the overestimation value
     localparam ADDR_OFF = $clog2(N);
     
     //Clk and reset
      logic clk, rst_n;
      always # (PERIOD/2) clk = ~clk;
        
     logic  enable;
     logic done_NTT;
     
     //Memory instance
     logic [W-1:0] data_mem [0:N-1];
     logic [2*W-1:0] data_in ;
     logic [2*ADDR_OFF -1:0] rw_address;
     logic  [2*W-1:0] data_out;
     logic          write_en; 
     always_ff @(posedge clk) begin
        if (write_en) begin
            data_mem[rw_address[2*ADDR_OFF-1:ADDR_OFF]] <= data_out[2*W-1:W];
            data_mem[rw_address[ADDR_OFF-1:0]] <= data_out[W-1:0];
        end
        else begin
            data_in[2*W-1:W] <= data_mem[rw_address[2*ADDR_OFF-1:ADDR_OFF]];
            data_in[W-1:0]   <= data_mem[rw_address[ADDR_OFF-1:0]];
        end
     end    
     
     logic [W-1:0] twiddle_mem [0:N/2-1];
     logic [W-1:0] data_tw;
     logic [$clog2(N/2)-1:0] tw_address;
     always_ff @(posedge clk) begin
        data_tw <= twiddle_mem[tw_address];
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
    
     task write_tw_mem (
        input int N,
        input int Q
    );
        for (int i = 0; i < N/2; i++) begin
            twiddle_mem[i] = W'($urandom) % Q;
        end
    endtask

     
     //Module Instance
     CT_NTT #(N, W, Q, MU) ct_ntt (clk, rst_n, enable, done_NTT, data_in, rw_address, data_out, write_en, data_tw, tw_address );
     
     initial begin
        clk = 0;
        rst_n = 0; enable = 0;
        #10 rst_n = 1; write_data_mem (N, Q); write_tw_mem (N, Q);
        #30 enable = 1;
        #10 enable = 0;
        wait(done_NTT);
        #100;
        $finish;
     end 
     
endmodule
