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

    logic signed [34:0] left_bin_power, center_bin_power, right_bin_power;
    logic signed [34:0] num, denom;
    
    assign left_bin_power = $signed({3'b000, left_bin_strength});
    assign center_bin_power = $signed({3'b000, center_bin_strength});
    assign right_bin_power = $signed({3'b000, right_bin_strength});

    assign num = right_bin_power - left_bin_power;

    assign denom = (center_bin_power << 2) - (left_bin_power << 1) - (right_bin_power << 1);

    logic is_valid_peak;

    assign is_valid_peak = (center_bin_strength > left_bin_strength) && (center_bin_strength > right_bin_strength);

    typedef enum logic [1:0] {
        IDLE,
        DIVIDE_INSTR,
        OUTPUT_RES
    } state_t;

    state_t freq_enhancer_state;

    logic [11:0] operating_bin;
    logic neg_offset;
    logic [35:0] remainder, divsor;
    logic [15:0] fractional;
    logic [4:0] remaining_bits;

    

endmodule

`default_nettype wire