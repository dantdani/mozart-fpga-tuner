
module fft_controller #(
    parameter int FFT_POINTS = 4096
)(
    input  wire        clk,
    input  wire        rst,
    input  wire        start,
    input  wire        butterfly_done,

    output logic        read_en,
	output logic        write_en,
	output logic        busy,
    output logic        done,
    output logic [11:0] addr_a,
    output logic [11:0] addr_b,
    output logic [10:0]  twiddle_addr,
    output logic [3:0]  fft_stage,
    output logic        butterfly_start
);

    localparam int NUM_STAGES = $clog2(FFT_POINTS);

    // FSM that orchestrates the FFT
    typedef enum logic[2:0] {
        IDLE,
        READ_BRAMS,
        WAIT_FOR_BRAMS,
        BUTTERFLY,
        WRITE_BACK,
        ADVANCE
	} state_t;

    state_t state;

    logic [10:0] a_nonreversed, b_nonreversed;

    // Stage and butterfly counters
    logic [3:0]  stage_counter;
    logic [10:0] butterfly_counter;

    logic stage_icr;
	logic [1:0] read_delayer;

    // Group addressing parameters
    logic [NUM_STAGES:0] group_size;
    logic [NUM_STAGES:0] group_count;
    logic [NUM_STAGES:0] group_idx;
	logic [NUM_STAGES:0] butterfly_stride;
    logic [NUM_STAGES:0] butterfly_offset;
	logic [NUM_STAGES:0] twiddle_stride;
    logic [NUM_STAGES:0] group_base;

    assign group_size           = 1 << stage_counter;
	assign butterfly_stride     = 1 << (stage_counter - 1);
    assign group_count          = FFT_POINTS >> stage_counter;
    assign group_idx            = butterfly_counter >> (stage_counter - 1);
    assign butterfly_offset     = butterfly_counter & (butterfly_stride - 1);
    assign group_base           = group_idx << stage_counter;

    // ---------------------------------------------------------
    // FFT Controller FSM
    // ---------------------------------------------------------

    always_ff @(posedge clk) begin : fft_controller_fsm
        if (rst) begin
            state           <= IDLE;
            addr_a          <= '0;
            addr_b          <= '0;
            twiddle_addr    <= '0;
            butterfly_start <=  0;
        end else begin
            case (state)

                IDLE: begin
                    if (!busy && start) begin
                        state <= READ_BRAMS;
                    end
                end

                READ_BRAMS: begin
                    //DATA ALREADY STORED IN BIT REVERSED ORDER SINCE WE ARE PERFORMING A DIT FFT
				   //ALSO DELAYS THE SYSTEM 1CLK CYCLE AS WE WAIT FOR THE BRAM TO BE READ!
					addr_a 			<= butterfly_offset + group_base;
					addr_b 			<= butterfly_offset + group_base + butterfly_stride;
					twiddle_addr    <= butterfly_offset << (NUM_STAGES - stage_counter);
                    state 			<= WAIT_FOR_BRAMS;
                end

                WAIT_FOR_BRAMS: begin
                    //WE HAVE TO WAIT FOR TWO CYCLES HERE BEFORE WE FEED THE DATA TO THE BETTERFLY STATE.
					if(read_delayer[1])begin
                    	state 			<= BUTTERFLY;
						butterfly_start <= 1'b1;
					end
                    
                end

                BUTTERFLY: begin
                    // Wait for radix-2 butterfly
					butterfly_start <= '0;
                    if (butterfly_done) begin
                        state <= WRITE_BACK;
                    end
                end

                WRITE_BACK: begin
                    // Overwrite BRAM data
                    state <= ADVANCE;
                end

                ADVANCE: begin
                    if (done) begin
                        state <= IDLE;
                    end else begin
                        state <= READ_BRAMS;
                    end
                end

            endcase
        end
    end



	assign write_en = (state == WRITE_BACK);
	assign read_en = (state == WAIT_FOR_BRAMS);

	//	create a read latency wait for state 3
	always_ff@(posedge clk)begin
		if(rst)begin
			read_delayer <= '0;
		end else begin
			if(state == WAIT_FOR_BRAMS)begin
				read_delayer[0] <= 1'b1;
				read_delayer[1] <= read_delayer[0];
			end else begin
				read_delayer <= '0;
			end
		end
	end


    // ---------------------------------------------------------
    // Stage Counter
    // ---------------------------------------------------------

    assign stage_icr = (state == ADVANCE) &&
                       (butterfly_counter == (FFT_POINTS / 2 - 1));

    always_ff @(posedge clk) begin
        if (rst) begin
            stage_counter <= 1;
            busy       	  <= 0;
        end else begin

            if (start && !busy) begin
                busy <= 1'b1;
            end

            if (done) begin
                busy <= '0;
            end

            if ((stage_counter == NUM_STAGES) && stage_icr) begin
                stage_counter <= 1;
            end else begin
                if (stage_icr) begin
                    stage_counter <= stage_counter + 1;
                end
            end

        end
    end

    // ---------------------------------------------------------
    // Butterfly Counter
    // ---------------------------------------------------------

    always_ff @(posedge clk) begin
        if (rst) begin
            butterfly_counter <= '0;
        end else begin
            // Count completed butterfly operations
            if ((state == ADVANCE)) begin
                butterfly_counter <= butterfly_counter + 1;
            end
        end
    end

	assign done = (stage_counter == NUM_STAGES) && (butterfly_counter == (FFT_POINTS / 2 - 1)) && (state == ADVANCE);
	assign fft_stage = stage_counter;

endmodule
