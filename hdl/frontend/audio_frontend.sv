`default_nettype none

module audio_frontend #(
    parameter int CLK_FREQ_HZ = 100_000_000,
    parameter int SAMPLE_RATE_HZ = 48_000,
    parameter bit MIC_CHANNEL = 1'b0,
    parameter int BUFFER_DEPTH = 4096,
    parameter bit DC_REMOVE_ENABLE = 1'b1,
    parameter int ADDR_WIDTH = $clog2(BUFFER_DEPTH)
)(
    input wire clk,
    input wire rst_n,

    // microphone logic
    input wire mic_sd,
    output logic mic_sck,
    output logic mic_ws,

    // FFT buffer read interface
    input wire rd_en,
    input wire [ADDR_WIDTH-1:0] rd_addr_a,
    input wire [ADDR_WIDTH-1:0] rd_addr_b,

    output wire signed [15:0] rd_data_a,
    output wire signed [15:0] rd_data_b,
    output wire rd_valid,
    output wire rd_ready,

    // buffer status
    output logic [ADDR_WIDTH-1:0] wr_ptr,
    output logic buffer_full,

    output logic signed [15:0] pcm_debug,
    output logic pcm_debug_valid
);

    // audio pipeline connections
    logic signed [23:0] i2s_sample;
    logic i2s_valid;

    logic signed [15:0] pcm_sample;
    logic pcm_valid;

    logic signed [15:0] dc_sample;
    logic dc_valid;

    // instantiate receiver module
    i2s_rx #(
        .CLK_FREQ_HZ(CLK_FREQ_HZ),
        .SAMPLE_RATE_HZ(SAMPLE_RATE_HZ),
        .MIC_CHANNEL(MIC_CHANNEL)
    ) u_i2s_rx (
        .clk(clk),
        .rst_n(rst_n),

        .sd(mic_sd),
        .sck(mic_sck),
        .ws(mic_ws),

        .sample(i2s_sample),
        .sample_valid(i2s_valid)
    );

    // PCM24 to PCM16 converter
    pcm_converter u_pcm_converter (
        .clk(clk),
        .rst_n(rst_n),

        .pcm_in(i2s_sample),
        .valid_in(i2s_valid),

        .pcm_out(pcm_sample),
        .valid_out(pcm_valid)
    );

    // extra dc postprocessing
    generate
        if (DC_REMOVE_ENABLE) begin : gen_dc_remove

            dc_remove u_dc_remove (
                .clk(clk),
                .rst_n(rst_n),

                .pcm_in(pcm_sample),
                .valid_in(pcm_valid),

                .pcm_out(dc_sample),
                .valid_out(dc_valid)
            );

        end
        else begin : gen_dc_bypass

            assign dc_sample = pcm_sample;
            assign dc_valid = pcm_valid;

        end
    endgenerate

    


    // Audio BRAMs storage
    audio_circular_bram #(
        .SAMPLE_WIDTH(16),
        .BUFFER_DEPTH(BUFFER_DEPTH),
        .ADDR_WIDTH(ADDR_WIDTH)
    ) u_audio_circular_bram (
        .clk(clk),
        .rst_n(rst_n),

        .sample_in(dc_sample),
        .sample_valid(dc_valid),

        .rd_en(rd_en),
        .rd_addr_a(rd_addr_a),
        .rd_addr_b(rd_addr_b),

        .rd_data_a(rd_data_a),
        .rd_data_b(rd_data_b),

        .rd_valid(rd_valid),
        .rd_ready(rd_ready),

        .wr_ptr(wr_ptr),
        .buffer_full(buffer_full)
    );

    assign pcm_debug = pcm_sample;
    assign pcm_debug_valid = pcm_valid;
endmodule

`default_nettype wire