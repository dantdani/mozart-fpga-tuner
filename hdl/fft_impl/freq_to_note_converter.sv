`default_nettype none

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

    typedef enum logic [1:0] {
        IDLE,
        READ_FREQ,
        COMPARING_FREQ,
        CALCULATE_CENTS
    } state_t;


    logic [NUM_NOTES_BITS-1:0] curr_note_index;
    logic [31:0] target_freq;
    logic [31:0] minimum_difference;
    logic [6:0] nearest_note;
    logic [31:0] nearest_note_freq;

    state_t freq_to_note_converter_state;

    assign note_addr = curr_note_index;

    logic [31:0] freq_difference;
    always_comb begin
        if (target_freq >= note_freq)begin
            freq_difference = target_freq - note_freq;
        end
        else begin
            freq_difference = note_freq - target_freq;
        end
    end
    
    logic signed [32:0] freq_error;
    logic signed [47:0] cents_num;

    assign freq_error = $signed({1'b0, target_freq}) - $signed({1'b0, nearest_note_freq});
    assign cents_num = freq_error * 1731; // approx: 1731 * (f-f0)/f0

    always_ff @(posedge clk)begin
        if (rst)begin
            midi_note <= 0;
            cents_offset <= 0;
            out_valid <= 0;
            
            
            nearest_note <= 0;
            minimum_difference <= 32'hFFFFFFFF;
            target_freq <= 0;
            curr_note_index <= 0;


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
                    midi_note <= nearest_note;

                    if (nearest_note_freq != 0)begin
                        // divsion might be an issue?
                        cents_offset <= cents_num / $signed({1'b0, nearest_note_freq});
                    end
                    else begin
                        cents_offset <= 0;
                    end 
                    out_valid <= 1;
                    freq_to_note_converter_state <= IDLE;

                end

                default: freq_to_note_converter_state <= IDLE;
            endcase
        end
    end
endmodule 

`default_nettype wire
