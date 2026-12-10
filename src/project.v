
`default_nettype none

module tt_um_vga_ryan_plasma (
    input  wire [7:0] ui_in,
    output wire [7:0] uo_out,
    input  wire [7:0] uio_in,
    output wire [7:0] uio_out,
    output wire [7:0] uio_oe,
    input  wire       ena,
    input  wire       clk,
    input  wire       rst_n
);

    // =========================================
    // VGA INTERFACE
    // =========================================

    wire hsync;
    wire vsync;
    wire video_active;
    wire [9:0] pix_x;
    wire [9:0] pix_y;

    wire [1:0] R;
    wire [1:0] G;
    wire [1:0] B;

    assign uo_out = {
        hsync, B[0], G[0], R[0],
        vsync, B[1], G[1], R[1]
    };

    assign uio_out = 8'b0;
    assign uio_oe  = 8'b0;

    hvsync_generator hvsync_gen (
        .clk(clk),
        .reset(~rst_n),
        .hsync(hsync),
        .vsync(vsync),
        .display_on(video_active),
        .hpos(pix_x),
        .vpos(pix_y)
    );

    // =========================================
    // USER CONTROLS
    // =========================================

    wire pause_animation = ui_in[0];
    wire invert_colours  = ui_in[1];
    wire fast_animation  = ui_in[2];

    // =========================================
    // FRAME COUNTER
    // =========================================

    reg [9:0] frame;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            frame <= 10'd0;
        else if (pix_x == 0 && pix_y == 0
                 && !pause_animation)
            frame <= frame + 10'd1;
    end

    // Two selectable animation speeds
    wire [5:0] time_a =
        fast_animation ? frame[7:2] : frame[8:3];

    wire [5:0] time_b =
        fast_animation ? frame[8:3] : frame[9:4];

    // =========================================
    // 16-ENTRY SINE LOOKUP TABLE
    // =========================================

    // Approximates a sine wave in range 0..15.
    // Only 4 input bits and 4 output bits.
    //
    // Phase: 0 1 2 3 4 5 6 7 ...
    // Output: 8 11 13 15 15 13 11 8 ...

    function [3:0] sine_lut;
        input [3:0] phase;
        begin
            case (phase)
                4'd0:  sine_lut = 4'd8;
                4'd1:  sine_lut = 4'd11;
                4'd2:  sine_lut = 4'd13;
                4'd3:  sine_lut = 4'd15;
                4'd4:  sine_lut = 4'd15;
                4'd5:  sine_lut = 4'd13;
                4'd6:  sine_lut = 4'd11;
                4'd7:  sine_lut = 4'd8;
                4'd8:  sine_lut = 4'd5;
                4'd9:  sine_lut = 4'd2;
                4'd10: sine_lut = 4'd0;
                4'd11: sine_lut = 4'd0;
                4'd12: sine_lut = 4'd0;
                4'd13: sine_lut = 4'd2;
                4'd14: sine_lut = 4'd5;
                4'd15: sine_lut = 4'd8;
            endcase
        end
    endfunction

    // =========================================
    // FOUR MOVING WAVE PHASES
    // =========================================

    // Horizontal movement
    wire [3:0] phase1 =
        pix_x[6:3] + time_a[3:0];

    // Vertical movement in opposite direction
    wire [3:0] phase2 =
        pix_y[6:3] - time_b[3:0];

    // Diagonal movement
    wire [3:0] phase3 =
        pix_x[7:4] + pix_y[7:4]
        + time_b[3:0];

    // Opposite diagonal movement
    wire [3:0] phase4 =
        pix_x[7:4] - pix_y[7:4]
        - time_a[3:0];

    // =========================================
    // PLASMA WAVE GENERATION
    // =========================================

    wire [3:0] wave1 = sine_lut(phase1);
    wire [3:0] wave2 = sine_lut(phase2);
    wire [3:0] wave3 = sine_lut(phase3);
    wire [3:0] wave4 = sine_lut(phase4);

    // Maximum sum = 60, requiring 6 bits
    wire [5:0] plasma =
        {2'b00, wave1} +
        {2'b00, wave2} +
        {2'b00, wave3} +
        {2'b00, wave4};

    // Combine plasma intensity with time
    // to generate continuously cycling colours.

    wire [7:0] colour_phase =
        {plasma, 2'b00} + {2'b00, time_a};

    // =========================================
    // TRIANGLE-WAVE COLOUR PALETTE
    // =========================================

    // Efficient colour gradients without
    // additional ROM lookup tables.

    function [7:0] triangle;
        input [7:0] phase;
        begin
            if (phase[7])
                triangle = {~phase[6:0], 1'b0};
            else
                triangle = {phase[6:0], 1'b0};
        end
    endfunction

    // Three channels shifted by roughly
    // one-third of a full colour cycle.

    wire [7:0] red_wave =
        triangle(colour_phase);

    wire [7:0] green_wave =
        triangle(colour_phase + 8'd85);

    wire [7:0] blue_wave =
        triangle(colour_phase + 8'd170);

    wire [1:0] red_value   = red_wave[7:6];
    wire [1:0] green_value = green_wave[7:6];
    wire [1:0] blue_value  = blue_wave[7:6];

    // =========================================
    // VGA OUTPUT COLOURS
    // =========================================

    assign R = !video_active ? 2'b00 :
               invert_colours ? ~red_value :
                                red_value;

    assign G = !video_active ? 2'b00 :
               invert_colours ? ~green_value :
                                green_value;

    assign B = !video_active ? 2'b00 :
               invert_colours ? ~blue_value :
                                blue_value;

    // Mark unused inputs and intentionally discarded phase/colour bits.
    wire _unused = &{
        ena,
        ui_in[7:3],
        uio_in,
        time_b[5:4],
        red_wave[5:0],
        green_wave[5:0],
        blue_wave[5:0]
    };

endmodule

`default_nettype wire
