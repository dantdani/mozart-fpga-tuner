`default_nettype none

module dc_remove #(
    parameter int SAMPLE_WIDTH = 16,
    parameter int COEFF_WIDTH  = 16,
    parameter int FRAC_BITS    = 15
)(
    input  wire logic clk,
    input  wire logic rst_n,

    input  wire logic signed [SAMPLE_WIDTH-1:0] pcm_in,
    input  wire logic valid_in,

    output logic signed [SAMPLE_WIDTH-1:0] pcm_out,
    output logic valid_out
);

    // hih pass filter, y[n] = x[n] - x[n-1] + alpha*y[n-1], to recenter around 0
    
    // alpha = 32735 / 32768 ~= 0.998993
    // cutoff ~= 7.7 Hz at 48 kHz sampling
    localparam logic signed [COEFF_WIDTH-1:0] ALPHA = 16'sd32735;

    localparam logic signed [63:0] MAX_SAMPLE = (64'sd1 <<< (SAMPLE_WIDTH-1)) - 1;
    localparam logic signed [63:0] MIN_SAMPLE = -(64'sd1 <<< (SAMPLE_WIDTH-1));

    // x[n-1]
    logic signed [SAMPLE_WIDTH-1:0] x_prev;

    // y[n-1]
    logic signed [47:0] y_prev;

    logic signed [SAMPLE_WIDTH:0] diff;

    logic signed [63:0] diff_q;
    logic signed [63:0] product;
    logic signed [63:0] y_next;
    logic signed [63:0] y_integer;

    logic signed [SAMPLE_WIDTH-1:0] saturated_sample;

    assign diff = $signed({pcm_in[SAMPLE_WIDTH-1], pcm_in}) - $signed({x_prev[SAMPLE_WIDTH-1], x_prev});
    assign diff_q = $signed(diff) <<< FRAC_BITS;
    assign product = $signed(y_prev) * $signed(ALPHA);
    assign y_next = diff_q + (product >>> FRAC_BITS);
    assign y_integer = y_next >>> FRAC_BITS;

    always_comb begin
        if (y_integer > MAX_SAMPLE)
            saturated_sample = MAX_SAMPLE[SAMPLE_WIDTH-1:0];
        else if (y_integer < MIN_SAMPLE)
            saturated_sample = MIN_SAMPLE[SAMPLE_WIDTH-1:0];
        else
            saturated_sample = y_integer[SAMPLE_WIDTH-1:0];
    end

    // filter for state and output registers
    always_ff @(posedge clk) begin
        if (!rst_n) begin
            x_prev    <= '0;
            y_prev    <= '0;
            pcm_out   <= '0;
            valid_out <= 1'b0;
        end
        else begin
            valid_out <= 1'b0;

            if (valid_in) begin
                x_prev <= pcm_in;

                y_prev <= y_next[47:0];

                pcm_out <= saturated_sample;
                valid_out <= 1'b1;
            end
        end
    end

endmodule

`default_nettype wire
