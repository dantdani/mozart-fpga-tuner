module fft_impl#(parameter FFT_POINTS = 4096)(
    input  wire        			clk,
    input  wire        			rst,
    input  wire        			start,
    output logic       			busy,
    output logic       			done,
	output logic [3:0]  		fft_stage,

	//WINDOWING STUFF
	input wire signed [15:0] 	sample_in_a,
	input wire signed [15:0] 	sample_in_b,
	
	input wire [15:0] 			coeff_in_a, 
	input wire [15:0] 			coeff_in_b, 
	
	input wire 					frame_start,
	input wire 					sample_valid,
	input wire 					coeff_valid,
	input wire 					read_en,

	//SPECTRUM MAGNITUDE STUFF
	input wire        			spectrum_read_en,
	input wire [11:0] 			spectrum_read_addr,
	output logic [31:0] 		spectrum_power_out,
	output logic        		spectrum_read_valid,
	output logic 				spectrum_ready,
	output logic [31:0]			spectrum_max_power
);
	//FFT RELATED SIGNALS AND ADDRESS PORTS
	localparam int NUM_STAGES 	= 	$clog2(FFT_POINTS);
	localparam int DATA_WIDTH 	= 	32;
	logic [NUM_STAGES - 1:0] 		addr_a;
  	logic [NUM_STAGES - 1:0] 		addr_b;
	logic [NUM_STAGES - 2:0]  		twiddle_addr;	// twiddle bram stores 2048 entries -> needs only 11 bits
	logic 							butterfly_done;
	logic 							butterfly_start;
	logic 							fft_read_en;
	logic 							fft_start;
	logic 							start_frame;
	logic 							fft_write_en;
	logic [DATA_WIDTH-1:0] 			first_operand;
	logic [DATA_WIDTH-1:0] 			second_operand;
	logic [DATA_WIDTH-1:0] 			twiddle_factor;
	logic [DATA_WIDTH-1:0] 			first_operand_result;
	logic [DATA_WIDTH-1:0] 			second_operand_result;
	
	//WINDOWING RELATED SIGNALS AND ADDRESS PORTS
	logic signed [DATA_WIDTH/2-1:0] window_out_a, window_out_b;
	logic 							window_out_valid;	
	logic [NUM_STAGES-1:0] 			coeff_addr_a;		//hann coeff addresses 
	logic [NUM_STAGES-1:0] 			coeff_addr_b; 		//hann coeff addresses 
	logic 							is_windowing;
	logic 							frame_ready; 		// signals that all 4096 windowed samples are stored
	logic [NUM_STAGES - 1:0]  		window_add_a;		// counter logic to write the windowed samples to fft_working_bram
	logic [NUM_STAGES - 1:0]  		window_add_b;
	logic [NUM_STAGES - 1:0]  		window_add_a_rev; 	//bit-reversed write addresses so the DIT stage 1 reads in order
	logic [NUM_STAGES - 1:0]  		window_add_b_rev;
	
	//IVERILOG X VIVADO COMPATIBLE BITREVERSAL LOGIC
	always_comb begin
		for (int i = 0; i < NUM_STAGES; i++) begin
			window_add_a_rev[i]  = 	window_add_a[NUM_STAGES - 1 - i];
			window_add_b_rev[i]  = 	window_add_b[NUM_STAGES - 1 - i];
		end
	end
	// all windowed samples are stored and we are not currently doing fft computation -> fft_controller is not busy
	// we dont want to interrupt an ongoing fft computation due to the arrival of a new audio frame
	// frame_start -> indicates a request to start processing a new audio frame
	// start_frame -> the approved req; fpga is ready to accept the new frame
	assign fft_start = start && frame_ready && !busy;
	assign start_frame = frame_start && !busy && !is_windowing && !frame_ready;

    // FFT 	CONTROLLER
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

    //RADIX-2 ENGINE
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
    //three owners of the working BRAM, never at the same time:
    //windowing  -> writes windowed samples at bit-reversed addresses (both ports)
    //draining   -> port A reads bins 0..2047 for the spectrum, port B idle
    //controller -> butterfly read/write on both ports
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

	//controller to decide fft_working_bram usage between windoiwng and fft
	//is_windowing -> currently writing windowed samples
	//frame_ready -> done writing all 4096 samples? 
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

	// ---------------------------------------------------------------------
	// Drain: copy FFT results out of the working BRAM into the spectrum path.
	//
	// The input is real, so bin N-k is the conjugate of bin k and the power
	// spectrum is symmetric. Only bins 0..2047 are read out.
	//
	//   is_draining  : set on the controller's done pulse, cleared on the
	//                  cycle drain_bin reaches 2047 (the last read is issued).
	//   drain_bin    : counts 0..2047, one per clock. Drives port A address
	//                  and read_en while draining.
	//
	// The BRAM has a 2-cycle read latency, so the valid flag and the bin
	// label are each delayed by two registers to line up with the data:
	//
	//   drain_valid_piplined : high when first_operand holds a valid result
	//   drain_addr           : the bin index that result belongs to
	//
	// While draining, port A write_en is held low and start_frame is blocked,
	// so the next frame cannot overwrite the BRAM before it has been read.
	// The FFT engine owns the working BRAM, so this logic lives here.
	// ---------------------------------------------------------------------
	logic        drain_valid;           // is_draining delayed 1
	logic        drain_valid_piplined;  // is_draining delayed 2: port A data is a result
	logic        is_draining;
	logic [11:0] drain_bin;             // leading counter, drives the BRAM address
	logic [11:0] drain_bin_piplined;    // drain_bin delayed 1
	logic [11:0] drain_addr;            // drain_bin delayed 2: bin label for the squarer
	logic last_drain_bin;
	assign last_drain_bin = (drain_bin == FFT_POINTS/2 - 1);

	always_ff @(posedge clk) begin
		if (rst) begin
			is_draining <= 1'b0;
			drain_valid <= 1'b0;
			drain_bin   <= '0;
		end else begin
			drain_valid <= is_draining;

			// flag: set on done, clear once the last read has been issued
			if (done && !is_draining)
				is_draining <= 1'b1;
			else if (is_draining && last_drain_bin)
				is_draining <= 1'b0;

			// counter: walk 0..2047 while draining, wrap on the last bin
			if (is_draining)
				drain_bin <= last_drain_bin ? '0 : drain_bin + 1'b1;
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

	// spectrum_magnitude -> spectrum_bram
	logic [31:0] power_freq_bin;
	logic [11:0] power_bin_index;
	logic        power_valid;
	always_ff @(posedge clk) begin
		if (rst) begin
			spectrum_ready <= 1'b0;
		end else begin
			spectrum_ready <= power_valid && (power_bin_index == FFT_POINTS / 2 - 1);
		end
    end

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

	// loudest bin of the frame, excluding dc. used by the pitch block as a floor
	// for candidate fundamentals. reset when the drain begins, final by spectrum_ready
	always_ff @(posedge clk) begin
		if (rst) begin
			spectrum_max_power <= '0;
		end else if (done && !is_draining) begin
			spectrum_max_power <= '0;
		end else if (power_valid && (power_bin_index >= 12'd6) && (power_freq_bin > spectrum_max_power)) begin
			spectrum_max_power <= power_freq_bin;
		end
	end
endmodule