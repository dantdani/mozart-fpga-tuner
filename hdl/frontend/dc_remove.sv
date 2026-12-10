`default_nettype none

module dc_remove #(
    parameter int SAMPLE_WIDTH = 16,
    parameter int COEFF_WIDTH  = 16,
    parameter int FRAC_BITS    = 15
)(
    input wire clk,
    input wire rst_n,

    input wire signed [SAMPLE_WIDTH-1:0] pcm_in,
    input wire valid_in,

    output logic signed [SAMPLE_WIDTH-1:0] pcm_out,
    output logic valid_out
);

    // high pass filter: y[n] = x[n] - x[n-1] + alpha*y[n-1]
    // alpha = 32735 / 32768
    localparam logic signed [COEFF_WIDTH-1:0] ALPHA = 16'sd32735;

    localparam logic signed [63:0] MAX_SAMPLE = (64'sd1 <<< (SAMPLE_WIDTH-1)) - 1;
    localparam logic signed [63:0] MIN_SAMPLE = -(64'sd1 <<< (SAMPLE_WIDTH-1));

    logic signed [SAMPLE_WIDTH-1:0] x_prev;
    logic signed [47:0] y_prev;

    logic signed [SAMPLE_WIDTH:0] diff;
    logic signed [63:0] product;
    logic signed [63:0] y_next;

    logic valid_stage1, valid_stage2;

    wire signed [63:0] diff_q = $signed(diff) <<< FRAC_BITS;
    wire signed [63:0] y_integer = y_next >>> FRAC_BITS;

    // stage 1
    always_ff @(posedge clk) begin
        if (!rst_n) begin
            x_prev <= '0;
            diff <= '0;
            product <= '0;
            valid_stage1 <= 1'b0;
        end else begin
            valid_stage1 <= valid_in;

            if (valid_in) begin
                x_prev <= pcm_in;
                diff <= $signed({pcm_in[SAMPLE_WIDTH-1], pcm_in})
                      - $signed({x_prev[SAMPLE_WIDTH-1], x_prev});

                product <= y_prev * ALPHA;
            end
        end
    end

    // stage 2
    always_ff @(posedge clk) begin
        if (!rst_n) begin
            y_next <= '0;
            valid_stage2 <= 1'b0;
        end else begin
            valid_stage2 <= valid_stage1;

            if (valid_stage1)
                y_next <= diff_q + (product >>> FRAC_BITS);
        end
    end

    // stage 3
    always_ff @(posedge clk) begin
        if (!rst_n) begin
            y_prev <= '0;
            pcm_out <= '0;
            valid_out <= 1'b0;
        end else begin
            valid_out <= valid_stage2;

            if (valid_stage2) begin
                y_prev <= y_next[47:0];

                if (y_integer > MAX_SAMPLE)
                    pcm_out <= MAX_SAMPLE[SAMPLE_WIDTH-1:0];
                else if (y_integer < MIN_SAMPLE)
                    pcm_out <= MIN_SAMPLE[SAMPLE_WIDTH-1:0];
                else
                    pcm_out <= y_integer[SAMPLE_WIDTH-1:0];
            end
        end
    end

endmodule

`default_nettype wire