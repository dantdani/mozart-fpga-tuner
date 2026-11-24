
module fft_impl#(parameter FFT_POINTS = 4096)(
    input  wire        clk,
    input  wire        rst,
    input  wire        start,
    output logic       busy,
    output logic       done,
	output logic [3:0]  fft_stage,

	//WINDOWING STUFF
	input wire signed [15:0] sample_in_a,
	input wire signed [15:0] sample_in_b,
	
	input wire [15:0] coeff_in_a, 
	input wire [15:0] coeff_in_b, 
	
	input wire frame_start,
	input wire sample_valid,
	input wire coeff_valid,
	input wire read_en
);
	localparam int NUM_STAGES = $clog2(FFT_POINTS);
	logic [NUM_STAGES:0] addr_a;
  	logic [NUM_STAGES:0] addr_b;
	logic [NUM_STAGES:0]  twiddle_addr;
	logic [NUM_STAGES:0]  window_add_a;
	logic [NUM_STAGES:0]  window_add_b;

	logic butterfly_done, butterfly_start;
	logic read_en, write_en;
	logic [31:0] first_operand;
	logic [31:0] second_operand;
	logic [31:0] twiddle_factor;
	logic [31:0] first_operand_result;
	logic [31:0] second_operand_result;


    // FFT Controller
    fft_controller #(.FFT_POINTS(FFT_POINTS)) Controller (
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


    // WAITING FOR FIRA TO MULTIPLEX BETWEEN THE TWO ADDRESES FOR WINDOW STAGE AND DIT FFT STAGE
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

	twiddle_factor_bram TWIDDLE_ROM (
		.clk(clk),
		.twiddle_addr(twiddle_addr),
		.twiddle_factor_real(twiddle_factor[31:16]),
		.twiddle_factor_imaginary(twiddle_factor[15:0])
);


	//SOME COUNTER LOGIC NEEDED TO WRITE ALL THE WINDOWED DATA TO MEMORY!

	windowing WINDOWING (
		.clk(clk),
		.rst(rst),
		.sample_in_a(sample_in_a),
		.sample_in_b(sample_in_b),
		.coeff_in_a(coeff_in_a),
		.coeff_in_b(coeff_in_b),
		.frame_start(frame_start),
		.sample_valid(sample_valid),
		.coeff_valid(coeff_valid),
		.read_en(read_en_window),
		.sample_out_a(window_out_a),
		.sample_out_b(window_out_b),
		.out_valid(window_out_valid),
		.coeff_addr_a(coeff_addr_a),
		.coeff_addr_b(coeff_addr_b)
	);
endmodule
