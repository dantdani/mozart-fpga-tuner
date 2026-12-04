module fft_working_bram(
	input wire clk,
	input wire [11:0] port_a_addr,
	input wire [31:0] port_a_write_data,
	input wire port_a_read_en,
	input wire port_a_write_en,
	input wire [11:0] port_b_addr,
	input wire [31:0] port_b_write_data,
	input wire port_b_read_en,
	input wire port_b_write_en,
	output logic [31:0] port_a_read_data,
	output logic [31:0] port_b_read_data

	);
	//our most dynamic memory and busiest!
	//true dual port BRAM holding the in-place fft data
	//each 32 bit word is {real[15:0], imaginary[15:0]}

	//declare our vivado ip here !!...
	  //  Xilinx True Dual Port RAM, Read First, Dual Clock
  xilinx_true_dual_port_read_first_2_clock_ram #(
    .RAM_WIDTH(32),                       					// Specify RAM data width
    .RAM_DEPTH(4096),                     					// Specify RAM depth (number of entries)
    .RAM_PERFORMANCE("HIGH_PERFORMANCE"), 					// Select "HIGH_PERFORMANCE" or "LOW_LATENCY"
    .INIT_FILE("")                       					// Specify name/location of RAM initialization file if using one (leave blank if not)
  ) fft_working_bram_inst (								// Name of the 
    .addra(port_a_addr),  							// Port A address bus, width determined from RAM_DEPTH
    .addrb(port_b_addr),   							// Port B address bus, width determined from RAM_DEPTH
    .dina(port_a_write_data),     						// Port A RAM input data, width determined from RAM_WIDTH
    .dinb(port_b_write_data),    						// Port B RAM input data, width determined from RAM_WIDTH
    .clka(clk),     								// Port A clock
    .clkb(clk),     								// Port B clock
    .wea(port_a_write_en),    	   						// Port A write enable
    .web(port_b_write_en),    	   						// Port B write enable
    .ena(port_a_read_en | port_a_write_en),      								// Port A RAM Enable, for additional power savings, disable port when not in use
    .enb(port_b_read_en | port_b_write_en),      								// Port B RAM Enable, for additional power savings, disable port when not in use
    .rsta(1'b0),    							 	// Port A output reset (does not affect memory contents)
    .rstb(1'b0),    								// Port B output reset (does not affect memory contents)
    .regcea(1'b1), 								// Port A output register enable
    .regceb(1'b1), 								// Port B output register enable
    .douta(port_a_read_data),  							// Port A RAM output data, width determined from RAM_WIDTH
    .doutb(port_b_read_data)   							// Port B RAM output data, width determined from RAM_WIDTH
  );

endmodule
