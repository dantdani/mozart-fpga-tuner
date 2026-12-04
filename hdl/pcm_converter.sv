`default_nettype none

module pcm_converter (
    input wire clk,
    input wire rst_n,

    input wire signed [23:0] pcm_in,
    input wire valid_in,

    output logic signed [15:0] pcm_out,
    output logic valid_out
);

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            pcm_out <= 16'sd0;
            valid_out <= 1'b0;
        end
        else begin
            valid_out <= valid_in;

            if (valid_in)
                pcm_out <= $signed(pcm_in[23:8]);
        end
    end

endmodule

`default_nettype wire