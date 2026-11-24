
module fft_impl(
    input  wire        clk,
    input  wire        rst,
    input  wire        start,
    output logic       busy,
    output logic       done
);


	logic [31:0] first_operand;
	logic [31:0] second_operand;
	logic [31:0] twiddle_factor;
	logic [31:0] first_operand_result;
	logic [31:0] second_operand_result;


    // FFT Controller
    fft_controller Controller (
        .clk(clk),
        .rst(rst),
        .start(start),
        .butterfly_done(butterfly_done),
        .read_en(read_en),
        .write_en(write_en),
        .busy(busy),
        .done(done),
        .addr_a(addr_a),
        .addr_b(addr_b),
        .twiddle_addr(twiddle_addr),
        .fft_stage(fft_stage),
        .butterfly_start(butterfly_start)
    );

    // Radix-2 Butterfly

	radix_2_butterfly BUTTERFLY (
		.clk(clk),
		.rst(rst),

		.first_operand_real(first_operand[31:16]),
		.first_operand_imaginary(first_operand[15:0]),
		.second_operand_real(second_operand[31:16]),
		.second_operand_imaginary(second_operand[15:0]),

		.twiddle_factor_real(twiddle_factor[31:16]),
		.twiddle_factor_imaginary(twiddle_factor[15:0]),

		.in_valid(butterfly_start),

		.first_result_real(first_operand_result[31:16]),
		.first_result_imaginary(first_operand_result[15:0]),
		.second_result_real(second_operand_result[31:16]),
		.second_result_imaginary(second_operand_result[15:0]),

		.out_valid(butterfly_done)
	);


    // FFT Working BRAM
    fft_working_bram our_bram (
        .clk(clk),
        .port_a_addr(addr_a),
        .port_a_write_data(first_operand_result),
        .port_a_read_en(read_en),
        .port_a_write_en(write_en),
        .port_b_addr(addr_b),
        .port_b_write_data(second_operand_result),
        .port_b_read_en(read_en),
        .port_b_write_en(write_en),
        .port_a_read_data(first_operand),
        .port_b_read_data(second_operand)
    );

endmodule
