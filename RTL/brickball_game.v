`timescale 1ns / 1ps

// Top-level for Quartus project (see prj/brickball_game.qsf).
// Ports are intentionally aligned with the simulation harness (DevelopmentBoard.v).
module brickball_game(
    input  wire clk,        // 50MHz clock
    input  wire reset,      // active-high reset
    input  wire B2,         // start (active-low)
    input  wire B3,         // start (active-low) - mapped to "D" in simulator
    input  wire B4,         // move left (active-low)
    input  wire B5,         // move right (active-low)
    output wire h_sync,
    output wire v_sync,
    output wire [15:0] rgb, // packed RGB: RRRR GGGG BBBB 0000
    output wire video_on,
    output wire [9:0] pixel_x,
    output wire [9:0] pixel_y,
    output wire led1,
    output wire led2,
    output wire led3,
    output wire led4,
    output wire led5
);

    // 25MHz pixel clock from 50MHz input
    reg clk_div = 1'b0;
    always @(posedge clk) begin
        clk_div <= ~clk_div;
    end
    wire clk_25mhz = clk_div;

    wire rst_n = ~reset;

    // Debounced controls
    wire btn_left_db;
    wire btn_right_db;
    wire btn_start_db_b2;
    wire btn_start_db_b3;
    wire btn_start_db;

    button_debouncer #(.DEBOUNCE_TIME(50000), .OUTPUT_TYPE(1)) debouncer_left (
        .clk(clk_25mhz),
        .rst_n(rst_n),
        .button_in(B4),
        .button_out(btn_left_db)
    );

    button_debouncer #(.DEBOUNCE_TIME(50000), .OUTPUT_TYPE(1)) debouncer_right (
        .clk(clk_25mhz),
        .rst_n(rst_n),
        .button_in(B5),
        .button_out(btn_right_db)
    );

    // Start buttons use pulse output
    button_debouncer #(.DEBOUNCE_TIME(50000), .OUTPUT_TYPE(0)) debouncer_start_b2 (
        .clk(clk_25mhz),
        .rst_n(rst_n),
        .button_in(B2),
        .button_out(btn_start_db_b2)
    );

    button_debouncer #(.DEBOUNCE_TIME(50000), .OUTPUT_TYPE(0)) debouncer_start_b3 (
        .clk(clk_25mhz),
        .rst_n(rst_n),
        .button_in(B3),
        .button_out(btn_start_db_b3)
    );

    assign btn_start_db = btn_start_db_b2 | btn_start_db_b3;

    // VGA timing
    wire [9:0] h_count;
    wire [9:0] v_count;
    vga_controller vga_ctrl (
        .clk(clk_25mhz),
        .rst_n(rst_n),
        .hsync(h_sync),
        .vsync(v_sync),
        .h_count(h_count),
        .v_count(v_count),
        .video_on(video_on),
        .pixel_x(pixel_x),
        .pixel_y(pixel_y)
    );

    // Game logic + renderer
    wire [3:0] vga_r;
    wire [3:0] vga_g;
    wire [3:0] vga_b;
    game_logic game (
        .clk(clk_25mhz),
        .rst_n(rst_n),
        .btn_left(btn_left_db),
        .btn_right(btn_right_db),
        .btn_start(btn_start_db),
        .pixel_x(pixel_x),
        .pixel_y(pixel_y),
        .video_on(video_on),
        .vga_r(vga_r),
        .vga_g(vga_g),
        .vga_b(vga_b)
    );

    assign rgb = {vga_r, vga_g, vga_b, 4'b0000};

    // Simple LEDs (optional)
    assign led1 = 1'b0;
    assign led2 = 1'b0;
    assign led3 = 1'b0;
    assign led4 = 1'b0;
    assign led5 = 1'b0;

endmodule
