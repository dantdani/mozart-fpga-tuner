`default_nettype none

module i2s_sample_latch (
    input  wire logic clk,
    input  wire logic rst_n,

    input  wire logic [23:0] shift_reg,
    input  wire logic word_done,

    output logic signed [23:0] sample,
    output logic sample_valid
);

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            sample <= 24'sd0;
            sample_valid <= 1'b0;

        end else begin
            sample_valid <= word_done;

            if (word_done)
                sample <= $signed(shift_reg);
        end
    end

endmodule

`default_nettype wire
