module windowing(
	input wire clk,
	input wire rst,
	input wire signed [15:0] sample_in,
	input wire signed [15:0] coeff_in,
	input wire frame_start,
	input wire sample_valid,
	input wire coeff_valid,
	output logic signed [15:0] sample_out,
	output logic out_valid,
	output logic [10:0] coeff_addr

	);

	//multiplies each incoming sample by its window coefficient
	//walks coeff_addr from 0 at frame_start

endmodule
