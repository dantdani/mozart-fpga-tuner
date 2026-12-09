`default_nettype none

module top_level (
  input wire            clk_100mhz, //crystal reference clock
  input wire [15:0]     sw, //all 16 input slide switches
  input wire [3:0]      btn, //all four momentary button switches

  input wire            mic_sd, //i2s sd signal
  output logic          mic_sck, //i2s sck signal
  output logic          mic_ws, //i2s ws signal
  output logic          mic_sel, //i2s sel signal (0)

  output logic [15:0]   led, //16 green output LEDs (located right above switches)
  output logic [2:0]    rgb0, //rgb led
  output logic [2:0]    rgb1, //rgb led

  // output logic [2:0] hdmi_tx_p, //hdmi output signals (positives) (blue, green, red)
  // output logic [2:0] hdmi_tx_n, //hdmi output signals (negatives) (blue, green, red)
  // output logic hdmi_clk_p, hdmi_clk_n, //differential hdmi clock
  
  output wire [3:0]     ss0_an, ss1_an, //seven segment dec anode
  output wire [6:0]     ss0_c, ss1_c //seven segment dec cathode
);

  logic [1:0] rst_pipe = 2'b11;
  always_ff @(posedge clk_100mhz) begin
    rst_pipe <= {rst_pipe[0], btn[0]};
  end
  wire sys_rst = rst_pipe[1];
  
  assign rgb0 = 3'b000;
  assign rgb1 = 3'b000;
  assign mic_sel = 1'b0;

  // assign {hdmi_tx_p, hdmi_tx_n, hdmi_clk_p, hdmi_clk_n} = '0;

  logic signed [15:0]     audio_rd_data;
  logic                   audio_rd_valid;

  logic [11:0]            audio_wr_ptr;
  logic                   audio_buffer_full;

  logic                   audio_rd_en;
  logic [11:0]            audio_rd_addr;

  logic signed [15:0]     mic_pcm;
  logic                   mic_pcm_valid;

  assign audio_rd_en = sw[15];
  assign audio_rd_addr = sw[11:0];

  audio_frontend #(
    .CLK_FREQ_HZ(100_000_000),
    .SAMPLE_RATE_HZ(48_000),
    .MIC_CHANNEL(1'b0),
    .BUFFER_DEPTH(4096),
    .AGC_ENABLE(1'b0),
    .DC_REMOVE_ENABLE(1'b1)
  ) audio_frontend_inst (
    .clk(clk_100mhz),
    .rst_n(~sys_rst),

    .mic_sd(mic_sd),
    .mic_sck(mic_sck),
    .mic_ws(mic_ws),

    .rd_en(audio_rd_en),
    .rd_addr(audio_rd_addr),

    .rd_data(audio_rd_data),
    .rd_valid(audio_rd_valid),

    .wr_ptr(audio_wr_ptr),
    .buffer_full(audio_buffer_full),

    .pcm_debug(mic_pcm),
    .pcm_debug_valid(mic_pcm_valid)
  );

  localparam int WINDOW_SAMPLES = 4800; // 100 ms @ 48 kHz
  localparam int AMP_PER_LED = 2048;

  logic [12:0] sample_count;
  logic [15:0] window_peak;
  logic [15:0] display_peak;
  logic [15:0] abs_pcm;
  logic [15:0] next_peak;

  // Convert signed PCM16 to unsigned absolute magnitude
  assign abs_pcm = mic_pcm[15] ? (~mic_pcm + 16'd1) : mic_pcm;
  assign next_peak = (abs_pcm > window_peak) ? abs_pcm : window_peak;

  // Track peak PCM amplitude over 100 ms
  always_ff @(posedge clk_100mhz) begin
    if (sys_rst) begin
      sample_count <= '0;
      window_peak <= '0;
      display_peak <= '0;
    end
    else if (mic_pcm_valid) begin
      if (sample_count == WINDOW_SAMPLES - 1) begin
        sample_count <= '0;
        window_peak <= '0;

        // Fast response to loud sounds, gradual decay
        if (next_peak > (display_peak >> 1))
          display_peak <= next_peak;
        else
          display_peak <= display_peak >> 1;
      end 
      else begin
        sample_count <= sample_count + 1'b1;
        window_peak <= next_peak;
      end
    end
  end

  // Illuminate more LEDs as volume increases
  always_comb begin
    for (int i = 0; i < 16; i++) begin
      led[i] = (display_peak >= ((i + 1) * AMP_PER_LED));
    end
  end

  // collect one mic pair, fetch its Hann coefficients, then feed fft_impl.
  typedef enum logic [2:0] {
    START_FRAME, LOAD_PAIR, REQUEST_HANN, WAIT_HANN,
    WAIT_SPECTRUM, WAIT_PITCH
  } frame_state_t;

  frame_state_t frame_state;
  logic [10:0] pair_index;
  logic have_first;
  logic signed [15:0] pair_a, pair_b;

  wire fft_frame_start = !sys_rst && (frame_state == START_FRAME);
  wire hann_read_en = !sys_rst && (frame_state == REQUEST_HANN);
  wire [15:0] coeff_a, coeff_b;
  wire coeff_valid;

  // Hold pair_a / pair_b until the corresponding coefficients return.
  wire pair_valid =
      !sys_rst && (frame_state == WAIT_HANN) && coeff_valid;

  wire spectrum_ready, pitch_frame_done;
  wire pitch_frame_start =
      !sys_rst && (frame_state == WAIT_SPECTRUM) && spectrum_ready;

  always_ff @(posedge clk_100mhz) begin
    if (sys_rst) begin
      frame_state <= START_FRAME;
      pair_index <= '0;
      have_first <= 1'b0;
      pair_a <= '0;
      pair_b <= '0;
    end else begin
      case (frame_state)
        START_FRAME: begin
          pair_index <= '0;
          have_first <= mic_pcm_valid;
          if (mic_pcm_valid)
            pair_a <= mic_pcm;
          frame_state <= LOAD_PAIR;
        end

        LOAD_PAIR: if (mic_pcm_valid) begin
          if (!have_first) begin
            pair_a <= mic_pcm;
            have_first <= 1'b1;
          end else begin
            pair_b <= mic_pcm;
            have_first <= 1'b0;
            frame_state <= REQUEST_HANN;
          end
        end

        REQUEST_HANN: frame_state <= WAIT_HANN;

        WAIT_HANN: if (pair_valid) begin
          if (pair_index == 11'd2047) begin
            frame_state <= WAIT_SPECTRUM;
          end else begin
            pair_index <= pair_index + 11'd1;
            frame_state <= LOAD_PAIR;
          end
        end

        WAIT_SPECTRUM: if (spectrum_ready)
          frame_state <= WAIT_PITCH;

        WAIT_PITCH: if (pitch_frame_done)
          frame_state <= START_FRAME;

        default: frame_state <= START_FRAME;
      endcase
    end
  end

  window_coefficients_bram hann_bram (
    .clk(clk_100mhz),
    .rst(sys_rst),
    .coeff_addr_a({pair_index, 1'b0}),
    .coeff_addr_b({pair_index, 1'b1}),
    .read_en(hann_read_en),
    .coeff_out_a(coeff_a),
    .coeff_out_b(coeff_b),
    .coeff_valid(coeff_valid)
  );

  wire spectrum_read_en, spectrum_read_valid;
  wire [11:0] spectrum_read_addr;
  wire [31:0] spectrum_power;
  wire [31:0] spectrum_max_power;

  fft_impl #(.FFT_POINTS(4096)) fft_inst (
    .clk(clk_100mhz),
    .rst(sys_rst),
    .start(1'b1),  // fft_impl gates this with its internal frame_ready
    .busy(),
    .done(),
    .fft_stage(),

    .sample_in_a(pair_a),
    .sample_in_b(pair_b),
    .coeff_in_a(coeff_a),
    .coeff_in_b(coeff_b),
    .frame_start(fft_frame_start),
    .sample_valid(pair_valid),
    .coeff_valid(pair_valid),
    .read_en(pair_valid),

    .spectrum_read_en(spectrum_read_en),
    .spectrum_read_addr(spectrum_read_addr),
    .spectrum_power_out(spectrum_power),
    .spectrum_read_valid(spectrum_read_valid),
    .spectrum_ready(spectrum_ready),
    .spectrum_max_power(spectrum_max_power)
  );

  
  logic             out_valid;
  logic             read_en;
  logic [11:0]      read_addr;
  logic [11:0]      fundamental_bin_index;
  logic [31:0]      fundamental_strength;
  logic [15:0]      confidence_out;

  fundamental_freq_detector ffd_inst (
    .clk(clk_100mhz),
    .rst(sys_rst),
    .spectrum_power(spectrum_power),
    .spectrum_bin_index(12'd0),
    .spectrum_valid(spectrum_read_valid && !neighbor_owns_read),
    .frame_start(pitch_frame_start),
    .spectrum_ready(spectrum_ready),
    .spectrum_max_power(spectrum_max_power),
    
    .read_addr(read_addr),
    .read_en(read_en),
    .fundamental_bin_index(fundamental_bin_index),
    .fundamental_strength(fundamental_strength),
    .out_valid(out_valid),
    .confidence_out(confidence_out)
    );

  logic [31:0] enhanced_freq;
  logic enhanced_freq_valid;

  typedef enum logic [2:0] {
    NB_IDLE, NB_REQ, NB_WAIT, NB_SEND, NB_ENHANCE, NB_SKIP
  } neighbor_state_t;

  neighbor_state_t neighbor_state;
  logic [11:0] peak_bin_q, neighbor_addr;
  logic [1:0] neighbor_sel;
  logic [31:0] left_power_q, center_power_q, right_power_q;

  wire neighbor_owns_read =
      (neighbor_state == NB_REQ) || (neighbor_state == NB_WAIT);
  wire neighbors_ready = (neighbor_state == NB_SEND);

  assign spectrum_read_en =
      neighbor_owns_read ? (neighbor_state == NB_REQ) : read_en;
  assign spectrum_read_addr =
      neighbor_owns_read ? neighbor_addr : read_addr;

  assign pitch_frame_done = (neighbor_state == NB_SKIP) ||
      ((neighbor_state == NB_ENHANCE) && enhanced_freq_valid);

  always_ff @(posedge clk_100mhz) begin
    if (sys_rst) begin
      neighbor_state <= NB_IDLE;
      peak_bin_q     <= '0;
      neighbor_addr  <= '0;
      neighbor_sel   <= '0;
      left_power_q   <= '0;
      center_power_q <= '0;
      right_power_q  <= '0;
    end else begin
      case (neighbor_state)
        NB_IDLE: if (out_valid) begin
          if (fundamental_bin_index == 12'd0) begin
            neighbor_state <= NB_SKIP;
          end else begin
            peak_bin_q     <= fundamental_bin_index;
            neighbor_addr  <= fundamental_bin_index - 12'd1;
            neighbor_sel   <= '0;
            neighbor_state <= NB_REQ;
          end
        end

        NB_REQ: neighbor_state <= NB_WAIT;

        NB_WAIT: if (spectrum_read_valid) begin
          case (neighbor_sel)
            2'd0: left_power_q   <= spectrum_power;
            2'd1: center_power_q <= spectrum_power;
            2'd2: right_power_q  <= spectrum_power;
            default: ;
          endcase

          if (neighbor_sel == 2'd2) begin
            neighbor_state <= NB_SEND;
          end else begin
            neighbor_sel   <= neighbor_sel + 1'b1;
            neighbor_addr  <= neighbor_addr + 12'd1;
            neighbor_state <= NB_REQ;
          end
        end

        NB_SEND:    neighbor_state <= NB_ENHANCE;
        NB_ENHANCE: if (enhanced_freq_valid) neighbor_state <= NB_IDLE;
        NB_SKIP:    neighbor_state <= NB_IDLE;
        default:    neighbor_state <= NB_IDLE;
      endcase
    end
  end

  freq_enhancer freq_inst (
    .clk(clk_100mhz),
    .rst(sys_rst),

    .fundamental_bin_index(peak_bin_q),
    .left_bin_strength(left_power_q),
    .center_bin_strength(center_power_q),
    .right_bin_strength(right_power_q),
    .in_valid(neighbors_ready),

    .enhanced_freq(enhanced_freq),
    .out_valid(enhanced_freq_valid)
  );

  wire [6:0] stable_note_number;
  wire signed [15:0] stable_cents_offset;
  wire stable_note_valid;

  freq_to_note_converter freq_to_note_inst (
    .clk(clk_100mhz),
    .rst(sys_rst),

    .enhanced_freq(enhanced_freq),
    .in_valid(enhanced_freq_valid),

    .midi_note(stable_note_number),
    .cents_offset(stable_cents_offset),
    .out_valid(stable_note_valid)
  );

  wire [6:0] final_stable_note_number;
  wire signed [15:0] final_stable_cents_offset;
  wire final_stable_note_valid;

   note_smoother smoother_inst (
    .clk(clk_100mhz),
    .rst(sys_rst),

    .detected_note_number(stable_note_number),
    .detected_cents_off(stable_cents_offset),
    .note_valid(stable_note_valid),
    .detection_confidence(confidence_out),

    .stable_note_number(final_stable_note_number),
    .stable_cents_offset(final_stable_cents_offset),
    .stable_note_valid(final_stable_note_valid)
  );

  // BTN1 starts a take, SW4 arms/stops it, and SW[3:0] selects MIDI 60–75.
  // SW14 enables a fake G#4 at +12 cents. Target A4 then gives -088.
  logic [6:0] ctrl_meta, ctrl_sync;
  logic start_q, arm_q, taking, frozen;

  wire arm = ctrl_sync[4];
  wire fake = ctrl_sync[5];
  wire start_edge = ctrl_sync[6] && !start_q;
  wire [6:0] selected_target = 7'd60 + {3'd0, ctrl_sync[3:0]};

  wire [6:0] pitch_midi = fake ? 7'd68 : final_stable_note_number;
  wire signed [15:0] pitch_cents = fake ? 16'sd12 : final_stable_cents_offset;
  wire pitch_valid = fake || final_stable_note_valid;

  localparam int AGE_W = 26;
  localparam logic [AGE_W-1:0] NOTE_TIMEOUT = 26'd50_000_000;
  logic [AGE_W-1:0] note_age;

  logic [6:0] last_midi, take_midi, take_target;
  logic signed [15:0] last_cents, take_cents;
  logic take_valid;

  always_ff @(posedge clk_100mhz) begin
    if (sys_rst) begin
      ctrl_meta <= '0;
      ctrl_sync <= '0;
      start_q <= 1'b0;
      arm_q <= 1'b0;
      taking <= 1'b0;
      frozen <= 1'b0;
      last_midi <= '0;
      last_cents <= '0;
      take_midi <= '0;
      take_cents <= '0;
      take_target <= 7'd60;
      take_valid <= 1'b0;
      note_age <= NOTE_TIMEOUT;
    end else begin
      ctrl_meta <= {btn[1], sw[14], sw[4:0]};
      ctrl_sync <= ctrl_meta;
      start_q <= ctrl_sync[6];
      arm_q <= arm;

      if (pitch_valid) begin
        last_midi <= pitch_midi;
        last_cents <= pitch_cents;
        note_age <= '0;
      end else if (note_age != NOTE_TIMEOUT) begin
        note_age <= note_age + 1'b1;
      end

      // Save the last valid pitch of the take, not the PCM samples.
      if (taking) begin
        if (!arm) begin
          taking <= 1'b0;
          frozen <= 1'b1;
        end else if (pitch_valid) begin
          take_midi <= pitch_midi;
          take_cents <= pitch_cents;
          take_valid <= 1'b1;
        end
      end else if (arm && start_edge) begin
        taking <= 1'b1;
        frozen <= 1'b0;
        take_target <= selected_target;
        take_valid <= pitch_valid;
        if (pitch_valid) begin
          take_midi <= pitch_midi;
          take_cents <= pitch_cents;
        end
      end else if (arm && !arm_q) begin
        frozen <= 1'b0;
      end
    end
  end

  wire [6:0] show_target = (taking || frozen) ? take_target : selected_target;
  wire [6:0] show_midi = frozen ? take_midi : last_midi;
  wire signed [15:0] show_cents = frozen ? take_cents : last_cents;
  wire show_valid = frozen ? take_valid : (note_age != NOTE_TIMEOUT);

  // Convert cents relative to the detected note into cents relative to target.
  wire signed [17:0] midi_delta = $signed({11'd0, show_midi}) - $signed({11'd0, show_target});
  wire signed [17:0] target_cents = midi_delta * 18'sd100 + $signed({{2{show_cents[15]}}, show_cents});

  mozart_board_digits sevenseg (
    .clk(clk_100mhz),
    .rst(sys_rst),
    .note_valid(show_valid),
    .midi(show_midi),
    .target(show_target),
    .cents(target_cents),
    .ss0_an(ss0_an),
    .ss1_an(ss1_an),
    .ss0_c(ss0_c),
    .ss1_c(ss1_c)
  );
endmodule

`default_nettype wire
