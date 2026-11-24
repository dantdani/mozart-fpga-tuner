`default_nettype none

module i2s_rx #(
    parameter int CLK_FREQ_HZ    = 100_000_000,
    parameter int SAMPLE_RATE_HZ = 48_000,
    parameter bit MIC_CHANNEL    = 1'b0
)(
    input  wire logic clk,
    input  wire logic rst_n,

    // SPH0645 microphone interface
    input  wire logic sd,
    output logic sck,
    output logic ws,

    // PCM output
    output logic signed [23:0] sample,
    output logic sample_valid
);

    logic capture_en;

    logic sd_bit;
    logic sd_bit_valid;

    logic [23:0] shift_reg;
    logic word_done;

    // I2S Slot Controller + FSM
    i2s_slot_ctrl #(
        .CLK_FREQ_HZ   (CLK_FREQ_HZ),
        .SAMPLE_RATE_HZ(SAMPLE_RATE_HZ),
        .MIC_CHANNEL   (MIC_CHANNEL)
    ) u_slot_ctrl (
        .clk       (clk),
        .rst_n     (rst_n),

        .sck       (sck),
        .ws        (ws),
        .capture_en(capture_en)
    );

    // Serial Data Capture
    sd_input_capture u_input_capture (
        .clk         (clk),
        .rst_n       (rst_n),

        .sd          (sd),
        .capture_en  (capture_en),

        .sd_bit      (sd_bit),
        .sd_bit_valid(sd_bit_valid)
    );

    // 24-Bit Shift Register
    i2s_shift_24 u_shift_24 (
        .clk      (clk),
        .rst_n    (rst_n),

        .sd_bit   (sd_bit),
        .shift_en (sd_bit_valid),

        .shift_reg(shift_reg),
        .word_done(word_done)
    );

    // PCM Sample Latch
    i2s_sample_latch u_sample_latch (
        .clk         (clk),
        .rst_n       (rst_n),

        .shift_reg   (shift_reg),
        .word_done   (word_done),

        .sample      (sample),
        .sample_valid(sample_valid)
    );
endmodule

`default_nettype wire