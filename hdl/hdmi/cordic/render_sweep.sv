
`default_nettype none

module render_sweep(
    input wire clk,
    input wire rst,
    input wire new_frame,

    // results from cordic_sincos
    input wire signed [31:0] corrected_cosine,
    input wire signed [31:0] corrected_sine,
    input wire cordic_valid,

    // hdmi vals
    input wire [10:0] h_count,
    input wire [9:0] v_count,
    input wire active_draw,

    // check if curr pixel is part of the needle
    output logic sweep_pixel
);
    // the module connects sweep_control and cordic_sincos
    // the outputs are corrected sine/cosine vals in Q2.30 format with a valid signal

    localparam CENTER_X = 320;
    localparam CENTER_Y = 240;
    localparam NEEDLE_LENGTH = 100;

    
    logic signed [11:0] end_x;
    logic signed [11:0] end_y;

    logic signed [63:0] cosine_scaled;    
    logic signed [63:0] sine_scaled;   

    logic signed [11:0] end_x_next;
    logic signed [11:0] end_y_next;

    logic signed [11:0] end_x_waiting;
    logic signed [11:0] end_y_waiting;

    logic signed [12:0] line_dx;
    logic signed [12:0] line_dy;

    logic signed [12:0] pixel_dx;
    logic signed [12:0] pixel_dy;


    logic signed [26:0] cross_product;
    logic signed [26:0] dot_product;
    logic signed [26:0] line_length_squared;
    logic signed [26:0] abs_val_cross_product;

    // needle thickness
    localparam LINE_HALF_WIDTH = 2;


    // we are using these equations
    // x_end = 320 + 100cos(theta), y_end = 240 - 100sin(theta)
    // we shift by 30 -> coneverts the scaled res into whole pixel offsets

    assign cosine_scaled = corrected_cosine * NEEDLE_LENGTH;
    assign sine_scaled = corrected_sine * NEEDLE_LENGTH;

    assign end_x_next = CENTER_X + (cosine_scaled >>> 30);
    assign end_y_next = CENTER_Y - (sine_scaled >>> 30);


    always_ff @(posedge clk)begin
        if (rst)begin
            end_x_waiting <= CENTER_X + NEEDLE_LENGTH;
            end_y_waiting <= CENTER_Y;

            end_x <= CENTER_X + NEEDLE_LENGTH;
            end_y <= CENTER_Y;
        end
        else begin
            if (cordic_valid)begin
                end_x_waiting <= end_x_next;
                end_y_waiting <= end_y_next;
            end 
            
            if (new_frame)begin
                end_x <= end_x_waiting;
                end_y <= end_y_waiting;
            end
        end
    end

    assign line_dx = end_x - CENTER_X;
    assign line_dy = end_y - CENTER_Y;

    assign pixel_dx = $signed({1'b0, h_count}) - CENTER_X;
    assign pixel_dy = $signed({1'b0, v_count}) - CENTER_Y;


    // calc cross product: tells us how far the pixel is from the needle's line
    assign cross_product = (line_dx * pixel_dy) - (line_dy * pixel_dx);

    assign abs_val_cross_product = (cross_product < 0) ? -cross_product : cross_product;

    // calc dot proudct: tells us how far along the needl;e the pixel is
    assign dot_product = (line_dx * pixel_dx) + (line_dy * pixel_dy);

    // sq length
    assign line_length_squared = (line_dx * line_dx) + (line_dy * line_dy);

    // here we determine if the curr pixel is actually part of the needle
    always_comb begin
        if (active_draw &&
            abs_val_cross_product <= LINE_HALF_WIDTH * NEEDLE_LENGTH &&
            dot_product >= 0 && dot_product <= line_length_squared) begin
            sweep_pixel = 1;
        end
        else begin
            sweep_pixel = 0;
        end
    end
    
endmodule

`default_nettype wire
