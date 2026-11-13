module fft_impl(
	input wire clk,
	input wire rst,
	input wire start,
	input wire signed [15:0] sample_in,
	input wire sample_valid,
	input wire frame_start,
	output logic busy,
	output logic done,
	output logic [31:0] power_freq_bin,
	output logic [10:0] corresponding_bin_index,
	output logic out_valid

	);

	//wrapper: windowing -> fft_controller + radix_2_butterfly +
	//fft_working_bram + twiddle_factor_bram -> spectrum_magnitude

endmodule

