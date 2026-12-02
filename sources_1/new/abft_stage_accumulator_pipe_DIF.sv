`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 08/01/2026 10:58:35 AM
// Design Name: 
// Module Name: abft_stage_accumulator
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: Perform stage accumulator checks 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


module abft_stage_accumulator_pipe_DIF #(
    parameter int N           = 8,          //Total number of coeffiecients
    parameter int P           = 4,        // Number of parallel butterflies (N/2)
    parameter int W           = 32,        // Bit-width (RNS modulus q width)
    parameter     Q           = 8'd251,
    parameter     MU          = 9'd261
)(
    input  logic               clk,
    input  logic               rst_n,
    input  logic               start_accum, // Pulse high when N/2 butterflies output Y
    
    // Parallel Butterfly Outputs & Weight Vectors
    input  logic [W-1:0]       x_lo   [P-1:0],
    input  logic [W-1:0]       x_hi   [P-1:0],
    input  logic [W-1:0]       tw     [P-1:0],
    input  logic [W-1:0]       y_lo   [P-1:0],
    input  logic [W-1:0]       y_hi   [P-1:0],
    input  logic [W-1:0]       res_sub [P-1:0],
    input  logic [P-1:0]       mult_fault,
    input  logic [$clog2(N)-1:0] addr_in_data [2*P-1:0], 
    input  logic [$clog2(N/2)-1:0] addr_in_tw [P-1:0], 
    input  logic                 addr_check,
    input  logic [$clog2($clog2(N))-1:0] stage_cnt,
    input  logic [$clog2(N/(2*P)):0] batch_cnt,

    // Output Checksum & Verification Strobe
    output logic [W-1:0]       y_lo_corr [P-1:0],
    output logic [W-1:0]       y_hi_corr [P-1:0],
    output  logic [$clog2(N)-1:0] addr_out_data [2*P-1:0], 
    output  logic [$clog2(N/2)-1:0] addr_out_tw [P-1:0], 
    output logic               stage_valid,      // High when checksum calculation is complete
    output logic               address_valid,    // parity check on the address generated for correct memory read and write
    output logic               fault_detected    // High if uncorrectable or bitflip detected
);
    
    // -------------------------------------------------------------------------
    // Parity check on the address
    // -------------------------------------------------------------------------
    logic addr_valid;
    always_ff @(posedge clk) begin
        if (!rst_n) addr_valid <= 0;
        else addr_valid <= addr_check;
    end

    logic [$clog2(N)-1:0] expected_addr_lo [P-1:0]; 
    logic [$clog2(N)-1:0] expected_addr_hi [P-1:0]; 
    logic [$clog2(N/2)-1:0]   expected_tw_addr [P-1:0]; 
    logic [$clog2(N)-1:0] addr_in_data_p1  [2*P-1:0];
    logic [$clog2(N/2)-1:0]   addr_in_tw_p1    [P-1:0];
    
    always_ff @(posedge clk) begin
        automatic int distance = ($clog2(N) - 1 - stage_cnt);
        if (addr_check) begin
            for (int i=0; i < P; i++) begin 
                automatic int global_idx   = (batch_cnt * P) + i;
                automatic int group_idx    = global_idx >> distance;
                automatic int group_offset = global_idx & ((1 << distance) - 1);
                automatic int base_idx     = group_idx << (distance+1);

                //Golden reference
                expected_addr_lo[i] <= base_idx | group_offset;
                expected_addr_hi[i] <= (base_idx | group_offset) | (1 << distance);
                expected_tw_addr[i]  <= group_offset << stage_cnt;

                //Pipeline
                addr_in_data_p1[2*i]   <= addr_in_data[2*i];
                addr_in_data_p1[2*i+1] <= addr_in_data[2*i+1];
                addr_in_tw_p1[i]       <= addr_in_tw[i];
            end
        end
    end

    logic [P-1:0] addr_fault_lo ;
    logic [P-1:0] addr_fault_hi ;
    logic [P-1:0] addr_fault_tw ;
    always_comb begin
        addr_fault_lo = '0;
        addr_fault_hi = '0;
        addr_fault_tw = '0;
        for (int i=0; i < P; i++) begin   
            //Comparison
            addr_fault_lo[i] = (addr_in_data_p1[2*i]   != expected_addr_lo[i]);
            addr_fault_hi[i] = (addr_in_data_p1[2*i+1] != expected_addr_hi[i]);
            addr_fault_tw[i] = (addr_in_tw_p1[i]       != expected_tw_addr[i]);
            
            //Rectification
            addr_out_data[2*i]   = addr_fault_lo[i] ? expected_addr_lo[i] : addr_in_data_p1[2*i] ;
            addr_out_data[2*i+1] = addr_fault_hi[i] ? expected_addr_hi[i] : addr_in_data_p1[2*i+1];
            addr_out_tw[i]     = addr_fault_tw [i] ? expected_tw_addr[i] : addr_in_tw_p1[i];
       end 
    end 
    logic raw_address_fault, address_fault;
    assign raw_address_fault = |{addr_fault_lo, addr_fault_hi, addr_fault_tw};
    assign address_fault = addr_valid && raw_address_fault;
    assign address_valid = addr_valid && !raw_address_fault;


    // -------------------------------------------------------------------------
    // Redundant Modmult instantiantion
    // -------------------------------------------------------------------------
    logic [W-1:0] res_sub_in;
    logic [W-1:0] tw_in;
    logic [W-1:0] mult_out;
    logic [$clog2(P)-1:0] index_mult;
    logic         enable_mult, done_mult;

    Mod_mult_residue # (W, Q, MU) modmult 
        (.clk(clk),
        .rst_n(rst_n),
        .enable(enable_mult),
        .a(tw_in),
        .b(res_sub_in) ,
        .y(mult_out),
        .done_mult(done_mult) );

    logic mult_accum_fault;
    always_ff @(posedge clk) begin
        if (!rst_n) begin
            mult_accum_fault <= 1'b0;
        end else begin
            mult_accum_fault <= (|mult_fault);
        end
    end

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            enable_mult <= 1'b0;
        end else begin
            if (req_mult_corr)
                enable_mult <= mult_accum_fault || (fault_kind == FAULT_ADDSUB);
            else enable_mult <= 0;
        end
    end

    localparam IDX_W = ($clog2(P) > 0) ? $clog2(P) : 1;
    logic [IDX_W-1:0] next_index_stg1;
    logic             next_fault_detected;
    always_comb begin
        next_index_stg1     = '0;
        next_fault_detected = |mult_fault; // 1-bit reduction tree
        for (int b = 0; b < IDX_W; b++) begin
            automatic logic [P-1:0] bit_mask;
            for (int i = 0; i < P; i++) begin
                bit_mask[i] = mult_fault[i] & i[b];
            end
            next_index_stg1[b] = |bit_mask;
        end
    end

    // Register the decoded binary index
    logic [IDX_W-1:0] index_mult_stage1;
    logic             fault_detected_stg1;
    always_ff @(posedge clk) begin
        if (!rst_n) begin
            index_mult_stage1   <= '0;
            fault_detected_stg1 <= 1'b0;
        end else begin
            index_mult_stage1   <= next_index_stg1;
            fault_detected_stg1 <= next_fault_detected;
        end
    end

    logic [W-1:0] next_res_sub_in;
    logic [W-1:0] next_tw_in;
    always_ff @(posedge clk) begin
        // Trigger when fault is registered and accumulation is active
        if (mult_accum_fault || fault_detected_stg1) begin
            index_mult       <= index_mult_stage1;
            next_res_sub_in  <= res_sub[index_mult_stage1];
            next_tw_in       <= tw[index_mult_stage1];
        end
    end
    always_comb begin
        if (req_mult_corr) begin
            res_sub_in = is_sub_fault ? sample_ressub[W-1:0] : next_res_sub_in;
            tw_in      = is_sub_fault ? sample_tw[W-1:0]: next_tw_in;
        end
    end
    

    // -------------------------------------------------------------------------
    // Arithmetic Differences pre-computation
    // -------------------------------------------------------------------------
    localparam logic signed [W+1:0] Q_SIGNED  = $signed({1'b0, Q});
    logic check;
    logic pipe1, pipe2;
    
    always_ff @(posedge clk) begin
        if (!rst_n) begin
            check <= 0;
            pipe1 <= 0;
            pipe2 <= 0;
        end else begin
            pipe1 <= start_accum;
            pipe2 <= pipe1;
            check <= pipe2;
        end
    end

    logic signed [W+2:0] raw_sub_p1 [P-1:0];
    for (genvar k = 0; k < P; k++) begin : gen_stage1_arith
        always_ff @(posedge clk) begin
            // (2 * x_lo) - (y_lo + res_sub)
            if (start_accum) begin
                raw_sub_p1[k] <= $signed({2'b0, x_lo[k], 1'b0}) - 
                             $signed({2'b0, y_lo[k]} + {2'b0, res_sub[k]});
           end 
        end
    end

    logic signed [W:0] lane_delta_p2 [P-1:0];
    logic [P-1:0] lane_fault_p2;
    for (genvar k = 0; k < P; k++) begin : gen_stage2_mod
        always_ff @(posedge clk) begin
            automatic logic signed [W+2:0] corrected_delta;

            // Range boundary fold to [0, Q-1]
            if (raw_sub_p1[k] < 0)              corrected_delta = raw_sub_p1[k] + Q_SIGNED;
            else if (raw_sub_p1[k] >= Q_SIGNED) corrected_delta = raw_sub_p1[k] - Q_SIGNED;
            else                                corrected_delta = raw_sub_p1[k];

            // Register reduced delta and single-bit fault flag
            lane_delta_p2[k] <= corrected_delta[W:0];
            lane_fault_p2[k] <= (corrected_delta[W-1:0] != '0);
        end
    end

    logic signed [W:0] final_delta_sum;
    logic [$clog2(P)-1:0] index_sum;
    always_ff @(posedge clk) begin
        final_delta_sum <= '0;
        index_sum <= 0;
        for (int k = 0; k < P; k++) begin
            if (lane_fault_p2[k]) begin
                final_delta_sum <= lane_delta_p2[k];
                index_sum       <= k[$clog2(P)-1:0];
            end
        end
    end
   
    // -------------------------------------------------------------------------
    // FSM and Fault kind definition
    // -------------------------------------------------------------------------
    typedef enum logic [1:0] {
        IDLE,
        CHECK_FAULT,
        DONE
    } fsm_state_t;
    fsm_state_t state;

    typedef enum logic [1:0] {
        FAULT_NONE   = 2'd0,
        FAULT_ADDSUB = 2'd1,
        FAULT_MULT   = 2'd2
    } fault_kind_t;
    fault_kind_t fault_kind;
    
    logic recovery_valid, delay;
    always_ff @(posedge clk) begin
        if (!rst_n) begin
            state            <= IDLE;
            fault_kind     <= FAULT_NONE;
            //recovery_valid   <= 1'b0;
        end else begin
            case (state)
                IDLE: begin
                    //recovery_valid <= 1'b0;
                    fault_kind     <= FAULT_NONE;
                    if (check) state <= CHECK_FAULT;
                    delay <= 0;
                end

                CHECK_FAULT: begin
                    if (final_delta_sum == '0) begin
                        if (mult_accum_fault == '0) begin
                            fault_kind <= FAULT_NONE;   // No fault detected
                            state <=  DONE;
                        end else begin
                            fault_kind <= FAULT_MULT; // Multiplier fault detected
                            if (done_mult) state <= DONE;
                        end
                    end else begin
                        fault_kind <= FAULT_ADDSUB;       // Add/Sub fault detected
                        if (fault_kind == FAULT_ADDSUB) begin
                            delay <= 1;
                            if (delay) begin
                                if (is_sub_fault) begin
                                    if (done_mult) state <= DONE;
                                end else state <= DONE;
                            end
                        end
                    end
                end
                
                DONE: begin
                    //recovery_valid <= 1'b1; 
                    state <= IDLE;
                end
                
                default: state <= IDLE;
            endcase
        end
    end
    
    // Stall upstream logic whenever a fault is detected 
    assign stage_valid = state == DONE ;
    assign fault_detected = (fault_kind != FAULT_NONE) || address_fault;

    
    // =========================================================================
    // On-the-Fly Error Correction Output
    // =========================================================================
    logic [W-1:0]           corr_ylo_reg, corr_yhi_reg;
    logic [$clog2(P)-1:0]   corr_idx_reg;
    logic                   corr_valid_reg;
    // Intermediate registers for sampled lane data
    logic [W-1:0]           sample_xlo, sample_xhi, sample_tw, sample_ressub, sample_ylo, sample_yhi;
    logic [W:0]             mod_add_res;
    
    // Identify if the fault specifically requires running the shared multiplier
    logic is_sub_fault, is_mult_fault;
    logic req_mult_corr;
    assign req_mult_corr = is_sub_fault || is_mult_fault;

    /*always_comb begin
        // ---------------------------------------------------------------------
        // A. FAULT_ADDSUB Calculation
        // ---------------------------------------------------------------------
        automatic logic [W:0]   expected_ylo;
        automatic logic [W:0]   calc_addsub_ylo;
        automatic logic [W-1:0] x_lo_sum, x_hi_sum,res_sub_sum, y_lo_sum, y_hi_sum;
        
        automatic logic signed [W+1:0] calc_mult_yhi;
        automatic logic [W-1:0]        res_sub_mult;

        // Sample data for the failing index
        x_lo_sum     = x_lo[index_sum];
        x_hi_sum     = x_hi[index_sum];
        res_sub_sum  = res_sub[index_sum];
        tw_sum       = tw[index_sum];
        y_lo_sum     = y_lo[index_sum];
        y_hi_sum     = y_hi[index_sum];
        
        is_sub_fault = 0;
        is_mult_fault = 0;

        // Default: Pass through unchanged
        addsub_corr_ylo = y_lo_sum;
        addsub_corr_yhi = y_hi_sum;

        // Recompute golden y_lo
        expected_ylo = {1'b0, x_lo_sum} + {1'b0, x_hi_sum};
        if (expected_ylo >= {1'b0, Q})
            expected_ylo = expected_ylo - {1'b0, Q};

        // Precompute corrected candidate values (mod Q)
        calc_res_sub = {1'b0, res_sub_sum} + {1'b0, final_delta_sum};
        if (calc_res_sub >= {1'b0, Q})
            calc_res_sub = calc_res_sub - {1'b0, Q};

        calc_addsub_ylo = {1'b0, y_lo_sum} + {1'b0, final_delta_sum};
        if (calc_addsub_ylo >= {1'b0, Q})
            calc_addsub_ylo = calc_addsub_ylo - {1'b0, Q};

        // Determine faulty arithmetic lane (Subtractor vs Adder)
        if (fault_kind == FAULT_ADDSUB) begin
            if (expected_ylo[W-1:0] == y_lo_sum) begin
                // Subtractor lane error -> correct y_hi, leave y_lo unchanged
                addsub_corr_ylo = y_lo_sum;
                addsub_corr_yhi = mult_out;
                is_sub_fault = 1;
            end else begin
                // Adder lane error -> correct y_lo, leave y_hi unchanged
                addsub_corr_ylo = calc_addsub_ylo[W-1:0];
                addsub_corr_yhi = y_hi_sum;
            end
        end
        else if (fault_kind == FAULT_MULT) begin
            // Multiplier failed: y_lo is good, y_hi gets redundant multiplier output
            addsub_corr_yhi = mult_out;
            is_mult_fault = 1;
        end
    end*/

    // Stage 1: Register inputs based on active fault mode
    always_ff @(posedge clk) begin
        if (fault_kind == FAULT_ADDSUB) begin
            sample_xlo     <= x_lo[index_sum];
            sample_xhi    <= x_hi[index_sum];
            sample_tw     <= tw[index_sum];
            sample_ylo     <= y_lo[index_sum];
            sample_yhi     <= y_hi[index_sum];
            corr_idx_reg   <= index_sum;
        end else if (fault_kind == FAULT_MULT) begin
            sample_ylo     <= y_lo[index_mult];
            corr_idx_reg   <= index_mult;
        end
    end

    // Stage 2: Shared Single Modular Adder & Subtractor Engine
    always_comb begin
        automatic logic [W:0] raw_add, raw_sub;
        is_sub_fault = 0;
        is_mult_fault = 0;
        mod_add_res = '0;
        sample_ressub = '0;

        // Shared Modular Add: (A + B) mod Q
        if (fault_kind == FAULT_ADDSUB) begin
            // Adder: Add delta to y_lo/y_hi
            raw_add = {1'b0, sample_ylo} + {1'b0, final_delta_sum};
            mod_add_res = (raw_add >= {1'b0, Q}) ? (raw_add - {1'b0, Q}) : raw_add;

            raw_sub = sample_xlo + sample_xhi;
            raw_sub = (raw_sub >= {1'b0, Q}) ? (raw_sub - {1'b0, Q}) : raw_sub;
            if (sample_ylo == raw_sub) begin
                is_sub_fault = 1;
            end

            //sample_ressub = x_lo[index_sum] - x_hi[index_sum];
            if (sample_xlo >= sample_xhi) begin
                sample_ressub = sample_xlo - sample_xhi;
            end else begin
                sample_ressub = (sample_xlo + Q) - sample_xhi;
            end

        end else if (fault_kind == FAULT_MULT) begin
            // Multiplier: Recompute y_lo = mult_out
            is_mult_fault = 1;
        end
    end

    // Stage 3: Latch Corrected Outputs
    always_ff @(posedge clk) begin
        //corr_valid_reg <= (state == DONE) && (fault_kind != FAULT_NONE);

        if (fault_kind == FAULT_ADDSUB) begin
            if (is_sub_fault) begin
                // Subtractor error -> Patch y_hi only
                corr_ylo_reg <= sample_ylo;
                corr_yhi_reg <= mult_out;
            end else begin
                // Adder error -> Patch y_lo only
                corr_ylo_reg <= mod_add_res[W-1:0];
                corr_yhi_reg <= sample_yhi;
            end
        end else if (fault_kind == FAULT_MULT) begin
            // Multiplier error -> Update both y_lo and y_hi
            corr_ylo_reg <= sample_ylo;
            corr_yhi_reg <= mult_out[W-1:0];
        end
    end
    assign corr_valid_reg = stage_valid && (fault_kind != FAULT_NONE);

    

    // =========================================================================
    // 2. Decentralized Per-Lane Selection (Isolated Multiplexers)
    // =========================================================================
    /*for (genvar i = 0; i < P; i++) begin : gen_lane_mux
        always_comb begin
            // Default: Passthrough original butterfly outputs
            y_lo_corr[i] = y_lo[i];
            y_hi_corr[i] = y_hi[i];

            if (stage_valid) begin
                if ((fault_kind == FAULT_ADDSUB) && (index_sum == i[$clog2(P)-1:0])) begin
                    y_lo_corr[i] = addsub_corr_ylo;
                    y_hi_corr[i] = addsub_corr_yhi;
                end 
                else if ((fault_kind == FAULT_MULT) && (index_mult == i[$clog2(P)-1:0])) begin
                    y_hi_corr[i] = addsub_corr_yhi;
                end
            end
        end
    end*/

    for (genvar i = 0; i < P; i++) begin : gen_lane_mux
        always_comb begin
            if (corr_valid_reg && (corr_idx_reg == i[$clog2(P)-1:0])) begin
                y_lo_corr[i] = corr_ylo_reg;
                y_hi_corr[i] = corr_yhi_reg;
            end else begin
                y_lo_corr[i] = y_lo[i];
                y_hi_corr[i] = y_hi[i];
            end
        end
    end
    
    

endmodule
