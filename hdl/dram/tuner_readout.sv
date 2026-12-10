`timescale 1ns / 1ps
`default_nettype none

// render text from frame-latched pitch measurements
module tuner_readout (
    input  wire               pixel_clk, pixel_rst,
    input  wire [10:0]        x,
    input  wire [9:0]         y,
    input  wire [6:0]         target_midi, detected_midi,
    input  wire signed [17:0] target_cents,
    input  wire               pitch_valid,
    output logic              hit,
    output logic [23:0]       rgb
);
    localparam logic [23:0] WHITE=24'hF0F4F8, AMBER=24'hFFBA38, MINT=24'h7BF3BD, MUTED=24'hA5B0BF;
    localparam logic [23:0] TEXT_BG=24'h080c10;
    function automatic logic [23:0] midi_note(input logic [6:0] midi);
        logic [7:0] ch, sharp, oct;
        logic [3:0] pc;
        pc = 4'(midi % 7'd12);
        case (pc)
            0,1: ch = "C";
            2,3: ch = "D";
              4: ch = "E";
            5,6: ch = "F";
            7,8: ch = "G";
            9,10: ch = "A";
            default: ch = "B";
        endcase
        sharp = (pc==1 || pc==3 || pc==6 || pc==8 || pc==10) ? "#" : " ";
        oct = 8'h30 + 8'(midi / 7'd12) - 8'd1;
        midi_note = {oct, sharp, ch};  // first character in the low byte
    endfunction

    logic [20:0] freq_rom [0:127];
    logic [16:0] ratio_rom [0:200];

    initial begin
        $readmemh("midi_freq.mem", freq_rom);
        $readmemh("cent_ratio.mem", ratio_rom);
    end

    // keep the pitch fields together as the frequency moves through the pipeline
    localparam int BCD_STAGES = 7;
    localparam int LAST_STAGE = 5 + BCD_STAGES;
    logic [6:0] midi_pipe [0:LAST_STAGE];
    logic signed [17:0] cents_pipe [0:LAST_STAGE];
    logic valid_pipe [0:LAST_STAGE];
    logic hz_valid_pipe [2:LAST_STAGE];

    logic signed [7:0] midi_delta;
    logic [6:0] detected_midi_q;
    logic signed [19:0] local_cents;
    logic [6:0] detected_midi_local;
    logic [20:0] base_freq;
    logic [16:0] ratio;
    logic [37:0] product;
    logic [20:0] centi_hz, mag_cents;
    wire [7:0] ratio_index = 8'(local_cents + 20'sd100);
    wire local_valid = local_cents >= -20'sd100 && local_cents <= 20'sd100;

    always_ff @(posedge pixel_clk) begin
        if (pixel_rst) begin
            for (int i=0; i<=LAST_STAGE; i=i+1) begin
                midi_pipe[i] <= 7'd60;
                cents_pipe[i] <= '0;
                valid_pipe[i] <= 1'b0;
            end
            for (int i=2; i<=LAST_STAGE; i=i+1)
                hz_valid_pipe[i] <= 1'b0;
        end else begin
            midi_pipe[0] <= target_midi;
            cents_pipe[0] <= target_cents;
            valid_pipe[0] <= pitch_valid;
            for (int i=1; i<=LAST_STAGE; i=i+1) begin
                midi_pipe[i] <= midi_pipe[i-1];
                cents_pipe[i] <= cents_pipe[i-1];
                valid_pipe[i] <= valid_pipe[i-1];
            end
            hz_valid_pipe[2] <= valid_pipe[1] && local_valid;
            for (int i=3; i<=LAST_STAGE; i=i+1)
                hz_valid_pipe[i] <= hz_valid_pipe[i-1];
        end
    end

    always_ff @(posedge pixel_clk) begin
        // stage 0: difference between detected and target notes
        midi_delta <= $signed({1'b0, detected_midi}) - $signed({1'b0, target_midi});
        detected_midi_q <= detected_midi;

        // stage 1: cents relative to the detected note
        local_cents <= $signed(cents_pipe[0]) - midi_delta * 20'sd100;
        detected_midi_local <= detected_midi_q;

        // stage 2: read the frequency and ratio tables
        base_freq <= freq_rom[detected_midi_local];
        ratio <= local_valid ? ratio_rom[ratio_index] : 17'd65536;

        // stage 3: multiply by the q16 ratio
        product <= base_freq * ratio;

        // stage 4: round to centihertz
        centi_hz <= 21'((product + 38'd32768) >> 16);
        mag_cents <= cents_pipe[3][17] ? 21'($unsigned(-cents_pipe[3])) : {3'd0, cents_pipe[3]};
    end

    // double dabble, three input bits per clock
    function automatic logic [27:0] bcd_step(
        input logic [27:0] digits,
        input logic [2:0] bits_in
    );
        logic [27:0] result;
        result = digits;
        for (int i=2; i>=0; i=i-1) begin
            for (int j=0; j<7; j=j+1) begin
                if (result[j*4 +: 4] >= 4'd5) begin
                    result[j*4 +: 4] = result[j*4 +: 4] + 4'd3;
                end
            end
            result = {result[26:0], bits_in[i]};
        end
        return result;
    endfunction

    logic [27:0] cents_digits [0:BCD_STAGES];
    logic [27:0] hz_digits [0:BCD_STAGES];
    logic [20:0] cents_bits [0:BCD_STAGES];
    logic [20:0] hz_bits [0:BCD_STAGES];

    always_ff @(posedge pixel_clk) begin
        cents_digits[0] <= '0;
        hz_digits[0] <= '0;
        cents_bits[0] <= mag_cents;
        hz_bits[0] <= centi_hz;
        for (int i=1; i<=BCD_STAGES; i=i+1) begin
            cents_digits[i] <= bcd_step(cents_digits[i-1], cents_bits[i-1][20:18]);
            hz_digits[i] <= bcd_step(hz_digits[i-1], hz_bits[i-1][20:18]);
            cents_bits[i] <= cents_bits[i-1] << 3;
            hz_bits[i] <= hz_bits[i-1] << 3;
        end
    end

    wire [27:0] cents_bcd = cents_digits[BCD_STAGES];
    wire [27:0] hz_bcd = hz_digits[BCD_STAGES];
    wire [23:0] note_letters = midi_note(midi_pipe[LAST_STAGE]);
    wire signed [17:0] display_cents = cents_pipe[LAST_STAGE];
    wire display_valid = valid_pipe[LAST_STAGE];
    wire hz_available = hz_valid_pipe[LAST_STAGE];
    typedef enum logic [1:0] {NO_PITCH, FLAT, IN_TUNE, SHARP} pitch_state_t;
    pitch_state_t status_next, status_q;

    // pack characters with the first character in the low byte
    logic [191:0] reading_next, reading_q;
    logic [23:0] target_next, target_q;
    logic [4:0] reading_len_next, reading_len_q;
    logic [4:0] cents_len_next, cents_len_q;
    logic [1:0] target_len_next, target_len_q;
    logic [4:0] char_count;
    logic digit_written;

    always_comb begin
        target_next = note_letters;
        target_len_next = 2'd3;
        if (note_letters[15:8] == " ") begin
            target_next = {8'h20, note_letters[23:16], note_letters[7:0]};
            target_len_next = 2'd2;
        end

        if (!display_valid) status_next = NO_PITCH;
        else if (display_cents < -18'sd3) status_next = FLAT;
        else if (display_cents > 18'sd3) status_next = SHARP;
        else status_next = IN_TUNE;

        reading_next = '0;
        char_count = 0;
        digit_written = 1'b0;
        if (display_valid) begin
            if (display_cents != 0) begin
                reading_next[0 +: 8] = display_cents[17] ? "-" : "+";
                char_count = 1;
            end
            for (int j=5; j>=0; j=j-1) begin
                if (digit_written || cents_bcd[j*4 +: 4] != 0 || j == 0) begin
                    reading_next[char_count*8 +: 8] = 8'h30 + {4'd0,cents_bcd[j*4 +: 4]};
                    char_count = char_count + 1;
                    digit_written = 1'b1;
                end
            end
            reading_next[char_count*8 +: 8] = 8'ha2;
            char_count = char_count + 1;
        end else begin
            reading_next[0 +: 24] = {8'ha2, "-", "-"};
            char_count = 3;
        end
        cents_len_next = 5'(char_count);
        reading_next[char_count*8 +: 24] = {" ",8'hb7," "};
        char_count = char_count + 3;
        digit_written = 1'b0;
        if (hz_available) begin
            for (int j=6; j>=0; j=j-1) begin
                if (j==1) begin
                    reading_next[char_count*8 +: 8] = ".";
                    char_count = char_count + 1;
                end
                if (digit_written || hz_bcd[j*4 +: 4] != 0 || j <= 2) begin
                    reading_next[char_count*8 +: 8] = 8'h30 + {4'd0,hz_bcd[j*4 +: 4]};
                    char_count = char_count + 1;
                    digit_written = 1'b1;
                end
            end
        end else begin
            reading_next[char_count*8 +: 16] = {"-","-"};
            char_count = char_count + 2;
        end
        reading_next[char_count*8 +: 24] = {"Z","H"," "};
        reading_len_next = 5'(char_count+3);
    end

    always_ff @(posedge pixel_clk) begin
        if (pixel_rst) begin
            target_q <= {8'h20,"4","C"};
            target_len_q <= 2'd2;
            reading_q <= '0;
            reading_len_q <= '0;
            cents_len_q <= '0;
            status_q <= NO_PITCH;
        end else begin
            target_q <= target_next;
            target_len_q <= target_len_next;
            reading_q <= reading_next;
            reading_len_q <= reading_len_next;
            cents_len_q <= cents_len_next;
            status_q <= status_next;
        end
    end

    logic [7:0] font_map [0:1023];
    logic [91:0] font_rom [0:4095];

    initial begin
        $readmemh("font_map.mem", font_map);
        $readmemh("font.mem", font_rom);
    end

    logic [71:0] status_text;
    logic [3:0] status_len;
    logic [10:0] start_x;
    logic signed [11:0] off_x;
    logic [4:0] char_index;
    logic [5:0] glyph_x, glyph_y;
    logic [7:0] note_width;
    logic [7:0] character;
    logic [1:0] font_bank, coverage;
    logic [23:0] ink;
    logic [91:0] row_bits;
    logic [11:0] font_addr;
    logic [5:0] glyph_x_q, glyph_x_qq;
    logic [23:0] ink_q, ink_qq;

    function automatic logic [7:0] blend_channel(
        input logic [7:0] fg, bg,
        input logic [1:0] cov
    );
        case (cov)
            2'd1: blend_channel = 8'(({2'b0,fg} + 10'd3*{2'b0,bg}) >> 2);
            2'd2: blend_channel = 8'((10'd3*{2'b0,fg} + {2'b0,bg}) >> 2);
            2'd3: blend_channel = fg;
            default: blend_channel = bg;
        endcase
    endfunction

    always_comb begin
        case (status_q)
            FLAT: begin
                status_text = {24'd0,"T","A","L","F"," ",8'h18};
                status_len = 6;
            end
            SHARP: begin
                status_text = {16'd0,"P","R","A","H","S"," ",8'h19};
                status_len = 7;
            end
            IN_TUNE: begin
                status_text = {16'd0,"E","N","U","T"," ","N","I"};
                status_len = 7;
            end
            default: begin
                status_text = {"L","A","N","G","I","S"," ","O","N"};
                status_len = 9;
            end
        endcase

        character = 8'h20;
        font_bank = 2'd0;
        ink = WHITE;
        
        note_width = (target_len_q == 3) ? 128 : 96;
        start_x = 11'd640 - (note_width >> 1);
        off_x = $signed({1'b0, x}) - $signed({1'b0, start_x});

        char_index = 0;
        glyph_x = 0;
        glyph_y = 0;

        if (y >= 437 && y < 485 &&
            off_x >= 0 && off_x < 64) begin

            character = target_q[7:0];
            glyph_x = off_x[5:0];
            glyph_y = 6'(y - 437);

        end else if (y >= 455 && y < 484 &&
                    off_x >= 64 &&
                    off_x < $signed({1'b0, note_width})) begin

            char_index = (off_x < 96) ? 5'd1 : 5'd2;
            character = target_q[char_index*8 +: 8];

            if (char_index == target_len_q - 1)
                ink = MUTED;

            font_bank = 2'd1;
            glyph_x = {1'b0, off_x[4:0]};
            glyph_y = 6'(y - 455);

        end else if (y >= 495 && y < 520) begin

            start_x = 11'd640 - ({6'd0, reading_len_q} << 3);
            off_x = $signed({1'b0, x}) - $signed({1'b0, start_x});

            char_index = off_x[8:4];

            if (off_x >= 0 && off_x < 384 &&
                char_index < reading_len_q)
                character = reading_q[char_index*8 +: 8];

            font_bank = 2'd2;
            glyph_x = {2'b0, off_x[3:0]};
            glyph_y = 6'(y - 495);

            ink = (status_q != NO_PITCH && char_index < cents_len_q)
                ? ((status_q == IN_TUNE) ? MINT : AMBER)
                : MUTED;

        end else if (y >= 532 && y < 555) begin

            start_x = 11'd640 - ({7'd0, status_len} << 3);
            off_x = $signed({1'b0, x}) - $signed({1'b0, start_x});

            char_index = off_x[8:4];

            if (off_x >= 0 && off_x < 144 &&
                char_index < status_len)
                character = status_text[char_index*8 +: 8];

            font_bank = 2'd3;
            glyph_x = {2'b0, off_x[3:0]};
            glyph_y = 6'(y - 532);

            ink = (status_q == IN_TUNE) ? MINT :
                (status_q == NO_PITCH) ? MUTED : AMBER;
        end

            end

    // register the font address and pixel information
    always_ff @(posedge pixel_clk) begin
        if (pixel_rst) begin
            font_addr <= '0;
            glyph_x_q <= '0;
            ink_q <= '0;
        end else begin
            font_addr <= {font_map[{font_bank, character}][5:0], glyph_y};
            glyph_x_q <= glyph_x;
            ink_q <= ink;
        end
    end

    // synchronous font rom read
    always_ff @(posedge pixel_clk) begin
        row_bits <= font_rom[font_addr];
        glyph_x_qq <= glyph_x_q;
        ink_qq <= ink_q;
    end

    // select the pixel coverage and blend the color
    always_comb begin
        coverage = 2'b00;

        if (glyph_x_qq < 46)
            coverage = row_bits[2*glyph_x_qq +: 2];

        hit = !pixel_rst && (coverage != 0);

        rgb = {
            blend_channel(ink_qq[23:16], TEXT_BG[23:16], coverage),
            blend_channel(ink_qq[15:8], TEXT_BG[15:8], coverage),
            blend_channel(ink_qq[7:0], TEXT_BG[7:0], coverage)
        };
    end

endmodule

`default_nettype wire