module fft_controller(
	input wire clk,
	input wire rst,
	input wire start,
	input wire [15:0] sample_windowed,
	input wire sample_valid,
	input wire butterfly_done,
	input wire twiddle_valid,
	output logic busy,
	output logic done,
	output logic [10:0] addr_a,
	output logic [10:0] addr_b,
	output logic [9:0] twiddle_addr,
	output logic read_en,
	output logic write_en,
	output logic [3:0] fft_stage,
	output logic butterfly_start

	);

	//mr FSM that orchastrates the fft:
	//  load windowed samples into the working bram
	//  for each stage, for each butterfly pair: read a and b, fetch twiddle,
	//  kick the butterfly, write results back, advance
	//  raise done when the last stage finishes

endmodule
