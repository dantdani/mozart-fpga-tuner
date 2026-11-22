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


	//posible fsm track subject to change if needed!
	typedef enum data_type { 
		IDLE,
		READ_BRAMS,
		WAIT_FOR_BRAMS,
		BUTTERFLY,
		WRITE_BACK,
		ADVANCE
	 } states;

	 states state;

	 always_ff @(posedge clk)begin : fft_controller_fsm
	 	if(rst)begin
			state <= IDLE;
		end else begin
			case(state)
				IDLE: begin
					//SOME LOGIC
					end
				READ_BRAMS: begin
					//SOME LOGIC
					end
				WAIT_FOR_BRAMS: begin
					//TWO LATENCY READ
					end
				BUTTERFLY: begin
					//WAIT FOR THE RADIX_2_BUTTERFLY MODULE/MODULES(IF IN PARALLEL)
					end
				WRITE_BACK: begin
					//OVERWRITE THE BRAMS DATA/UPDATE THE DATA FOR NEXT STATGE
					end
				ADVANCE: begin
					//GO TO THE NEXT STAGE 
					end
			endcase
		end
	 end

//STAGE COUNTER TO KEEP TRACK OF STAGES AND PROPER ADDRESSING!

logic[3:0] stage_counter;

always_ff@(posedge clk)begin
	if(rst)begin
		stage_counter <= '0;
	end else begin
		//SOME STAGE COUNTING LOGIC HERE 
	end
end

endmodule
