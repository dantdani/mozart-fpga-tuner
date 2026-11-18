module windowing(
	input wire clk,
	input wire rst,
	input wire signed [15:0] sample_in,
	input wire [15:0] coeff_in, // hann coefffs in [0, 1]
	input wire frame_start,
	input wire sample_valid,
	input wire coeff_valid,
	output logic signed [15:0] sample_out,
	output logic out_valid,
	output logic [11:0] coeff_addr // need to deal with 4096 coefficients for the Hann window
	// ceil(log_2(4096)) = 12
	);

	//multiplies each incoming sample by its window coefficient
	//walks coeff_addr from 0 at frame_start

	// need to know which hann coeff to use -> stored in window_coeffcients_bram
	always_ff @(posedge clk)begin
		if (rst || frame_start)begin
			coeff_addr <= 0;
		end
		else if (sample_valid)begin
			coeff_addr <= coeff_addr + 1;
		end
	end

	// once we have the sample_in, we need to wait for the corresponding hann coeffcient to do the multiplciaiton
	// so, we store the value 
	logic signed [15:0] sample_storage;
	logic sample_storage_valid;

	always_ff @(posedge clk)begin
		if (rst)begin
			sample_storage <= 0;
			sample_storage_valid <= 0;
		end
		else begin
			sample_storage <= sample_in;
			sample_storage_valid <= sample_valid;
		end
	end
endmodule
