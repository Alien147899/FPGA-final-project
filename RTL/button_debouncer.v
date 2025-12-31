`timescale 1ns / 1ps

// Generic debouncer for active-low buttons.
//
// OUTPUT_TYPE:
//   0 -> one-cycle pulse on press (debounced rising edge of "pressed")
//   1 -> level output while pressed (debounced)
module button_debouncer #(
    parameter integer DEBOUNCE_TIME = 50000,
    parameter integer OUTPUT_TYPE   = 1
) (
    input  wire clk,
    input  wire rst_n,
    input  wire button_in,     // raw button input (active low)
    output reg  button_out
);

    // 2FF synchronizer
    reg btn_sync_0 = 1'b1;
    reg btn_sync_1 = 1'b1;
    always @(posedge clk) begin
        if (!rst_n) begin
            btn_sync_0 <= 1'b1;
            btn_sync_1 <= 1'b1;
        end else begin
            btn_sync_0 <= button_in;
            btn_sync_1 <= btn_sync_0;
        end
    end

    wire pressed_raw = ~btn_sync_1; // pressed=1 when input low

    reg pressed_db = 1'b0;
    reg pressed_db_d = 1'b0;

    // Counter width (safe upper bound)
    localparam integer CNT_W = 32;
    reg [CNT_W-1:0] cnt = {CNT_W{1'b0}};

    always @(posedge clk) begin
        if (!rst_n) begin
            pressed_db   <= 1'b0;
            pressed_db_d <= 1'b0;
            cnt          <= {CNT_W{1'b0}};
        end else begin
            pressed_db_d <= pressed_db;

            if (pressed_raw != pressed_db) begin
                if (cnt >= (DEBOUNCE_TIME - 1)) begin
                    pressed_db <= pressed_raw;
                    cnt        <= {CNT_W{1'b0}};
                end else begin
                    cnt <= cnt + {{(CNT_W-1){1'b0}}, 1'b1};
                end
            end else begin
                cnt <= {CNT_W{1'b0}};
            end
        end
    end

    wire pressed_pulse = pressed_db & ~pressed_db_d;

    always @(*) begin
        if (OUTPUT_TYPE == 0)
            button_out = pressed_pulse;
        else
            button_out = pressed_db;
    end

endmodule
