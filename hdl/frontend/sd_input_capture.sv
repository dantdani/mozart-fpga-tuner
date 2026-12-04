`default_nettype none

module sd_input_capture (
    input  wire logic clk,
    input  wire logic rst_n,

    input  wire logic sd,
    input  wire logic capture_en,

    output      logic sd_bit,
    output      logic sd_bit_valid
);
    always_ff @(posedge clk) begin
        if (!rst_n) begin
            sd_bit       <= 1'b0;
            sd_bit_valid <= 1'b0;
        end else begin
            sd_bit_valid <= capture_en;

            if (capture_en)
                sd_bit <= sd;
        end
    end

endmodule

`default_nettype wire
