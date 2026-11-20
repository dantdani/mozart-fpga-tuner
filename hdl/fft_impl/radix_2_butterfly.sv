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

	logic signed [31:0] temp_real_first, temp_real_second;
	logic signed [31:0] temp_ima_first, temp_ima_second;
	logic signed [32:0] temp_real, temp_ima;
	//compute the temporary here....
	always_ff@(posedge clk)begin
		if(rst)begin
			temp_real_first  <= '0;
			temp_real_second <= '0;
			temp_ima_first   <= '0;
			temp_ima_second  <= '0;
			temp_real        <= '0;
			temp_ima         <= '0;
			first_result_real      <= '0;
			first_result_imaginary <= '0;
			second_result_real     <= '0;
			second_result_imaginary <= '0;
			out_valid              <= 1'b0;
		end else begin
			//compute the temporary value  make it paralallized and piplined actually!...4dsps
			temp_real_first <= second_operand_real*twiddle_factor_real;		
			temp_real_second <= second_operand_imaginary*twiddle_factor_imaginary;
			temp_ima_first <= second_operand_real*twiddle_factor_imaginary; 
			temp_ima_second <= second_operand_imaginary* twiddle_factor_real;

			//pilpiled so next clk cycle add then up
			temp_ima <= temp_ima_first + temp_ima_second;
			temp_real <= temp_real_first - temp_real_second;
						
		end

	end
	//shift down the temporary values to 16 bits to match first input and output!...
	//note we are using Q2:14 fixed point reperesenation here!
	logic signed[15:0] 16_btemp_real, 16_btemp_ima;
	//make sure it is a signed operation as well!!
	assign 16_btemp_ima = temp_ima >>> 14;
	assign 16_btemp_real = temp_real >>> 14;

	//for piplining purposes we need to delay signal first input by two clkc cycles 
	logic signed[15:0] pipelined_first_real_operand[0:1], pipelined_first_imaginary_operand[0:1];
	always_ff@(posedge clk)begin
		if(rst)begin
			pipelined_first_real_operand[0]      <= '0;
			pipelined_first_real_operand[1]      <= '0;
			pipelined_first_imaginary_operand[0] <= '0;
			pipelined_first_imaginary_operand[1] <= '0;
		end else begin
			pipelined_first_real_operand[0]      <= first_operand_real;
			pipelined_first_real_operand[1]      <= pipelined_first_real_operand[0];
			pipelined_first_imaginary_operand[0] <= first_operand_imaginary;
			pipelined_first_imaginary_operand[1] <= pipelined_first_imaginary_operand[0];
		end
	end

	//now compute the butter flies!....
	always_ff@(posedge clk)begin
		if(rst)begin
			first_result_real       <= '0;
			first_result_imaginary  <= '0;
			second_result_real      <= '0;
			second_result_imaginary <= '0;
		end else begin
			first_result_real <= pipelined_first_real_operand[1] + 16_btemp_real;
			second_result_real <= pipelined_first_real_operand[1] - 16_btemp_real;
			//imaginary stuff
			first_result_imaginary <= pipelined_first_imaginary_operand[1] + 16_btemp_ima;
			second_result_imaginary <= pipelined_first_imaginary_operand[1] - 16_btemp_ima;
		end
	end
endmodule
