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
  
  
endmodule

`default_nettype wire
