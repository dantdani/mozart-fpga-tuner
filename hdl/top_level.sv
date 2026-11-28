`default_nettype none

module top_level (
  input wire clk_100mhz, //crystal reference clock
  input wire [15:0] sw, //all 16 input slide switches
  input wire [3:0] btn, //all four momentary button switches

  output logic [15:0] led, //16 green output LEDs (located right above switches)
  output logic [2:0] rgb0, //rgb led
  output logic [2:0] rgb1, //rgb led

  output logic [2:0] hdmi_tx_p, //hdmi output signals (positives) (blue, green, red)
  output logic [2:0] hdmi_tx_n, //hdmi output signals (negatives) (blue, green, red)
  output logic hdmi_clk_p, hdmi_clk_n //differential hdmi clock
);

  logic sys_rst;
  assign sys_rst = btn[0];
  
  assign led = sw;
  assign rgb0 = 3'b000;
  assign rgb1 = 3'b000;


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
