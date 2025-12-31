`timescale 1ns / 1ps

module vga_controller (
    input  wire clk,         // pixel clock (25MHz for 640x480@60)
    input  wire rst_n,       // active-low reset
    output reg  hsync,
    output reg  vsync,
    output wire [9:0] h_count,
    output wire [9:0] v_count,
    output wire video_on,
    output wire [9:0] pixel_x,
    output wire [9:0] pixel_y
);

    // 640x480 @ 60Hz timing (25.175MHz nominal; 25MHz works in simulation)
    localparam H_ACTIVE = 640;
    localparam H_FP     = 16;
    localparam H_SYNC   = 96;
    localparam H_BP     = 48;
    localparam H_TOTAL  = H_ACTIVE + H_FP + H_SYNC + H_BP;  // 800

    localparam V_ACTIVE = 480;
    localparam V_FP     = 10;
    localparam V_SYNC   = 2;
    localparam V_BP     = 33;
    localparam V_TOTAL  = V_ACTIVE + V_FP + V_SYNC + V_BP;  // 525

    reg [9:0] h_reg = 10'd0;
    reg [9:0] v_reg = 10'd0;

    always @(posedge clk) begin
        if (!rst_n) begin
            h_reg <= 10'd0;
            v_reg <= 10'd0;
        end else begin
            if (h_reg == (H_TOTAL - 1)) begin
                h_reg <= 10'd0;
                if (v_reg == (V_TOTAL - 1))
                    v_reg <= 10'd0;
                else
                    v_reg <= v_reg + 10'd1;
            end else begin
                h_reg <= h_reg + 10'd1;
            end
        end
    end

    // Sync pulses are active-low
    always @(*) begin
        hsync = ~((h_reg >= (H_ACTIVE + H_FP)) && (h_reg < (H_ACTIVE + H_FP + H_SYNC)));
        vsync = ~((v_reg >= (V_ACTIVE + V_FP)) && (v_reg < (V_ACTIVE + V_FP + V_SYNC)));
    end

    assign video_on = (h_reg < H_ACTIVE) && (v_reg < V_ACTIVE);
    assign pixel_x  = h_reg;
    assign pixel_y  = v_reg;
    assign h_count  = h_reg;
    assign v_count  = v_reg;

endmodule
