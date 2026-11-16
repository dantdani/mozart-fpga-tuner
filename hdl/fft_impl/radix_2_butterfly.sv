module radix_2_butterfly(
	input wire clk,
	input wire rst,
	input wire signed [15:0] first_operand_real,
	input wire signed [15:0] first_operand_imaginary,
	input wire signed [15:0] second_operand_real,
	input wire signed [15:0] second_operand_imaginary,
	input wire signed [15:0] twiddle_factor_real,
	input wire signed [15:0] twiddle_factor_imaginary,
	input wire in_valid,
	output logic signed [15:0] first_result_real,
	output logic signed [15:0] first_result_imaginary,
	output logic signed [15:0] second_result_real,
	output logic signed [15:0] second_result_imaginary,
	output logic out_valid

	);
	//Feelinnnn Tuuukeyy..Cooley Cool!!
	//one radix-2 DIT butterfly:
	//  t  = second_operand * twiddle   (complex multiply)
	//  first_result  = first_operand + t
	//  second_result = first_operand - t
	//fixed point, pipelined, out_valid follows in_valid by the latency

endmodule
