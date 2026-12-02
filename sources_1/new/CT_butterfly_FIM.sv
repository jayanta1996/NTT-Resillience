`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 07/29/2026 06:19:04 PM
// Design Name: 
// Module Name: CT_butterfly_FIM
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


module CT_Butterfly_FIM #(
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
    logic done;
    
    logic [W-1:0] res_add;
    logic start;
    logic done_add_mit;
    logic bitflip_vw;
    logic [W:0] x_lo_x2;

    always_comb begin
        // Modular addition: (x_lo + x_lo) mod q
        automatic logic [W:0] sum = x_lo << 1;
        x_lo_x2 = (sum >= Q) ? (sum - Q) : sum;
    end
    
    //Module Instantiation
    Mod_mult # (W, Q, MU) modmult 
        (.clk(clk), .rst_n(rst_n), .enable(start), .a(twiddle), .b(x_hi), .y(res_mult), .done_mult(done_mult));
    
    Mod_Add_Sub #(W, Q) modadd
        (.clk(clk), .rst_n(rst_n), .enable(done_mult), .add_sub(1'b1), .a(x_lo), .b(res_mult), .y(y_lo), .done_add_sub(done_add));
    
    Mod_Add_Sub #(W, Q) modsub
        (.clk(clk), .rst_n(rst_n), .enable(done_mult), .add_sub(1'b0), .a(x_lo), .b(res_mult), .y(y_hi), .done_add_sub(done_sub));
  
    //Bitflip detection
    Mod_Add_Sub #(W, Q) modadd_mit
        (.clk(clk), .rst_n(rst_n), .enable(done_add), .add_sub(1'b1), .a(y_lo), .b(y_hi), .y(res_add), .done_add_sub(done_add_mit));
    
    always_ff @(posedge clk) begin
        if (!rst_n) begin
            bitflip_vw <= 0;
            done <= 0;
        end 
        else begin
            bitflip_vw <= 0;
            done <= 0; 
            if (done_add_mit) begin
                if (res_add == x_lo_x2)begin 
                    done <= 1;
                end 
                else begin 
                    bitflip_vw <= 1;
                end 
           end
        end 
    end 
    assign start = enable || bitflip_vw;
    
    assign done_butterfly = done;
endmodule