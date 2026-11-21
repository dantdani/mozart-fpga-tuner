module twiddle_factor_bram(
	input wire clk,
	input wire [10:0] twiddle_addr, //2048 points are enough since we do 12 stage of 2028 points 
	output logic [15:0] twiddle_factor_real,
	output logic [15:0] twiddle_factor_imaginary	
	);

	//fft conststants stored and read from here for the tranforms
	//computation!

	// this is a read onlhy memory so we just read the  given address data!!...
	xilinx_single_port_ram_read_first #(
		.RAM_WIDTH(32),                       						// Specify RAM data width
		.RAM_DEPTH(2048),                     						// Specify RAM depth (number of entries)
		.RAM_PERFORMANCE("HIGH_PERFORMANCE"), 						// Select "HIGH_PERFORMANCE" or "LOW_LATENCY" 
		.INIT_FILE(`FPATH(twiddle.mem))          					// Specify name/location of RAM initialization file if using one (leave blank if not)
<<<<<<< HEAD
	) your_instance_name (
		.addra(twiddle_addr),     							// Address bus, width determined from RAM_DEPTH
		.dina('0),       								// RAM input data, width determined from RAM_WIDTH
		.clka(clk),       								// Clock
		.wea(1'b0),        								// Write enable
		.ena(1'b1),         								// RAM Enable, for additional power savings, disable port when not in use
		.rsta(1'b0),       								// Output reset (does not affect memory contents)
		.regcea(1'b1),   								// Output register enable
		.douta({twiddle_factor_real,twiddle_factor_imaginary})      			// RAM output data, width determined from RAM_WIDTH
=======
	) twiddle_rom (
		.addra(twiddle_addr),     									// Address bus, width determined from RAM_DEPTH
		.dina('0),       											// RAM input data, width determined from RAM_WIDTH
		.clka(clk),       											// Clock
		.wea(1'b0),        											// Write enable
		.ena(1'b1),         										// RAM Enable, for additional power savings, disable port when not in use
		.rsta(1'b0),       											// Output reset (does not affect memory contents)
		.regcea(1'b1),   											// Output register enable
		.douta({twiddle_factor_real,twiddle_factor_imaginary})      // RAM output data, width determined from RAM_WIDTH
>>>>>>> d6c59e4 (..)
	);

endmodule
