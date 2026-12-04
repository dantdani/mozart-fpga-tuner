`ifdef SYNTHESIS
`define FPATH(X) `"X`"
`else
`define FPATH(X) `"../../data/X`"
`endif
module window_coefficients_bram(
	input wire clk,
	input wire rst,
	input wire [11:0] coeff_addr_a,
	input wire [11:0] coeff_addr_b,
	input wire read_en,
	output logic [15:0] coeff_out_a,
	output logic [15:0] coeff_out_b,
	output logic coeff_valid
	);
	// this stores 4096 precomputed Hann coeffs

	xilinx_true_dual_port_read_first_2_clock_ram #(
		.RAM_WIDTH(16),
		.RAM_DEPTH(4096),
		.RAM_PERFORMANCE("LOW_LATENCY"),
		.INIT_FILE(`FPATH(hann_coeffs.mem))
	) hann_bram (
		.addra(coeff_addr_a),
		.dina(16'b0),
		.clka(clk),
		.wea(1'b0),
		.ena(read_en),
		.rsta(rst),
		.regcea(1'b1),
		.douta(coeff_out_a),

		.addrb(coeff_addr_b),
		.dinb(16'b0),
		.clkb(clk),
		.web(1'b0),
		.enb(read_en),
		.rstb(rst),
		.regceb(1'b1),
		.doutb(coeff_out_b)
	);
	
	always_ff @(posedge clk)begin
		if (rst)begin
			coeff_valid <= 0;
		end
		else begin
			// use read_en -> to read data from mem at next risiing edge
			coeff_valid <= read_en;
		end
	end

endmodule