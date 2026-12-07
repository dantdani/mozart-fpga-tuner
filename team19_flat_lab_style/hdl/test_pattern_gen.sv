module test_pattern_generator(
        input wire [1:0] pattern_select,
        input wire [10:0] h_count,
        input wire [9:0] v_count,
        output logic [7:0] pixel_red,
        output logic [7:0] pixel_green,
        output logic [7:0] pixel_blue
    );
    //your code here.
    //logic should be purely combinational
    logic [11:0] sum;

    always_comb begin
        if (pattern_select == 0) begin
            pixel_red = 218;
            pixel_green = 41;
            pixel_blue = 28;
        end else if (pattern_select == 1) begin
            if (v_count == 360 || h_count == 640) begin
                pixel_red = 255;
                pixel_green = 255;
                pixel_blue = 255;
            end else begin
                pixel_red = 0;
                pixel_green = 0;
                pixel_blue = 0;
            end
        end else if (pattern_select == 2) begin
            pixel_red = h_count[7:0];
            pixel_green = h_count[7:0];
            pixel_blue = h_count[7:0];
        end else begin
            pixel_red = h_count[7:0];
            pixel_green = v_count[7:0];
            sum = h_count + v_count;
            pixel_blue = sum[7:0];
        end
    end

endmodule