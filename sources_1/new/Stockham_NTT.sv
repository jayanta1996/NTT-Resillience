`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 08/24/2026 03:27:11 PM
// Design Name: 
// Module Name: Stockham_NTT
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


module Stockham_NTT #(
    parameter N = 8,
    parameter W= 8,
    parameter Q = 8'd251,
    parameter MU = 9'd261,
    parameter PAR_B = 2 //max value N/2
)(
    input logic clk,
    input logic rst_n,
    input logic enable,
    output logic done_NTT,
    output logic ping_pong, //to indicate the memory ping pong
    
    //Memory parallel bus architecture
    input logic [W-1:0] data_in [2*PAR_B-1:0],
    output logic [$clog2(N)-1:0] rw_address [2*PAR_B-1:0],
    output logic  [W-1:0] data_out [2*PAR_B-1:0],
    output logic          write_en,
      
    input logic [W-1:0] data_tw [PAR_B-1:0],
    output logic [$clog2(N/2)-1:0] tw_address [PAR_B-1:0]
);

    //Internal parameters
    localparam STAGE = $clog2(N);
    localparam BATCH = N/(2*PAR_B);
    localparam STRIDE = N/2;


    // One-Hot State Encoding
    typedef enum logic [3:0] {
        IDLE     = 4'b0001,
        ADDR_IN  = 4'b0010,
        EXEC     = 4'b0100,
        ADDR_OUT = 4'b1000
    } state_t;
    state_t current_state, delayed_state, next_state;
    
    //Internal Wires
    logic [W-1:0] x_lo [PAR_B-1:0];
    logic [W-1:0] x_hi [PAR_B-1:0];
    logic [W-1:0] tw   [PAR_B-1:0];
    logic [W-1:0] y_lo [PAR_B-1:0];
    logic [W-1:0] y_hi [PAR_B-1:0];
    logic [PAR_B-1:0] enable_butterfly;
    logic           done_butterfly;
    logic [W-1:0] res_mult [PAR_B-1:0];
    logic [PAR_B-1:0] done_mult;
    logic [PAR_B-1:0] done_add;
    logic [PAR_B-1:0] done_sub;
    
    //Module Instantiation
    generate 
        genvar b;
        for (b= 0; b < PAR_B; b++) begin  
            Mod_mult # (W, Q, MU) modmult 
                (.clk(clk),
                 .rst_n(rst_n),
                 .enable(enable_butterfly[b]),
                 .a(tw[b]),
                 .b(x_hi[b]),
                 .y(res_mult[b]),
                 .done_mult(done_mult[b]) );
            
            Mod_Add_Sub #(W, Q) modadd
                (.clk(clk),
                 .rst_n(rst_n),
                 .enable(done_mult[b]),
                 .add_sub(1'b1),    //Add
                 .a(x_lo[b]),
                 .b(res_mult[b]),
                 .y(y_lo[b]),
                 .done_add_sub(done_add[b]) );
            
            Mod_Add_Sub #(W, Q) modsub
                (.clk(clk),
                 .rst_n(rst_n),
                 .enable(done_mult[b]),
                 .add_sub(1'b0),
                 .a(x_lo[b]),
                 .b(res_mult[b]),
                 .y(y_hi[b]),
                 .done_add_sub(done_sub[b]) );
        end
    endgenerate
    always_ff @(posedge clk) begin
        if (!rst_n) begin
            done_butterfly <= 1'b0;
        end else begin
            // Evaluates combinational reduction safely on clock edge
            done_butterfly <= (|done_add) & (|done_sub);
        end
    end

   //Stage counter
    logic [$clog2(STAGE)-1:0] stage_cnt;
    logic [$clog2(BATCH):0] batch_cnt;
    always_ff @(posedge clk) begin
        if (!rst_n) begin
            current_state <= IDLE;
            delayed_state <= IDLE;
            stage_cnt     <= '0;
            batch_cnt     <= '0;
        end else begin
             current_state <= next_state;
             delayed_state <= current_state; // Uses clean voted state
            
            if (current_state == ADDR_OUT) begin
                if (batch_cnt == BATCH-1) begin
                    batch_cnt <= 0; // Reset
                    if (stage_cnt == STAGE-1) begin
                        stage_cnt <= 0; // Reset
                    end
                    else begin 
                        stage_cnt <= stage_cnt + 1;
                    end
                end
                else begin
                    batch_cnt <=  batch_cnt + 1;
                end
            end
        end
    end
    assign ping_pong = stage_cnt[0];

    always_comb begin
        if (current_state == EXEC && current_state != delayed_state) begin
            enable_butterfly = '1;
        end 
        else enable_butterfly = '0;
    end
   
    // Next State & Memory Output Control
    always_comb begin
        next_state = current_state;
        write_en = 0;
        
        case (current_state)
            IDLE: begin
                if (enable) next_state = ADDR_IN;
            end

            ADDR_IN: begin
                automatic int distance = stage_cnt;
                for (int i=0; i < PAR_B; i++) begin   
                    automatic int global_idx   = (batch_cnt * PAR_B) + i;
                    automatic int group_idx    = global_idx >> distance;
                    automatic int group_offset = global_idx & ((1 << distance) - 1);
                    automatic int base_idx     = group_idx << (distance+1);
                    
                    //Address calculation
                    rw_address[2*i] = base_idx | group_offset;
                    rw_address[2*i+1] = rw_address[2*i] | (1 << distance);
                    tw_address[i]  = group_idx << ($clog2(N) - 1 - stage_cnt);
                end 

                write_en = 0;
                next_state = EXEC;
            end

            EXEC: begin
                for (int i = 0; i < PAR_B; i++) begin 
                    x_lo[i] = data_in[2*i];
                    x_hi[i] = data_in[2*i+1];
                    tw[i]   = data_tw[i]; 
                end
                if (done_butterfly) begin 
                    next_state = ADDR_OUT;
                    for (int i= 0; i < PAR_B; i++) begin 
                        data_out[2*i]   = y_lo[i];
                        data_out[2*i+1] = y_hi[i];
                    end
                end
                else next_state = EXEC; 
            end

            ADDR_OUT: begin
                for (int i=0; i < PAR_B; i++) begin   
                    automatic int global_idx   = (batch_cnt * PAR_B) + i;
                    
                    //Address calculation
                    rw_address[2*i] = global_idx;
                    rw_address[2*i+1] = global_idx + STRIDE;
                end
                write_en = 1;
                if (stage_cnt == STAGE-1
                    && batch_cnt == BATCH-1) next_state = IDLE;
                else                      next_state = ADDR_IN; 
            end

            default: next_state = IDLE;
        endcase
    end

    always_ff @(posedge clk) begin
        if (!rst_n) done_NTT <= 0;
        else begin 
            if (current_state == IDLE) done_NTT <= 0;
            else if (current_state == ADDR_OUT && stage_cnt == STAGE-1 && batch_cnt == BATCH-1) begin
                done_NTT <= 1;
            end 
        end 
    end 

endmodule
