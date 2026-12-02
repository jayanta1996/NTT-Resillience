`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 07/20/2026 03:14:50 PM
// Design Name: 
// Module Name: CT_NTT
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: serial butterfly fault detect and mitigate blind to index and Address
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


module CT_NTT #(
    parameter N = 1024,
    parameter W = 8,
    parameter Q = 8'd251,
    parameter MU = 9'd261
)(
    input logic clk,
    input logic rst_n,
    input logic enable,
    output logic done_NTT,
    
    //Memory parallel bus architecture
    input logic [2*W-1:0] data_in,
    output logic [2*$clog2(N)-1:0] rw_address,
    output logic  [2*W-1:0] data_out,
    output logic          write_en,
      
    input logic [W-1:0] data_tw,
    output logic [$clog2(N/2)-1:0] tw_address
);
    // FSM states
    typedef enum logic [1:0] {
        IDLE, ADDR_IN, EXEC, ADDR_OUT
    } state_t;
    state_t current_state, next_state;
    
    //Internal parameters
    localparam STAGE = $clog2(N);
        
    //Internal Wires
    logic [W-1:0] x_lo;
    logic [W-1:0] x_hi;
    logic [W-1:0] tw;
    logic [W-1:0] y_lo;
    logic [W-1:0] y_hi;
    logic         enable_CT, done_CT;
    
    CT_Butterfly #(.W(W), .Q(Q), .MU(MU)) ct_but 
        (.clk(clk), .rst_n(rst_n), .enable(enable_CT), .x_lo(x_lo), .x_hi(x_hi), .twiddle(tw), .y_lo(y_lo), .y_hi(y_hi), .done_butterfly(done_CT));

/*    CT_Butterfly_FIM #(.W(W), .Q(Q), .MU(MU)) ct_but 
        (.clk(clk), .rst_n(rst_n), .enable(enable_CT), .x_lo(x_lo), .x_hi(x_hi), .twiddle(tw), .y_lo(y_lo), .y_hi(y_hi), .done_butterfly(done_CT));
*/    
   logic [$clog2(STAGE)-1:0] stage_cnt;
   logic [$clog2(N/2)-1:0]   butter_cnt;
   //FSM block
    always_ff @(posedge clk) begin
        if (!rst_n) begin
            current_state <= IDLE;
            stage_cnt     <= 0;
            butter_cnt    <= 0;
        end else begin
            current_state <= next_state;
            
            if (current_state == ADDR_OUT) begin
                if (butter_cnt == N/2-1) begin
                    if (stage_cnt == STAGE-1) begin
                        stage_cnt <= 0; // Reset
                        butter_cnt <= 0;    // Reset
                    end
                    else begin 
                        stage_cnt <= stage_cnt + 1;
                        butter_cnt <= 0;    // Reset
                   end
                end
                else butter_cnt <= butter_cnt + 1;
            end
        end
    end
    
    always_ff @(posedge clk) begin
        case (current_state)
            IDLE :      enable_CT <= 0;
            ADDR_IN :   enable_CT <= 1;
            EXEC:       enable_CT <= 0;
            default :   enable_CT <= 0;
       endcase 
    end
   
   logic [$clog2(N)-1:0] read_address_a;
   logic [$clog2(N)-1:0] read_address_b;
   logic [$clog2(N/2)-1:0] read_address_tw;
   
   always_comb begin
        automatic int distance     = 1 << ($clog2(N) - stage_cnt-1);
        automatic int group_idx    = butter_cnt / distance;
        automatic int group_offset = butter_cnt % distance;
        automatic int base_idx     = group_idx * (2 * distance);

        read_address_a  = base_idx + group_offset;
        read_address_b  = base_idx + group_offset + distance;    //DIT read
        read_address_tw = group_offset << (stage_cnt);
    end

    // Next State & Memory Output Control
    always_comb begin
        next_state = current_state;
        
        // Default external address wires to 0
        rw_address = '0;

        case (current_state)
            IDLE: begin
                if (enable) next_state = ADDR_IN;
                write_en = 0;
                done_NTT = 0;
            end

            ADDR_IN: begin
                rw_address = {read_address_b,read_address_a};
                tw_address = read_address_tw;
                write_en = 0;
                next_state = EXEC;
            end

            EXEC: begin
                if (enable_CT) begin 
                    x_lo = data_in[W-1:0];
                    x_hi = data_in[2*W-1:W];
                    tw   = data_tw; 
                end
                if (done_CT) begin 
                    data_out[W-1:0]   = y_lo;
                    data_out[2*W-1:W] = y_hi;
                    next_state = ADDR_OUT;
                end
                else next_state = EXEC; 
            end

            ADDR_OUT: begin
                rw_address[W-1:0]   = read_address_a;
                rw_address[2*W-1:W] = read_address_b;    //DIT write inplace
                write_en = 1;
                if (stage_cnt == STAGE-1 && butter_cnt == N/2-1) begin
                    next_state = IDLE;;
                    done_NTT = 1;
               end
               else next_state = ADDR_IN; 
            end
        endcase
    end

endmodule
