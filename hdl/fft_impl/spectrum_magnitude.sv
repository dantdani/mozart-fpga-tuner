module spectrum_magnitude(
	input wire clk,
	input wire rst,
	input wire signed [15:0] fft_output_real,
	input wire signed [15:0] fft_output_imaginary,
	input wire fft_data_valid,
	input wire [11:0] fft_freq_bin_index,
	output logic [31:0] power_freq_bin,
	output logic [11:0] corresponding_bin_index,
	output logic out_valid

	);
	//NOTHING WITHOUT POWER IS USEFUL~!
	//power = real^2 + imaginary^2 for each output bin

	logic signed [31:0] squared_real, squared_imaginary;

	assign squared_real = fft_output_real * fft_output_real;
	assign squared_imaginary = fft_output_imaginary * fft_output_imaginary;

	always_ff @(posedge clk)begin
		if (rst)begin
			power_freq_bin <= 0;
			corresponding_bin_index <= 0;
			out_valid <= 0;
		end
		else begin
			power_freq_bin <= squared_real + squared_imaginary;
			corresponding_bin_index <= fft_freq_bin_index;
			out_valid <= fft_data_valid;
		end
	
	end
endmodule
