module spectrum_magnitude(
	input wire clk,
	input wire rst,
	input wire signed [15:0] fft_output_real,
	input wire signed [15:0] fft_output_imaginary,
	input wire fft_data_valid,
	input wire [10:0] fft_freq_bin_index,
	output logic [31:0] power_freq_bin,
	output logic [10:0] corresponding_bin_index,
	output logic out_valid

	);
	//NOTHING WITHOUT POWER IS USEFUL~!
	//power = real^2 + imaginary^2 for each output bin

endmodule
