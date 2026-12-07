`default_nettype none
`ifdef SYNTHESIS
`define FPATH(X) `"X`"
`else
`define FPATH(X) `"../../data/X`"
`endif
module freq_to_note_converter(
    input wire clk,
    input wire rst,

    // freq from freq_enhancer [Q16.16]
    input wire [31:0] enhanced_freq,
    input wire in_valid,

    output logic [6:0] midi_note,
    output logic signed [15:0] cents_offset,
    output logic out_valid
    );

    localparam logic [6:0] LOWEST_NOTE_SUPPORTED = 52; // E3  
    localparam logic [6:0] HIGHEST_NOTE_SUPPORTED = 76; // E5

    // Q16.16
    localparam NUM_NOTES = 25;
    localparam NUM_NOTES_BITS = $clog2(NUM_NOTES);
    logic [NUM_NOTES_BITS-1:0] note_addr;
    logic [31:0] note_freq;

    xilinx_single_port_ram_read_first #(
        .RAM_WIDTH(32),
        .RAM_DEPTH(25),
        .RAM_PERFORMANCE("LOW_LATENCY"),
        .INIT_FILE(`FPATH(midi_freq_q16_16.mem))
    ) note_ferq_mem (
        .clka(clk),
        .rsta(rst),
        .ena(1'b1),
        .regcea(1'b1),
        .wea(1'b0),
        .addra(note_addr),
        .dina(32'b0),
        .douta(note_freq)
    );

    typedef enum logic [2:0] {
        IDLE,
        READ_FREQ,
        DIFF_FREQ,
        COMPARING_FREQ,
        CALCULATE_CENTS,
        SCALE_CENTS,
        START_DIVISION,
        WAIT_DIVISION
    } state_t;


    logic [NUM_NOTES_BITS-1:0] curr_note_index;
    logic [31:0] target_freq;
    logic [31:0] minimum_difference;
    logic [6:0] nearest_note;
    logic [31:0] nearest_note_freq;

    state_t freq_to_note_converter_state;

    assign note_addr = curr_note_index;

    // registered in DIFF_FREQ so the bram read, subtract and compare are not in one cycle
    logic [31:0] freq_difference;
    
    logic signed [32:0] freq_error;
    logic signed [47:0] cents_num;

    // assign freq_error = $signed({1'b0, target_freq}) - $signed({1'b0, nearest_note_freq});
    // assign cents_num = freq_error * 1731; // approx: 1731 * (f-f0)/f0

    logic [47:0] abs_cents_num, div_quotient;
    logic div_start, div_done, div_error, div_busy;

    // divsor works only with positive numbers
    assign abs_cents_num = cents_num[47] ? -cents_num : cents_num;
    
    // assign div_start = (freq_to_note_converter_state == CALCULATE_CENTS) && (nearest_note_freq != 0);
    assign div_start = !rst && (freq_to_note_converter_state == START_DIVISION);

    divider #(
        .WIDTH(48)
    ) cents_divider (
        .clk(clk),
        .rst(rst),
        .dividend(abs_cents_num),
        .divisor({16'b0, nearest_note_freq}),
        .data_in_valid(div_start),
        .quotient(div_quotient),
        .remainder(),
        .data_out_valid(div_done),
        .error(div_error),
        .busy(div_busy)
    );

    always_ff @(posedge clk)begin
        if (rst)begin
            midi_note <= 0;
            cents_offset <= 0;
            out_valid <= 0;
            
            
            nearest_note <= 0;
            minimum_difference <= 32'hFFFFFFFF;
            target_freq <= 0;
            curr_note_index <= 0;
            nearest_note_freq <= 0;

            freq_error <= '0;
            cents_num <= '0;
            freq_difference <= '0;


            freq_to_note_converter_state <= IDLE;
        end
        else begin
            out_valid <= 0;


            case (freq_to_note_converter_state)
                IDLE: begin
                    if (in_valid)begin
                        freq_to_note_converter_state <= READ_FREQ;

                        nearest_note <= LOWEST_NOTE_SUPPORTED;
                        minimum_difference <= 32'hFFFFFFFF;
                        curr_note_index <= 0;
                        nearest_note_freq <= 0;
                        target_freq <= enhanced_freq;

                    end
                end

                READ_FREQ: begin
                    freq_to_note_converter_state <= DIFF_FREQ;
                end

                DIFF_FREQ: begin
                    if (target_freq >= note_freq)
                        freq_difference <= target_freq - note_freq;
                    else
                        freq_difference <= note_freq - target_freq;
                    freq_to_note_converter_state <= COMPARING_FREQ;
                end

                COMPARING_FREQ: begin
                    if (freq_difference < minimum_difference)begin
                        minimum_difference <= freq_difference;
                        nearest_note <= LOWEST_NOTE_SUPPORTED + curr_note_index;
                        nearest_note_freq <= note_freq;
                    end

                    if (curr_note_index == NUM_NOTES - 1)begin
                        freq_to_note_converter_state <= CALCULATE_CENTS;
                    end
                    
                    else begin
                        curr_note_index <= curr_note_index + 1;
                        freq_to_note_converter_state <= READ_FREQ;
                    end
                end

                CALCULATE_CENTS: begin
                    if (nearest_note_freq != 32'd0) begin
                        freq_error <= $signed({1'b0, target_freq}) - $signed({1'b0, nearest_note_freq});
                        freq_to_note_converter_state <= SCALE_CENTS;
                    end else begin
                        freq_to_note_converter_state <= IDLE;
                    end
                end

                SCALE_CENTS: begin
                    cents_num <= freq_error * 48'sd1731;
                    freq_to_note_converter_state <= START_DIVISION;
                end

                START_DIVISION: begin
                    freq_to_note_converter_state <= WAIT_DIVISION;
                end

                WAIT_DIVISION: begin
                    if (div_done) begin

                        if (!div_error) begin
                            midi_note <= nearest_note;
                            // -ve cents -> restore the sign
                            if (cents_num[47]) begin
                                cents_offset <= -$signed(div_quotient[15:0]);
                            end
                            else begin
                                cents_offset <= $signed(div_quotient[15:0]);
                            end

                            out_valid <= 1;
                        end

                        freq_to_note_converter_state <= IDLE;
                    end


                end


                default: freq_to_note_converter_state <= IDLE;
            endcase
        end
    end
endmodule 

`default_nettype wire