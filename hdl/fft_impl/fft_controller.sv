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

	//	Mr FSM that orchastrates the fft:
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

	logic [10:0] a_nonreversed, b_nonreversed;




	 always_ff @(posedge clk)begin : fft_controller_fsm
	 	if(rst)begin
			state <= IDLE;
			b_nonreversed <= '0;
			a_nonreversed <= '0;
		end else begin
			case(state)
				IDLE: begin
					//	WHEN NEW DATA IS READY /SAMPLED FROM THE WINDOWED BRAM
					if(!busy && start)begin
						state <= READ_BRAMS;
						busy <= 1'b1;
					end
				end
				READ_BRAMS: begin
					//READ HAPPENS IN BIT-REVERSED ORDER SINCE WE IMPLEMENT DIT DFFT
					//THE ADDRESS IS STAGE DEPENDENT AND THE SELECTION IS AS FOLLOWS 
					//ONCE WE SET THE ADDRESSES WE NEED TO WAIT FOR TWO CYCLES ONE IN THIS STATE ANOTHER IN THE NEXT
					// start from 0 if butterfly is zero and we ib=n that state !
					//later we hadle thse addresses all togther to cinfirm twiddle valid and all that stuf!!...for now let it be like this
					if(butterfly_counter == 0)begin
						twiddle_addr <= 0;
						a_nonreversed <= 0;
						b_nonreversed <= 0;
					end else begin
						twiddle_addr <= twiddle_addr + (2 << (12 - stage_counter));
						a_nonreversed <= addr_a + 1;
						b_nonreversed <= (a + (2 << (stage_counter -1))) + 1;
					end
					state <= WAIT_FOR_BRAMS;
					end
				WAIT_FOR_BRAMS: begin
					//TWO LATENCY READ
					if(sample_valid)begin
						state <= BUTTERFLY;
					end
				end
				BUTTERFLY: begin
					//WAIT FOR THE RADIX_2_BUTTERFLY MODULE/MODULES(IF IN PARALLEL)
					if(butterfly_done)begin
						state <= WRITE_BACK;
					end
					end
				WRITE_BACK: begin
					//OVERWRITE THE BRAMS DATA/UPDATE THE DATA FOR NEXT STATGE
					//our addresses from read stage do not change here so we just advance to the next stage
					state <= ADVANCE;
					end
				ADVANCE: begin
					//WE ARE HERE FOR ONLY A SINGLE CYCLE --> MOORE FSM SO WE USE THIS STAGE TO UPDATE OUR STAGE COUNTER
					if(stage == 12)begin
						state <= IDLE;
						done <= 1'b1;
					end else begin
						state <= READ_BRAMS;
					end
					end
			endcase
		end
	 end
//REVERSE THE BITS FOR READING AND WRING THE ADDRESSES!!
assign addr_a = {<<{a_nonreversed}};
assign addr_b = {<<{b_nonreversed}};

//STAGE COUNTER TO KEEP TRACK OF STAGES AND PROPER ADDRESSING!

logic[3:0] stage_counter;
logic started;
logic stage_icr;
assign stage_icr = (state == ADVANCE) && (twiddle_counter == 2047); //(state == ADVANCE && twiddle_counter == 2047)
always_ff@(posedge clk)begin
	if(rst)begin
		stage_counter <= 1;
		started <= 0;
	end else begin
		//SOME STAGE COUNTING LOGIC HERE 
		if(start)begin
			started <= 1'b1;
		end

		if(done)begin
			started <= '0;
		end
		if((stage_counter == 11) && stage_icr)begin
			stage_counter <= 0;
		end else begin
			if(stage_icr)begin
				stage_counter <= stage_counter + 1;
			end
		end
	end
end


logic[10:0] butterfly_counter;

always_ff@(posedge clk)begin
	if(rst)begin
		butterfly_counter <= '0;
	end else begin
		//HERE WE COMPUTE THE NUMBER OF BUTTERFLY OPS COMPLETED
		//IT ALSO NATURALLY ROLLS OVER WHEN DONE SO NO NEED TO CHECK 
		if(raddix_out_valid)begin
			butterfly_counter <= butterfly_counter + 1;
		end
	end
end

endmodule
