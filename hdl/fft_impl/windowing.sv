module windowing(
	input wire clk,
	input wire rst,
	input wire signed [15:0] sample_in_a,
	input wire signed [15:0] sample_in_b,
	
	input wire [15:0] coeff_in_a, // hann coefffs in [0, 1]
	input wire [15:0] coeff_in_b, // hann coefffs in [0, 1]
	
	input wire frame_start,
	input wire sample_valid,
	input wire coeff_valid,
	input wire read_en,

	
	output logic signed [15:0] sample_out_a,
	output logic signed [15:0] sample_out_b,
	
	output logic out_valid,

	output logic [11:0] coeff_addr_a,
	output logic [11:0] coeff_addr_b // need to deal with 4096 coefficients for the Hann window
	// ceil(log_2(4096)) = 12
	);

	// keep two ptrs; one follows the other
	assign coeff_addr_b =  coeff_addr_a + 1;
	
	//multiplies each incoming sample by its window coefficient
	//walks coeff_addr from 0 at frame_start
	
	// need to know which hann coeff to use -> stored in window_coeffcients_bram
	always_ff @(posedge clk)begin
		if (rst || frame_start)begin
			coeff_addr_a <= 0;
		end
		else if (read_en)begin
			coeff_addr_a <= coeff_addr_a + 2; // need two shift by 2; prev one is taken care of the other ptr
		end
	end

	// once we have the sample_in, we need to wait for the corresponding hann coeffcient to do the multiplciaiton
	// so, we store the value 
	logic signed [15:0] sample_storage_a;
	logic signed [15:0] sample_storage_b;

	// coeffs vals
	logic [15:0] coeff_storage_a;
	logic [15:0] coeff_storage_b;
	
	logic sample_storage_valid;

	always_ff @(posedge clk)begin
		if (rst)begin
			sample_storage_a <= 0;
			sample_storage_b <= 0;
			sample_storage_valid <= 0;
			
			coeff_storage_a <= 0;
			coeff_storage_b <= 0;
			
		end
		else begin
			sample_storage_a <= sample_in_a;
			sample_storage_b <= sample_in_b;
			sample_storage_valid <= sample_valid && coeff_valid;

			coeff_storage_a <= coeff_in_a;
			coeff_storage_b <= coeff_in_b;
		end
	end

	// multiply each sample val by the corresponding hann coeff
	// here audio -> 16-bit signed and the hann coeff is 17-bit signed -> need 16+17bits=33bits
	logic signed [32:0] multiplied_a;
	logic signed [32:0] multiplied_b;
	logic multiplication_valid;

	always_ff @(posedge clk)begin
		if (rst)begin
			multiplied_a <= 0;
			multiplied_b <= 0;
			multiplication_valid <= 0;
		end
		else begin
			multiplied_a <= sample_storage_a * $signed({1'b0, coeff_storage_a});
			multiplied_b <= sample_storage_b * $signed({1'b0, coeff_storage_b});
			// we use prev stored vals
			multiplication_valid <= sample_storage_valid;
		end	
	end

	// process result
	always_ff @(posedge clk)begin
		if (rst)begin
			sample_out_a <= 0;
			sample_out_b <= 0;
			out_valid <= 0;
		end
		else begin
			sample_out_a <= multiplied_a >>> 16;
			sample_out_b <= multiplied_b >>> 16;
			out_valid <= multiplication_valid;
		end

	end
	
endmodule
