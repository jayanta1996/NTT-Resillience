`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 08/18/2026 03:59:38 PM
// Design Name: 
// Module Name: Mod_mult_residue_pipe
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


module Mod_mult_residue_pipe #(
    parameter W = 32,
    parameter logic [W-1:0] Q  = 8'd251,
    parameter logic [W:0]   MU = 9'd261
)(
    input  logic                clk,
    input  logic                rst_n,
    input  logic                enable,
    input  logic        [W-1:0] a,       
    input  logic        [W-1:0] b,       
    output logic        [W-1:0] y,
    output logic                done_mult,
    output logic                mult_fault  // High if a fault occurs anywhere in the multiplier or reducer
);

    // --- 1. Calculate Product ---
    logic [2*W-1:0] p, p_delay;
    always_comb p = $unsigned(a) * $unsigned(b);

    // --- 2. Barrett Reduction Signals ---
    logic [3*W:0]   p_mu_product; 
    logic [W:0]     q_est;        
    logic [W:0]     r_raw;        
    logic [W:0]     r_corr;  
    logic signed [W+1:0] sub_q1, sub_q2; //parallel speculative subtractions     
    logic [1:0]     k_adj;        // Tracks conditional subtractions for the fault checker
    logic pipe1, pipe2, pipe3;

    // --- Reduction Logic ---
    always_ff @(posedge clk) begin
        p_mu_product <= p * MU; 
        p_delay <= p;
    end

    always_comb begin
        q_est = p_mu_product >> (2*W);   // Estimate Quotient:  q_est = (p * mu) >> 2W. 
    end

    logic [W:0] p_lo;
    logic [2*W:0] q_prod;
    always_ff @(posedge clk) begin
        q_prod <= q_est * Q;
        p_lo   <= p_delay[W:0];
    end

    always_comb begin
        // Calculate Raw Remainder
        // r = p - (q_est * q)
        automatic logic [W:0] Q_2 = Q << 1;
        r_raw  = p_lo - q_prod[W:0]; 

        sub_q1 = $signed({1'b0, r_raw}) - $signed({1'b0, Q});
        sub_q2 = $signed({1'b0, r_raw}) - $signed({1'b0, (Q_2)});
    end

    always_ff @(posedge clk) begin
        if (sub_q2 >= 0) begin
            r_corr <= sub_q2[W-1:0];      // r_raw >= 2Q
            k_adj <= 2'd2;
        end else if (sub_q1 >= 0) begin
            r_corr <= sub_q1[W-1:0];      // Q <= r_raw < 2Q
            k_adj <= 2'd1;
        end else begin
            r_corr <= r_raw[W-1:0];       // r_raw < Q
            k_adj <= 2'b0;
        end
    end

    // --- Modulo-3 Residue Check (Zero-DSP Fault Detection) ---
    // Zero-divider Modulo-3 reduction using 2-bit chunk addition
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
    
    // Vivado synthesizes modulo by constants (% 3) into tiny LUT-based adder trees
    logic [1:0] a_m, b_m, p_m;
    logic [1:0] y_m, q_est_m, term_m, rhs_m;
    logic       fault_detected;

    localparam Q_m = Q % 3; // Evaluates to a constant at compile time
    assign  a_m   = mod3_reduce(32'(a));
    assign  b_m   = mod3_reduce(32'(b));
    always_ff @(posedge clk) begin
        if (enable) begin
            p_m     <= (a_m * b_m) % 3;
            q_est_m <= mod3_reduce(32'(q_est));
            y_m     <= mod3_reduce(32'(r_corr[W-1:0]));
        end 
    end 
    
    // Constant MUX for q_est_m * Q_m
    always_comb begin
        automatic logic [1:0] q_act_m = (q_est_m + k_adj) % 3;
        case (Q_m)
            2'd1:    term_m = q_act_m;
            2'd2:    term_m = (q_act_m == 2'd1) ? 2'd2 : (q_act_m == 2'd2) ? 2'd1 : 2'd0;
            default: term_m = 2'd0;
        endcase
        rhs_m = (y_m + term_m) % 3;
    end
    always_comb begin
        fault_detected = 0;
        if (pipe3) fault_detected = (p_m != rhs_m);
    end

    // --- 4. Registered Output ---

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            y          <= 0;
            done_mult  <= 0;
            mult_fault <= 0;
            pipe1 <= 0;
            pipe2 <= 0;
            pipe3 <= 0;
        end
        else begin
            done_mult  <= 0; // Default pulse low
            pipe1 <= enable;
            pipe2 <= pipe1;
            pipe3 <= pipe2;
            if (pipe3) begin
                done_mult  <= 1'b1;
                y          <= r_corr[W-1:0];
                mult_fault <= fault_detected; 
            end
        end
    end

endmodule
