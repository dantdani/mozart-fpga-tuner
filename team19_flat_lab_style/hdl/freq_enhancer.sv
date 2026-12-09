`default_nettype none

module freq_enhancer(
    input wire clk,
    input wire rst,

    input wire [11:0] fundamental_bin_index,
    input wire [31:0] left_bin_strength,
    input wire [31:0] center_bin_strength,
    input wire [31:0] right_bin_strength,
    input wire in_valid,

    output logic [31:0] enhanced_freq,
    output logic out_valid
    );

    // log2 in Q5.6: leading-one position, then six bits of mantissa.
    logic [31:0] bin_strength [3];
    logic [4:0]  bin_msb      [3];
    logic [31:0] bin_norm     [3];
    logic [10:0] bin_log      [3];

    assign bin_strength[0] = left_bin_strength;
    assign bin_strength[1] = center_bin_strength;
    assign bin_strength[2] = right_bin_strength;

    always_comb begin
        for (int b = 0; b < 3; b++) begin
            bin_msb[b] = '0;
            for (int i = 0; i < 32; i++)
                if (bin_strength[b][i]) bin_msb[b] = i[4:0];
            bin_norm[b] = bin_strength[b] << (31 - bin_msb[b]);
            bin_log[b]  = (bin_strength[b] == 0) ? 11'd0 : {bin_msb[b], bin_norm[b][30:25]};
        end
    end

    // Registered so the log2 and the divider setup sit in separate cycles.
    logic signed [13:0] left_bin_power, center_bin_power, right_bin_power;
    logic signed [13:0] num, denom;
    logic in_valid_q;

    always_ff @(posedge clk) begin
        in_valid_q       <= rst ? 1'b0 : in_valid;
        left_bin_power   <= $signed({3'b000, bin_log[0]});
        center_bin_power <= $signed({3'b000, bin_log[1]});
        right_bin_power  <= $signed({3'b000, bin_log[2]});
    end

    assign num = right_bin_power - left_bin_power;

    assign denom = (center_bin_power << 2) - (left_bin_power << 1) - (right_bin_power << 1);

    logic is_valid_peak;

    assign is_valid_peak = (center_bin_strength > left_bin_strength) && (center_bin_strength > right_bin_strength);

    typedef enum logic [1:0] {
        IDLE,
        DIVIDE_INSTR,
        OUTPUT_RES
    } state_t;

    state_t         freq_enhancer_state;
    logic           neg_offset;
    logic [11:0]    operating_bin;
    logic [35:0]    remainder, divisor;
    logic [15:0]    fractional;
    logic [4:0]     remaining_bits;
    logic [27:0]    refined_bin;
    logic [43:0]    freq_product;

    // f = refined_bin * 48000/4096 = refind_bin * 375/32
    assign freq_product = refined_bin * 16'd375;
    assign refined_bin = neg_offset ? {operating_bin, 16'b0} - {12'b0, fractional} : {operating_bin, 16'b0} + {12'b0, fractional};


    always_ff @(posedge clk)begin
        if (rst)begin
            remainder <= 0;
            divisor <= 0;
            fractional <= 0;
            remaining_bits <= 0;

            out_valid <= 0;
            enhanced_freq <= 0;

            freq_enhancer_state <= IDLE;
            operating_bin <= 0;
            neg_offset <= 0;
        end

        else begin

            out_valid <= 0;
            case (freq_enhancer_state)
                IDLE: begin
                    if (in_valid_q)begin
                        operating_bin <= fundamental_bin_index;


                        neg_offset <= 0;
                        fractional <= 0;

                        if (is_valid_peak)begin
                            if (num < 0)begin
                                remainder <= -num;
                                neg_offset <= 1;
                            end
                            else begin
                                remainder <= num;
                            end

                            divisor <= denom;
                            remaining_bits <= 16;
                            freq_enhancer_state <= DIVIDE_INSTR;
                        end
                        else begin
                            freq_enhancer_state <= OUTPUT_RES;
                        end
                    end
                end


                DIVIDE_INSTR: begin
                    if ((remainder << 1) >= divisor)begin
                        remainder <= (remainder << 1) - divisor;
                        fractional <= {fractional[14:0], 1'b1};
                    end
                    else begin
                        remainder <= remainder <<  1;
                        fractional <= {fractional[14:0], 1'b0};
                    end

                    remaining_bits <= remaining_bits - 1;

                    if (remaining_bits == 1)begin
                        freq_enhancer_state <= OUTPUT_RES;
                    end
                end

                OUTPUT_RES: begin
                    enhanced_freq <= freq_product >> 5;
                    freq_enhancer_state <= IDLE;
                    out_valid <= 1;
                end

                default: begin
                    freq_enhancer_state <= IDLE;
                end
            endcase
        end
    end
endmodule

`default_nettype wire
