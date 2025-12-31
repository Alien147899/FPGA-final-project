`timescale 1ns / 1ps

// Simulation harness top-level for Verilator + OpenGL (see Sim/simulator.cpp).
// This module matches the port names expected by VDevelopmentBoard.*.
//
// Notes:
// - Inputs follow the board conventions used by the project:
//   reset: active-high
//   B2/B3/B4/B5: active-low buttons
// - VGA output is provided as packed RGB: RRRR GGGG BBBB 0000.
module DevelopmentBoard (
    input  wire        clk,     // 50MHz
    input  wire        reset,   // active-high
    input  wire        B2,      // start (active-low)
    input  wire        B3,      // start (active-low)
    input  wire        B4,      // left  (active-low)
    input  wire        B5,      // right (active-low)
    output wire        video_on,
    output wire [9:0]  pixel_x,
    output wire [9:0]  pixel_y,
    output wire [15:0] rgb,
    output wire        led1,
    output wire        led2,
    output wire        led3,
    output wire        led4,
    output wire        led5
);

    wire h_sync;
    wire v_sync;

    brickball_game u_top (
        .clk(clk),
        .reset(reset),
        .B2(B2),
        .B3(B3),
        .B4(B4),
        .B5(B5),
        .h_sync(h_sync),
        .v_sync(v_sync),
        .rgb(rgb),
        .video_on(video_on),
        .pixel_x(pixel_x),
        .pixel_y(pixel_y),
        .led1(led1),
        .led2(led2),
        .led3(led3),
        .led4(led4),
        .led5(led5)
    );

endmodule
