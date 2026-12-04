`default_nettype none

module top_level (
  input wire clk_100mhz, //crystal reference clock
  input wire [15:0] sw, //all 16 input slide switches
  input wire [3:0] btn, //all four momentary button switches

  input wire mic_sd, //i2s sd signal
  output logic mic_sck, //i2s sck signal
  output logic mic_ws, //i2s ws signal
  output logic mic_sel, //i2s sel signal (0)

  output logic [15:0] led, //16 green output LEDs (located right above switches)
  output logic [2:0] rgb0, //rgb led
  output logic [2:0] rgb1, //rgb led

  output logic [2:0] hdmi_tx_p, //hdmi output signals (positives) (blue, green, red)
  output logic [2:0] hdmi_tx_n, //hdmi output signals (negatives) (blue, green, red)
  output logic hdmi_clk_p, hdmi_clk_n //differential hdmi clock
);

  logic sys_rst;
  assign sys_rst = btn[0];
  
  assign rgb0 = 3'b000;
  assign rgb1 = 3'b000;

  assign mic_sel = 1'b0;

  logic signed [15:0] audio_rd_data;
  logic audio_rd_valid;

  logic [12:0] audio_wr_ptr;
  logic audio_buffer_full;

  logic audio_rd_en;
  logic [12:0] audio_rd_addr;

  logic signed [15:0] mic_pcm;
  logic mic_pcm_valid;

  assign audio_rd_en = sw[15];
  assign audio_rd_addr = sw[12:0];

  audio_frontend #(
    .CLK_FREQ_HZ(100_000_000),
    .SAMPLE_RATE_HZ(48_000),
    .MIC_CHANNEL(1'b0),
    .BUFFER_DEPTH(4096),
    .AGC_ENABLE(1'b0),
    .DC_REMOVE_ENABLE(1'b0)
  ) audio_frontend_inst (
    .clk(clk_100mhz),
    .rst_n(~sys_rst),

    .mic_sd(mic_sd),
    .mic_sck(mic_sck),
    .mic_ws(mic_ws),

    .rd_en(audio_rd_en),
    .rd_addr(audio_rd_addr),

    .rd_data(audio_rd_data),
    .rd_valid(audio_rd_valid),

    .wr_ptr(audio_wr_ptr),
    .buffer_full(audio_buffer_full),

    .pcm_debug(mic_pcm),
    .pcm_debug_valid(mic_pcm_valid)
  );

  localparam int WINDOW_SAMPLES = 4800; // 100 ms @ 48 kHz
  localparam int AMP_PER_LED = 2048;

  logic [12:0] sample_count;
  logic [15:0] window_peak;
  logic [15:0] display_peak;

  logic [15:0] abs_pcm;
  logic [15:0] next_peak;

  // Convert signed PCM16 to unsigned absolute magnitude
  assign abs_pcm = mic_pcm[15] ? (~mic_pcm + 16'd1) : mic_pcm;
  assign next_peak = (abs_pcm > window_peak) ? abs_pcm : window_peak;

  // Track peak PCM amplitude over 100 ms
  always_ff @(posedge clk_100mhz) begin
    if (sys_rst) begin
      sample_count <= '0;
      window_peak <= '0;
      display_peak <= '0;
    end
    else if (mic_pcm_valid) begin
      if (sample_count == WINDOW_SAMPLES - 1) begin
        sample_count <= '0;
        window_peak <= '0;

        // Fast response to loud sounds, gradual decay
        if (next_peak > (display_peak >> 1))
          display_peak <= next_peak;
        else
          display_peak <= display_peak >> 1;
      end
      else begin
        sample_count <= sample_count + 1'b1;
        window_peak <= next_peak;
      end
    end
  end

  // Illuminate more LEDs as volume increases
  always_comb begin
    for (int i = 0; i < 16; i++) begin
      led[i] = (display_peak >= ((i + 1) * AMP_PER_LED));
    end
  end

  // Windowing
  logic [11:0] coeff_addr_a, coeff_addr_b;
  logic [15:0] coeff_out_a, coeff_out_b;
  logic coeff_valid;

  logic signed [15:0] sample_in_a, sample_in_b;
  logic sample_valid;
  logic frame_start;
  logic read_en;

  logic signed [15:0] windowed_a, windowed_b;
  logic windowed_valid;

  assign sample_in_a = 16'sd0;
  assign sample_in_b = 16'sd0;
  assign sample_valid = 1'b0;
  assign frame_start = 1'b0;

  // Hann Coeff BRAM inst
  window_coefficients_bram hann_bram (
    .clk(clk_100mhz),
    .rst(sys_rst),
    .coeff_addr_a(coeff_addr_a),
    .coeff_addr_b(coeff_addr_b),
    .read_en(read_en),
    .coeff_out_a(coeff_out_a),
    .coeff_out_b(coeff_out_b),
    .coeff_valid(coeff_valid)
  );

  // Windowing inst
  windowing windowing_inst (
    .clk(clk_100mhz),
    .rst(sys_rst),

    .sample_in_a(sample_in_a),
    .sample_in_b(sample_in_b),

    .coeff_in_a(coeff_out_a),
    .coeff_in_b(coeff_out_b),

    .frame_start(frame_start),
    .sample_valid(sample_valid),
    .coeff_valid(coeff_valid),
    .read_en(read_en),

    .sample_out_a(windowed_a),
    .sample_out_b(windowed_b),
    .out_valid(windowed_valid),

    .coeff_addr_a(coeff_addr_a),
    .coeff_addr_b(coeff_addr_b)
  );

  // deal with fft_working_bram
  // now we directly write window values into the fft_working_bram
  // previously, we had a separate windowing_bram

  logic [11:0] fft_working_bram_write_addr_a;
  logic [11:0] fft_working_bram_write_addr_b;

  // here we write the next sample to addr_b which corresponds to port b of the fft_working_bram
  assign fft_working_bram_write_addr_b = fft_working_bram_write_addr_a + 1;
  always_ff @(posedge clk_100mhz)begin
    if (sys_rst || frame_start)begin
      fft_working_bram_write_addr_a <= 0;
    end
    else if (windowed_valid) begin
      // shift addr_a by 2
      fft_working_bram_write_addr_a <= fft_working_bram_write_addr_a + 2;
    end
  end
  
  // fft working bram
  // we store hann coeffcient window values into the fft working bram
  // goal: 2 windowed samples per clk cycle?
  // a sample: {16-bit real val, 16-bit imaginary set to 0}

  fft_working_bram fft_bram (
    .clk(clk_100mhz),

    // two ports: each has the windowed sample: 2 per clk cycle
    .port_a_addr(fft_working_bram_write_addr_a),
    .port_a_write_data({windowed_a, 16'b0}),
    .port_a_read_en(1'b0),
    .port_a_write_en(windowed_valid),
    .port_a_read_data(),
    
    .port_b_addr(fft_working_bram_write_addr_b),
    .port_b_write_data({windowed_b, 16'b0}),
    .port_b_read_en(1'b0),
    .port_b_write_en(windowed_valid),
    .port_b_read_data()
    
  );
endmodule

`default_nettype wire
