module spectrum_bram(
	input wire clk,
	input wire rst,
	input wire write_en,
	input wire [11:0] write_addr,
	input wire [31:0] power_in,
	input wire read_en,
	input wire [11:0] read_addr,
	output logic [31:0] power_out,
	output logic read_valid

	);

	//holds the power spectrum for the pitch detection block to read
	// 4096-sample audio -> fft specturm
	// we get 2049 freq bins
	// each bin stores a 32-bit val (16-bit real, 16-bit imaginary squared sum)

	xilinx_true_dual_port_read_first_2_clock_ram #(
		.RAM_WIDTH(32),
		.RAM_DEPTH(2049),
		.RAM_PERFORMANCE("LOW_LATENCY"),
		.INIT_FILE("")
	) spectrum_bram_inst (
		.clka(clk),
		.clkb(clk),

		.rsta(1'b0),
		.rstb(1'b0),

		.addra(write_addr),
		.addrb(read_addr),

		.dina(power_in),
		.dinb(32'b0),

		.ena(write_en),
		.enb(read_en),

		.wea(write_en),
		.web(1'b0),

		.regcea(1'b1),
		.regceb(1'b1),		

		.douta(),
		.doutb(power_out)
	);


	// signal the next stage (pitch detection) 
	// at this pt we have the correct power vals 
	always_ff @(posedge clk)begin
		if (rst)begin
			read_valid <= 0;			
		end
		else begin
			read_valid <= read_en;
		end
	end
endmodule
