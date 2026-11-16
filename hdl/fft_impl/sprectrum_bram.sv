module spectrum_bram(
	input wire clk,
	input wire write_en,
	input wire [10:0] write_addr,
	input wire [31:0] power_in,
	input wire read_en,
	input wire [10:0] read_addr,
	output logic [31:0] power_out,
	output logic read_valid

	);

	//holds the power spectrum for the pitch detection block to read

endmodule
