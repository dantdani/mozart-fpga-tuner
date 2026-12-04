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
	input wire read_en,

	//SPECTRUM MAGNITUDE STUFF
	input wire        				spectrum_read_en,
	input wire[NUM_STAGES-1:0] 		spectrum_read_addr,
	output logic[DATA_WIDTH-1:0] 	spectrum_power_out,
	output logic        			spectrum_read_valid,
	output logic 					spectrum_ready
);
	localparam int NUM_STAGES = $clog2(FFT_POINTS);
	localparam int DATA_WIDTH = 32;
	logic [NUM_STAGES - 1:0] addr_a;
  	logic [NUM_STAGES - 1:0] addr_b;
	// twiddle bram stores 2048 entries -> needs only 11 bits
	logic [NUM_STAGES - 2:0]  twiddle_addr;

	logic butterfly_done, butterfly_start;
	logic fft_read_en, fft_write_en;
	logic [DATA_WIDTH-1:0] first_operand;
	logic [DATA_WIDTH-1:0] second_operand;
	logic [DATA_WIDTH-1:0] twiddle_factor;
	logic [DATA_WIDTH-1:0] first_operand_result;
	logic [DATA_WIDTH-1:0] second_operand_result;

	// signals for windowing
	logic signed [DATA_WIDTH/2 - 1:0] window_out_a, window_out_b;
	logic window_out_valid;	
	logic [NUM_STAGES-1:0] coeff_addr_a, coeff_addr_b; // hann coeff addresses 

	// mux to choose between windowing writing samples and fft controller reads/writes butterfly results
	logic is_windowing;

	// signals that all 4096 windowed samples are stored
	logic frame_ready;

	// counter logic to write the windowed samples to fft_working_bram
	logic [NUM_STAGES - 1:0]  window_add_a;
	logic [NUM_STAGES - 1:0]  window_add_b;
		// bit-reversed write addresses so the DIT stage 1 reads in order
	logic [NUM_STAGES - 1:0]  window_add_a_rev;
	logic [NUM_STAGES - 1:0]  window_add_b_rev;

	//IVERILOG crash!! bit reverals!!....
	always_comb begin
		for (int i = 0; i < NUM_STAGES; i++) begin
			window_add_a_rev[i] = window_add_a[NUM_STAGES - 1 - i];
			window_add_b_rev[i] = window_add_b[NUM_STAGES - 1 - i];
		end
	end
	
	logic fft_start;

	// all windowed samples are stored and we are not currently doing fft computation -> fft_controller is not busy
	assign fft_start = start && frame_ready && !busy;


	// we dont want to interrupt an ongoing fft computation due to the arrival of a new audio frame
	// frame_start -> indicates a request to start processing a new audio frame
	// start_frame -> the approved req; fpga is ready to accept the new frame
	logic start_frame;
	assign start_frame = frame_start && !busy && !is_windowing && !frame_ready && !is_draining;


    // FFT Controller
    fft_controller #(.FFT_POINTS(FFT_POINTS)) Controller (
        .clk(clk),
        .rst(rst),
        .start(fft_start),
        .butterfly_done(butterfly_done),
        .read_en(fft_read_en),
        .write_en(fft_write_en),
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


	    //WORKING BRAM PORT MULTIPLEXING
    // three owners of the working BRAM, never at the same time:
    //   windowing  -> writes windowed samples at bit-reversed addresses (both ports)
    //   draining   -> port A reads bins 0..2047 for the spectrum, port B idle
    //   controller -> butterfly read/write on both ports
    logic [NUM_STAGES-1:0]   bram_a_addr,       bram_b_addr;
    logic [DATA_WIDTH-1:0]   bram_a_write_data, bram_b_write_data;
    logic                    bram_a_read_en,    bram_b_read_en;
    logic                    bram_a_write_en,   bram_b_write_en;

    always_comb begin
        // default: controller owns the BRAM
        bram_a_addr       = addr_a;
        bram_b_addr       = addr_b;
        bram_a_write_data = first_operand_result;
        bram_b_write_data = second_operand_result;
        bram_a_read_en    = fft_read_en;
        bram_b_read_en    = fft_read_en;
        bram_a_write_en   = fft_write_en;
        bram_b_write_en   = fft_write_en;

        if (is_windowing) begin
            bram_a_addr       = window_add_a_rev;
            bram_b_addr       = window_add_b_rev;
            bram_a_write_data = {window_out_a, 16'b0};
            bram_b_write_data = {window_out_b, 16'b0};
            bram_a_read_en    = 1'b0;
            bram_b_read_en    = 1'b0;
            bram_a_write_en   = window_out_valid;
            bram_b_write_en   = window_out_valid;
        end else if (is_draining) begin
			/* leading counter, NOT drain_addr for 
			Pipeling purposes here(data available 
			after 2 cycles). Only read port a is used!*/
            bram_a_addr       = drain_bin; 
            bram_a_read_en    = 1'b1;
            bram_a_write_en   = 1'b0;
            bram_b_read_en    = 1'b0;
            bram_b_write_en   = 1'b0;
        end
    end

    fft_working_bram our_bram (
        .clk(clk),

        .port_a_addr(bram_a_addr),
        .port_a_write_data(bram_a_write_data),
        .port_a_read_en(bram_a_read_en),
        .port_a_write_en(bram_a_write_en),

        .port_b_addr(bram_b_addr),
        .port_b_write_data(bram_b_write_data),
        .port_b_read_en(bram_b_read_en),
        .port_b_write_en(bram_b_write_en),

        .port_a_read_data(first_operand),
        .port_b_read_data(second_operand)
    );

	twiddle_factor_bram TWIDDLE_ROM (
		.clk(clk),
		.twiddle_addr(twiddle_addr),
		.twiddle_factor_real(twiddle_factor[31:16]),
		.twiddle_factor_imaginary(twiddle_factor[15:0])
);

	// port b writes to next addr of port a
	// we write to address in pairs using the two available ports
	assign window_add_b = window_add_a + 1;

	always_ff @(posedge clk)begin
		if (rst || start_frame)begin
			window_add_a <= 0;
		end
		else if (is_windowing && window_out_valid)begin
			window_add_a <= window_add_a + 2;	
		end
	end

	// controller to decide fft_working_bram usage between windoiwng and fft
	// is_windowing -> currently writing windowed samples
	// frame_ready -> done writing all 4096 samples? 
	always_ff @(posedge clk)begin
		if (rst)begin
			is_windowing <= 0;
			frame_ready <= 0;
		end
		else if (start_frame)begin
			is_windowing <= 1;
			frame_ready <= 0;
		end
		else if (is_windowing && window_out_valid && window_add_a == FFT_POINTS - 2)begin
			// we are done with windowing writes for the current samples
			// so we give the bram to the fft controller
			is_windowing <= 0;
			frame_ready <= 1;
		end
		else if (fft_start)begin
			// here fft has started processing the stored windowed samples
			frame_ready <= 0;
		end
	end

	windowing WINDOWING (
		.clk(clk),
		.rst(rst),
		.sample_in_a(sample_in_a),
		.sample_in_b(sample_in_b),
		.coeff_in_a(coeff_in_a),
		.coeff_in_b(coeff_in_b),
		.frame_start(start_frame),
		.sample_valid(sample_valid),
		.coeff_valid(coeff_valid),
		.read_en(read_en),
		.sample_out_a(window_out_a),
		.sample_out_b(window_out_b),
		.out_valid(window_out_valid),
		.coeff_addr_a(coeff_addr_a),
		.coeff_addr_b(coeff_addr_b)
	);





	
	// ..fft is done cookin so now we gotta pull the results out of the working bram
	// and hand them to the power block....only bins 0 to 2047 matter since real input mirrors the rest!
	// is_draining -> set on done, cleared when drain_addr hits 2047 (last read fired)
	// drain_addr  -> walks 0..2047 one per clk, drives port a addr + read_en while draining
	// bram takes 2 clks to answer so drain_valid and drain_bin are is_draining/drain_addr delayed by 2
	// -> when drain_valid is high first_operand IS the result for bin drain_bin..thats the contract!
	// port a write_en must be 0 while draining and start_frame must wait for !is_draining
	// or the next frame stomps the bram while we are still reading it!!....
		/* drain: read results out of fft_working_bram into the spectrum path 
				The FFT ENGINE OWNS THE WORKIN 
				BRAMS BOYS SO THIS NIGGA MUST BE HERE*/
	logic        drain_valid;        //port A read data is a result this cycle
	logic        drain_valid_piplined;
	logic 		 is_draining; 
	logic [11:0] drain_bin, drain_addr; 
	logic [11:0] drain_bin_piplined;          //bin index matching port A read data

	always_ff@(posedge clk)begin
		if(rst)begin
			is_draining 				<= 0;
			drain_valid 				<= 0;
			drain_bin  					<= 0;
		end else begin
			drain_valid 				<= is_draining;
			if(done && !is_draining)begin
				is_draining 			<= 1'b1;
			end else begin
				if((drain_bin == FFT_POINTS/2 - 1)&&is_draining)begin
					is_draining 		<= 0;
				end
			end
			if(is_draining)begin
				if((drain_bin == FFT_POINTS/2 - 1))begin
					drain_bin 			<= 0;
				end else begin
					drain_bin 			<= drain_bin + 1;

				end
			end
		end
	end
				
	//pipline the drain and the address to leave the system;
	always_ff@(posedge clk)begin
		if(rst)begin
			drain_bin_piplined 			<= 0;
			drain_addr 					<= 0;
			drain_valid_piplined	 	<= 0;
		end else begin
			drain_bin_piplined			<= drain_bin;
			drain_addr 					<= drain_bin_piplined;
			drain_valid_piplined		<= drain_valid;
		end
	end

	//SET THE spectrum_ready HANDSHAKE BIT FOR fundamental_freq_detector module!
	always_ff@(posedge clk)begin
		if(rst)begin
			spectrum_ready <= 0;
		end else begin
			spectrum_ready <= power_valid && (power_bin_index == (FFT_POINTS/2 -1));

	// spectrum_magnitude -> spectrum_bram
	logic [DATA_WIDTH-1:0] power_freq_bin;
	logic [NUM_STAGES-1:0] power_bin_index;
	logic        		   power_valid;

	//SPECTRUM COMPUTATION STUFF
		spectrum_magnitude POWER (
		.clk(clk),
		.rst(rst),
		.fft_output_real(first_operand[31:16]),
		.fft_output_imaginary(first_operand[15:0]),
		.fft_data_valid(drain_valid_piplined),
		.fft_freq_bin_index(drain_addr),
		.power_freq_bin(power_freq_bin),
		.corresponding_bin_index(power_bin_index),
		.out_valid(power_valid)
	);

	spectrum_bram SPECTRUM (
		.clk(clk),
		.rst(rst),
		.write_en(power_valid),
		.write_addr(power_bin_index),
		.power_in(power_freq_bin),
		.read_en(spectrum_read_en),      // port: from pitch block
		.read_addr(spectrum_read_addr),  // port: from pitch block
		.power_out(spectrum_power_out),  // port: to pitch block
		.read_valid(spectrum_read_valid) // port: to pitch block
	);
endmodule