`default_nettype none

module tuner_video_pipeline (
    input wire pixel_clk, pixel_rst,
    input wire audio_clk, audio_rst,

    input wire [10:0] h_count,
    input wire [9:0] v_count,
    input wire new_frame,
    input wire raw_h_sync, raw_v_sync, raw_active_draw,
    input wire [23:0] bg_rgb,
    input wire [4:0] mic_level,

    input wire [6:0] target_midi,
    input wire [6:0] detected_midi,
    input wire signed [17:0] target_cents,
    input wire pitch_valid,

    output logic [7:0] pixel_red, pixel_green, pixel_blue,
    output logic h_sync, v_sync, active_draw
);

    // Cross these fields together so the note and signed error cannot disagree.
    localparam int PITCH_W = 33;
    localparam logic [PITCH_W-1:0] RESET_PITCH =
        {1'b0, 7'd60, 7'd0, 18'sd0};

    logic [PITCH_W-1:0] src_packet;

    // break the timing path between pitch arithmetic and mailbox change detection
    always_ff @(posedge audio_clk) begin
        if (audio_rst)
            src_packet <= RESET_PITCH;
        else
            src_packet <= {
                pitch_valid, target_midi, detected_midi, target_cents
            };
    end

    logic [PITCH_W-1:0] last_sent;
    logic sent_once;
    wire send_update = !sent_once || (src_packet != last_sent);

    always_ff @(posedge audio_clk) begin
        if (audio_rst) begin
            sent_once <= 1'b0;
            last_sent <= RESET_PITCH;
        end else if (send_update) begin
            sent_once <= 1'b1;
            last_sent <= src_packet;
        end
    end

    wire pitch_received;
    wire [PITCH_W-1:0] rx_packet;

    cdc_handshake #(.WIDTH(PITCH_W)) pitch_cross (
        .src_clk(audio_clk),
        .src_rst(audio_rst),
        .src_valid(send_update),
        .src_data(src_packet),
        .dst_clk(pixel_clk),
        .dst_rst(pixel_rst),
        .dst_valid(pitch_received),
        .dst_data(rx_packet)
    );

    logic [4:0] last_mic_level;
    logic mic_sent_once;
    wire mic_update = !mic_sent_once || (mic_level != last_mic_level);

    always_ff @(posedge audio_clk) begin
        if (audio_rst) begin
            last_mic_level <= '0;
            mic_sent_once  <= 1'b0;
        end else if (mic_update) begin
            last_mic_level <= mic_level;
            mic_sent_once  <= 1'b1;
        end
    end

    wire mic_received;
    wire [4:0] mic_rx_level;

    cdc_handshake #(.WIDTH(5)) mic_cross (
        .src_clk   (audio_clk),
        .src_rst   (audio_rst),
        .src_valid (mic_update),
        .src_data  (mic_level),
        .dst_clk   (pixel_clk),
        .dst_rst   (pixel_rst),
        .dst_valid (mic_received),
        .dst_data  (mic_rx_level)
    );

    logic [4:0] latest_mic_level, frame_mic_level;

    always_ff @(posedge pixel_clk) begin
        if (pixel_rst) begin
            latest_mic_level <= '0;
            frame_mic_level  <= '0;
        end else begin
            if (mic_received)
                latest_mic_level <= mic_rx_level;

            if (new_frame)
                frame_mic_level <= mic_received ? mic_rx_level : latest_mic_level;
        end
    end

    // Latest pitch received from the mailbox.
    logic [PITCH_W-1:0] pending_packet;
    logic pending_valid;

    // The exact packet that launched the current CORDIC operation.
    logic [PITCH_W-1:0] inflight_packet;
    logic cdx_busy;

    // Completed state, then the state visible for one whole video frame.
    logic [PITCH_W-1:0] ready_packet, frame_packet;
    logic signed [31:0] ready_sin, ready_cos;
    logic signed [31:0] frame_sin, frame_cos;

    wire signed [17:0] pending_cents = $signed(pending_packet[17:0]);
    wire signed [17:0] clamped_cents =
        (pending_cents < -18'sd100) ? -18'sd100 :
        (pending_cents >  18'sd100) ?  18'sd100 : pending_cents;

    // Convert cents to Q16.16 degrees.
    // +/-100 cents maps to +/-70 degrees.
    localparam logic signed [31:0] ANGLE_PER_CENT = 32'sd45875;

    wire signed [31:0] cordic_angle =
        $signed(clamped_cents) * ANGLE_PER_CENT;

    wire cordic_core_busy;
    wire consume_pending = pending_valid && !cdx_busy && !cordic_core_busy;
    wire cdx_start = !pixel_rst && consume_pending && pending_packet[32];
    wire cdx_done;

    wire signed [31:0] cdx_sin, cdx_cos;

    cordic_sincos needle_cordic (
        .clk           (pixel_clk),
        .rst           (pixel_rst),
        .begin_cordic  (cdx_start),
        .input_angle   (cordic_angle),
        .output_cosine (cdx_cos),
        .output_sine   (cdx_sin),
        .out_valid     (cdx_done),
        .busy          (cordic_core_busy)
    );

    always_ff @(posedge pixel_clk) begin
        if (pixel_rst) begin
            pending_packet  <= RESET_PITCH;
            pending_valid   <= 1'b0;
            inflight_packet <= RESET_PITCH;
            cdx_busy        <= 1'b0;
            ready_packet    <= RESET_PITCH;
            frame_packet    <= RESET_PITCH;
            ready_sin       <= '0;
            ready_cos       <= '0;
            frame_sin       <= '0;
            frame_cos       <= '0;
        end else begin
            if (consume_pending) begin
                pending_valid <= 1'b0;
                if (pending_packet[32]) begin
                    inflight_packet <= pending_packet;
                    cdx_busy <= 1'b1;
                end else begin
                    // A target change or timeout still reaches the UI
                    // even when there is no valid pitch to rotate.
                    ready_packet <= pending_packet;
                    ready_sin <= '0;
                    ready_cos <= '0;
                end
            end

            // If a packet arrives on the launch cycle, keep it for next.
            if (pitch_received) begin
                pending_packet <= rx_packet;
                pending_valid  <= 1'b1;
            end

            if (cdx_busy && cdx_done) begin
                ready_packet <= inflight_packet;
                ready_sin    <= cdx_sin;
                ready_cos    <= cdx_cos;
                cdx_busy     <= 1'b0;
            end

            if (new_frame) begin
                frame_packet <= ready_packet;
                frame_sin    <= ready_sin;
                frame_cos    <= ready_cos;
            end
        end
    end

    wire frame_pitch_valid = frame_packet[32];
    wire [6:0] frame_target_midi = frame_packet[31:25];
    wire [6:0] frame_detected_midi = frame_packet[24:18];
    wire signed [17:0] frame_cents = $signed(frame_packet[17:0]);

    // needle geometry
    localparam int PIVOT_X = 640;
    localparam int PIVOT_Y = 408;
    localparam int RADIUS = 240;

    // scale the cordic outputs to pixel coordinates
    wire signed [63:0] sin_scaled = frame_sin * RADIUS;
    wire signed [63:0] cos_scaled = frame_cos * RADIUS;

    logic signed [8:0] dx, dy;
    logic signed [17:0] length_sq;

    always_ff @(posedge pixel_clk) begin
        if (pixel_rst) begin
            dx <= '0;
            dy <= '0;
            length_sq <= '0;
        end else begin
            dx <= 9'(sin_scaled >>> 30);
            dy <= 9'(-(cos_scaled >>> 30));
            length_sq <= dx * dx + dy * dy;
        end
    end

    // pixel position relative to the pivot
    wire signed [11:0] px = $signed({1'b0, h_count}) - 12'sd640;
    wire signed [10:0] py = $signed({1'b0, v_count}) - 11'sd408;

    // project the pixel along and across the needle
    wire signed [21:0] along = px * dx + py * dy;
    wire signed [21:0] across = px * dy - py * dx;

    // check whether the pixel lies within the needle

    wire needle_hit = frame_pitch_valid &&
                      (length_sq != 0) &&
                      (along >= 0) && (along <= length_sq) &&
                      (across >= -2 * RADIUS) &&
                      (across <=  2 * RADIUS);

    logic        meter_hit;
    logic [23:0] meter_rgb;

    always_comb begin
        meter_hit = 1'b0;
        meter_rgb = '0;

        for (int i = 0; i < 16; i++) begin
            if ((frame_mic_level > 5'(i)) &&
                (int'(h_count) >= 324 + 40*i) &&
                (int'(h_count) <  356 + 40*i) &&
                (v_count >= 10'd648) &&
                (v_count <  10'd676)) begin
                meter_hit = 1'b1;
                if (i < 10)
                    meter_rgb = 24'h35D77A;  // green
                else if (i < 14)
                    meter_rgb = 24'hF3C94C;  // yellow
                else
                    meter_rgb = 24'hF45A54;  // red
            end
        end
    end
    wire text_hit;
    wire [23:0] text_rgb;

    tuner_readout readout (
        .pixel_clk     (pixel_clk),
        .pixel_rst     (pixel_rst),
        .x             (h_count),
        .y             (v_count),
        .target_midi   (frame_target_midi),
        .detected_midi (frame_detected_midi),
        .target_cents  (frame_cents),
        .pitch_valid   (frame_pitch_valid),
        .hit           (text_hit),
        .rgb           (text_rgb)
    );

        // align the background and overlays with the text pipeline
    logic [23:0] bg_rgb_q, bg_rgb_qq;
    logic [23:0] meter_rgb_q, meter_rgb_qq;

    logic [1:0] needle_pipe;
    logic [1:0] meter_pipe;
    logic [1:0] h_sync_pipe;
    logic [1:0] v_sync_pipe;
    logic [1:0] active_pipe;

    always_ff @(posedge pixel_clk) begin
        if (pixel_rst) begin
            bg_rgb_q <= '0;
            bg_rgb_qq <= '0;
            meter_rgb_q <= '0;
            meter_rgb_qq <= '0;

            needle_pipe <= '0;
            meter_pipe <= '0;
            h_sync_pipe <= '0;
            v_sync_pipe <= '0;
            active_pipe <= '0;
        end else begin
            bg_rgb_q <= bg_rgb;
            bg_rgb_qq <= bg_rgb_q;

            meter_rgb_q <= meter_rgb;
            meter_rgb_qq <= meter_rgb_q;

            needle_pipe <= {needle_pipe[0], needle_hit};
            meter_pipe <= {meter_pipe[0], meter_hit};

            h_sync_pipe <= {h_sync_pipe[0], raw_h_sync};
            v_sync_pipe <= {v_sync_pipe[0], raw_v_sync};
            active_pipe <= {active_pipe[0], raw_active_draw};
        end
    end

    // combine the aligned pixel layers
    wire [23:0] composite_rgb =
        text_hit       ? text_rgb :
        meter_pipe[1]  ? meter_rgb_qq :
        needle_pipe[1] ? 24'hFFBA38 :
                         bg_rgb_qq;

    // register the final pixel and video signals
    always_ff @(posedge pixel_clk) begin
        if (pixel_rst) begin
            {pixel_red, pixel_green, pixel_blue} <= '0;
            h_sync <= 1'b0;
            v_sync <= 1'b0;
            active_draw <= 1'b0;
        end else begin
            {pixel_red, pixel_green, pixel_blue} <=
                active_pipe[1] ? composite_rgb : 24'd0;

            h_sync <= h_sync_pipe[1];
            v_sync <= v_sync_pipe[1];
            active_draw <= active_pipe[1];
        end
    end

endmodule

`default_nettype wire