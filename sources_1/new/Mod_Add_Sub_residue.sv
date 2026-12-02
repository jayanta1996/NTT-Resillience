`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 09/02/2026 08:44:15 AM
// Design Name: 
// Module Name: Mod_Add_Sub_residue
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


module Mod_Add_Sub_residue #(
    parameter W = 8,
    parameter logic [W-1:0] Q  = 8'd251
)(
    input  logic                 clk,
    input  logic                 rst_n,
    input  logic                 enable,
    input  logic                 add_sub, // 1: Add, 0: Sub
    input  logic 		[W-1:0]  a,
    input  logic 		[W-1:0]  b,
    output logic        [W-1:0]  y,
    output logic                 done_add_sub,
    output logic                 add_sub_fault
);

    logic signed [W:0] sum_raw;
    logic signed [W:0] diff_raw;

    // --- Combinational Calculation ---
    always_comb begin
        // Calculate raw Sum and Difference (A + B) and (A - B)
        // Extend A and B to W+1 bits to capture any overflow/carry
        sum_raw  = a + b;
        diff_raw = a - b; 
    end
    
    function automatic logic [1:0] mod3_reduce (input logic [31:0] val);
        logic [5:0] s1; // Max sum: 16 * 3 = 48  (requires 6 bits)
        logic [3:0] s2; // Max sum: 3 * 3  = 9   (requires 4 bits)
        logic [2:0] s3; // Max sum: 2 * 3  = 6   (requires 3 bits)

        // Stage 1: Add 16 2-bit chunks using explicitly bounded 3-bit additions
        s1 = ({1'b0, val[1:0]}   + {1'b0, val[3:2]})   +
            ({1'b0, val[5:4]}   + {1'b0, val[7:6]})   +
            ({1'b0, val[9:8]}   + {1'b0, val[11:10]}) +
            ({1'b0, val[13:12]} + {1'b0, val[15:14]}) +
            ({1'b0, val[17:16]} + {1'b0, val[19:18]}) +
            ({1'b0, val[21:20]} + {1'b0, val[23:22]}) +
            ({1'b0, val[25:24]} + {1'b0, val[27:26]}) +
            ({1'b0, val[29:28]} + {1'b0, val[31:30]});

        // Stage 2: s1 is 6 bits -> ONLY THREE 2-bit chunks (s1[1:0], s1[3:2], s1[5:4])
        s2 = {2'b0, s1[1:0]} + {2'b0, s1[3:2]} + {2'b0, s1[5:4]};

        // Stage 3: s2 is 4 bits -> ONLY TWO 2-bit chunks (s2[1:0], s2[3:2])
        s3 = {1'b0, s2[1:0]} + {1'b0, s2[3:2]};

        // Stage 4: Map 3-bit sum (0 to 6) directly to Modulo 3
        case (s3)
            3'd0, 3'd3, 3'd6: mod3_reduce = 2'd0;
            3'd1, 3'd4:       mod3_reduce = 2'd1;
            default:          mod3_reduce = 2'd2; // 2, 5,  7
        endcase
    endfunction
     logic [1:0] a_m, b_m, y_m;
    assign  a_m   = mod3_reduce(32'(a));
    assign  b_m   = mod3_reduce(32'(b));
    assign  y_m   = mod3_reduce(32'(y));
    // --- Registered Output Logic ---
    logic delay;
    localparam [1:0] Q_m = Q % 3;

    // Reduction status signals from your datapath
    // (replace with your datapath's carry/borrow or comparator flags)
    logic add_wrap, sub_wrap;
    logic [1:0] exp_add_m, exp_sub_m;

    // Modulo-3 predicted residues with wrap-around correction
    always_comb begin
        // For addition: (a_m + b_m - (add_wrap ? Q_m : 0)) % 3
        // Adding +3 prevents negative values before the % 3 operator
        if (sum_raw >= Q)
            exp_add_m = (a_m + b_m + 3 - Q_m) % 3;
        else
            exp_add_m = (a_m + b_m) % 3;

        // For subtraction: (a_m - b_m + (sub_wrap ? Q_m : 0)) % 3
        if (diff_raw[W])
            exp_sub_m = (a_m + 3 - b_m + Q_m) % 3;
        else
            exp_sub_m = (a_m + 3 - b_m) % 3;
    end

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            y            <= 0;
            done_add_sub <= 0;
            delay <= 0;
            add_sub_fault <= 0;
        end
        else begin
            done_add_sub <= 0; // Default low (pulsed)
            add_sub_fault <= 0;

            if (enable) begin
                //done_add_sub <= 1'b1; // Operation finishes in 1 cycle now
                delay <= enable;
                    if (add_sub) begin
                        // ADD: If sum >= modulus, subtract modulus. Otherwise keep sum.
                        if (sum_raw >= Q) begin
                            y <= sum_raw - Q;
                        end 
                        else
                            y <= sum_raw[W-1:0];
                    end
                    else begin
                        // SUB: If result is negative, add modulus. Otherwise keep result.
                        if (diff_raw[W]) // Check sign bit
                            y <= diff_raw + Q;
                        else
                            y <= diff_raw[W-1:0];
                    end
                end
            end
            
            if (delay) begin
                done_add_sub <= 1;
                if (add_sub) begin
                    if (y_m != exp_add_m) add_sub_fault <= 1;
                end 
                else begin
                    if (y_m != exp_sub_m) add_sub_fault <= 1; 
                end 
            end 
        end

endmodule
