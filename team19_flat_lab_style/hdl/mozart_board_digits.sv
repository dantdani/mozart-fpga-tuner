module mozart_board_digits (
  input wire clk, rst, note_valid,
  input wire [6:0] midi, target,
  input wire signed [17:0] cents,
  output wire [3:0] ss0_an, ss1_an,
  output wire [6:0] ss0_c, ss1_c
);
  localparam logic [6:0] SEG_DASH  = 7'b0111111;
  localparam logic [6:0] SEG_BLANK = 7'b1111111;
  localparam logic [3:0] DASH = 4'd10, BLANK = 4'd11;

  logic [25:0] scan;
  wire [1:0] digit = scan[15:14];

  // Left bank, from left to right:
  // measured letter | measured octave | target letter | target octave
  wire [6:0] selected_midi = digit[1] ? midi : target;
  wire selected_valid = !digit[1] || note_valid;
  wire [3:0] pitch_class = 4'(selected_midi % 7'd12);
  wire [3:0] octave = 4'(selected_midi / 7'd12) - 4'd1;

  wire sharp = (pitch_class == 4'd1) ||
               (pitch_class == 4'd3) ||
               (pitch_class == 4'd6) ||
               (pitch_class == 4'd8) ||
               (pitch_class == 4'd10);

  wire [17:0] abs_cents = $unsigned((cents < 0) ? -cents : cents);
  wire bad_error = !note_valid || (abs_cents > 18'd999);
  wire [9:0] mag = abs_cents[9:0];

  logic [3:0] right_digit;
  wire [6:0] octave_segments, right_segments;

  always_ff @(posedge clk) begin
    if (rst) scan <= '0;
    else     scan <= scan + 26'd1;
  end

  // Active-low segments in {g,f,e,d,c,b,a} order.
  function automatic logic [6:0] note_segments(input logic [3:0] pc);
    case (pc)
      4'd0, 4'd1:   note_segments = 7'b1000110; // C
      4'd2, 4'd3:   note_segments = 7'b0100001; // d
      4'd4:         note_segments = 7'b0000110; // E
      4'd5, 4'd6:   note_segments = 7'b0001110; // F
      4'd7, 4'd8:   note_segments = 7'b0000010; // G
      4'd9, 4'd10:  note_segments = 7'b0001000; // A
      4'd11:        note_segments = 7'b0000011; // b
      default:      note_segments = SEG_BLANK;
    endcase
  endfunction

  always_comb begin
    case (digit)
      2'd0:    right_digit = 4'(mag % 10'd10);
      2'd1:    right_digit = 4'((mag / 10'd10) % 10'd10);
      2'd2:    right_digit = 4'(mag / 10'd100);
      default: right_digit = (cents < 0) ? DASH : BLANK;
    endcase
    if (bad_error) right_digit = DASH;
  end

  // Reuse the numeric decoder from seven_segment_controller.sv.
  bto7s octave_decoder (.x(octave),      .s(octave_segments));
  bto7s cents_decoder  (.x(right_digit), .s(right_segments));

  assign ss0_an = (rst || scan[13:0] < 14'd4) ? 4'hf : ~(4'b1 << digit);
  assign ss1_an = ss0_an;

  assign ss0_c = !selected_valid ? SEG_DASH : digit[0] ? ((sharp && scan[25]) ? SEG_BLANK : note_segments(pitch_class)) : 
  (selected_midi < 7'd12) ? SEG_DASH : ~octave_segments;

  assign ss1_c = (right_digit == DASH)  ? SEG_DASH : (right_digit == BLANK) ? SEG_BLANK : ~right_segments;
endmodule