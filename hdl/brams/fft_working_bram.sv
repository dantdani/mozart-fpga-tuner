module fft_working_bram(
	input wire clk,
	input wire [10:0] port_a_addr,
	input wire [31:0] port_a_write_data,
	input wire port_a_read_en,
	input wire port_a_write_en,
	input wire [10:0] port_b_addr,
	input wire [31:0] port_b_write_data,
	input wire port_b_read_en,
	input wire port_b_write_en,
	output logic [31:0] port_a_read_data,
	output logic [31:0] port_b_read_data

	);
	//our most dynamic meoery and busiest!
	//true dual port BRAM holding the in-place fft data
	//each 32 bit word is {real[15:0], imaginary[15:0]}

endmodule
