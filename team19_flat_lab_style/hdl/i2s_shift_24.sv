`default_nettype none

module i2s_shift_24 (
    input  wire logic clk,
    input  wire logic rst_n,

    input  wire logic sd_bit,
    input  wire logic shift_en,

    output logic [23:0] shift_reg,
    output logic word_done
);

    logic [4:0] bit_count;

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            shift_reg <= 24'd0;
            bit_count <= 5'd0;
            word_done <= 1'b0;

        end else begin
            word_done <= 1'b0;

            if (shift_en) begin
                shift_reg <= { shift_reg[22:0], sd_bit};

                if (bit_count == 5'd23) begin
                    bit_count <= 5'd0;
                    word_done <= 1'b1;
                end else begin
                    bit_count <= bit_count + 1'b1;
                end
            end
        end
    end

endmodule

`default_nettype wire
