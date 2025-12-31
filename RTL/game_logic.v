`timescale 1ns / 1ps

module game_logic (
    input  wire clk,          // 25MHz pixel clock
    input  wire rst_n,        // active-low reset
    input  wire btn_left,     // debounced level, active-high when pressed
    input  wire btn_right,    // debounced level, active-high when pressed
    input  wire btn_start,    // debounced one-cycle pulse on press
    input  wire [9:0] pixel_x,
    input  wire [9:0] pixel_y,
    input  wire video_on,
    output reg  [3:0] vga_r,
    output reg  [3:0] vga_g,
    output reg  [3:0] vga_b
);

    // ---------------------------------------------------------------------
    // Display / object parameters (640x480)
    // ---------------------------------------------------------------------
    localparam H_RES = 640;
    localparam V_RES = 480;

    localparam integer BALL_R = 3;

    localparam integer PADDLE_W = 96;
    localparam integer PADDLE_H = 8;
    localparam integer PADDLE_Y = V_RES - 32;
    // Note: speeds are in pixels per game tick.
    localparam integer PADDLE_SPEED = 4;

    // Brick layout (matches reference image): 2 rows yellow, 2 rows blue, 1 row red
    localparam integer BRICK_ROWS = 5;
    localparam integer BRICK_COLS = 10;
    localparam integer BRICK_W    = 56;
    localparam integer BRICK_H    = 16;
    localparam integer BRICK_GAPX = 4;
    localparam integer BRICK_GAPY = 4;
    localparam integer BRICK_AREA_W = (BRICK_COLS * BRICK_W) + ((BRICK_COLS - 1) * BRICK_GAPX);
    localparam integer BRICK_LEFT  = (H_RES - BRICK_AREA_W) / 2;
    localparam integer BRICK_TOP   = 40;
    localparam integer BRICK_PITCH_X = BRICK_W + BRICK_GAPX;
    localparam integer BRICK_PITCH_Y = BRICK_H + BRICK_GAPY;
    localparam integer BRICKS_N      = BRICK_ROWS * BRICK_COLS;

    // ---------------------------------------------------------------------
    // Game state
    // ---------------------------------------------------------------------
    localparam [2:0] ST_START = 3'd0;
    localparam [2:0] ST_READY = 3'd1;
    localparam [2:0] ST_PLAY  = 3'd2;
    localparam [2:0] ST_WIN   = 3'd3;
    localparam [2:0] ST_LOSE  = 3'd4;

    reg [2:0] state = ST_START;

    reg [9:0] paddle_x = 10'd0; // left position
    reg [9:0] ball_x   = 10'd0; // center
    reg [9:0] ball_y   = 10'd0; // center

    reg signed [4:0] ball_vx = 5'sd0; // pixels per tick
    reg signed [4:0] ball_vy = 5'sd0;

    reg [1:0] lives = 2'd1;
    reg [15:0] score = 16'd0;

    // Brick "health"/color: 2'b11=yellow -> 2'b10=blue -> 2'b01=red -> 2'b00=empty
    reg [BRICKS_N*2-1:0] bricks_lvl = {BRICKS_N{2'b00}};

    // Alternate launch direction so the ball starts down-left / down-right
    reg launch_dir = 1'b0;

    // Paddle collision tuning (see markdown/反弹机制改进.md)
    localparam integer VX_MIN = 1;
    localparam integer VX_MAX = 4;
    localparam integer VY_MIN = 2;
    localparam integer PADDLE_CD_FRAMES = 2;
    reg [1:0] paddle_cd = 2'd0;

    // ---------------------------------------------------------------------
    // Update timing
    // ---------------------------------------------------------------------
    // Simulation gameplay speed: increase GAME_TICK_HZ to make motion faster
    // while keeping per-tick displacement small (avoids tunneling).
    localparam integer GAME_TICK_HZ  = 480;
    localparam integer GAME_TICK_DIV = 25_000_000 / GAME_TICK_HZ;
    reg [31:0] tick_cnt = 32'd0;
    wire game_tick = (tick_cnt == (GAME_TICK_DIV - 1));

    always @(posedge clk) begin
        if (!rst_n) begin
            tick_cnt <= 32'd0;
        end else begin
            if (game_tick)
                tick_cnt <= 32'd0;
            else
                tick_cnt <= tick_cnt + 32'd1;
        end
    end

    // Frame tick for UI animation (blink), independent of gameplay speed.
    wire frame_start_tick = (pixel_x == 10'd0) && (pixel_y == 10'd0) && video_on;

    // ---------------------------------------------------------------------
    // Helpers: font (minimal 8x8) for start/win/lose text
    // ---------------------------------------------------------------------
    function [7:0] font_row;
        input [7:0] ch;
        input [2:0] row;
        begin
            font_row = 8'h00;
            case (ch)
                " ": font_row = 8'h00;

                // Uppercase used on screens
                "B": case (row)
                        0: font_row = 8'h7C;
                        1: font_row = 8'h44;
                        2: font_row = 8'h44;
                        3: font_row = 8'h78;
                        4: font_row = 8'h44;
                        5: font_row = 8'h44;
                        6: font_row = 8'h7C;
                        default: font_row = 8'h00;
                     endcase
                "A": case (row)
                        0: font_row = 8'h18;
                        1: font_row = 8'h24;
                        2: font_row = 8'h42;
                        3: font_row = 8'h7E;
                        4: font_row = 8'h42;
                        5: font_row = 8'h42;
                        6: font_row = 8'h42;
                        default: font_row = 8'h00;
                     endcase
                "D": case (row)
                        0: font_row = 8'h78;
                        1: font_row = 8'h44;
                        2: font_row = 8'h42;
                        3: font_row = 8'h42;
                        4: font_row = 8'h42;
                        5: font_row = 8'h44;
                        6: font_row = 8'h78;
                        default: font_row = 8'h00;
                     endcase
                "E": case (row)
                        0: font_row = 8'h7E;
                        1: font_row = 8'h40;
                        2: font_row = 8'h40;
                        3: font_row = 8'h7C;
                        4: font_row = 8'h40;
                        5: font_row = 8'h40;
                        6: font_row = 8'h7E;
                        default: font_row = 8'h00;
                     endcase
                "L": case (row)
                        0: font_row = 8'h40;
                        1: font_row = 8'h40;
                        2: font_row = 8'h40;
                        3: font_row = 8'h40;
                        4: font_row = 8'h40;
                        5: font_row = 8'h40;
                        6: font_row = 8'h7E;
                        default: font_row = 8'h00;
                     endcase
                "N": case (row)
                        0: font_row = 8'h42;
                        1: font_row = 8'h62;
                        2: font_row = 8'h52;
                        3: font_row = 8'h4A;
                        4: font_row = 8'h46;
                        5: font_row = 8'h42;
                        6: font_row = 8'h42;
                        default: font_row = 8'h00;
                     endcase
                "O": case (row)
                        0: font_row = 8'h3C;
                        1: font_row = 8'h42;
                        2: font_row = 8'h42;
                        3: font_row = 8'h42;
                        4: font_row = 8'h42;
                        5: font_row = 8'h42;
                        6: font_row = 8'h3C;
                        default: font_row = 8'h00;
                     endcase
                "P": case (row)
                        0: font_row = 8'h7C;
                        1: font_row = 8'h42;
                        2: font_row = 8'h42;
                        3: font_row = 8'h7C;
                        4: font_row = 8'h40;
                        5: font_row = 8'h40;
                        6: font_row = 8'h40;
                        default: font_row = 8'h00;
                     endcase
                "R": case (row)
                        0: font_row = 8'h7C;
                        1: font_row = 8'h42;
                        2: font_row = 8'h42;
                        3: font_row = 8'h7C;
                        4: font_row = 8'h48;
                        5: font_row = 8'h44;
                        6: font_row = 8'h42;
                        default: font_row = 8'h00;
                     endcase
                "S": case (row)
                        0: font_row = 8'h3C;
                        1: font_row = 8'h42;
                        2: font_row = 8'h40;
                        3: font_row = 8'h3C;
                        4: font_row = 8'h02;
                        5: font_row = 8'h42;
                        6: font_row = 8'h3C;
                        default: font_row = 8'h00;
                     endcase
                "T": case (row)
                        0: font_row = 8'h7E;
                        1: font_row = 8'h10;
                        2: font_row = 8'h10;
                        3: font_row = 8'h10;
                        4: font_row = 8'h10;
                        5: font_row = 8'h10;
                        6: font_row = 8'h10;
                        default: font_row = 8'h00;
                     endcase
                "W": case (row)
                        0: font_row = 8'h42;
                        1: font_row = 8'h42;
                        2: font_row = 8'h42;
                        3: font_row = 8'h5A;
                        4: font_row = 8'h5A;
                        5: font_row = 8'h66;
                        6: font_row = 8'h42;
                        default: font_row = 8'h00;
                     endcase
                "I": case (row)
                        0: font_row = 8'h3C;
                        1: font_row = 8'h10;
                        2: font_row = 8'h10;
                        3: font_row = 8'h10;
                        4: font_row = 8'h10;
                        5: font_row = 8'h10;
                        6: font_row = 8'h3C;
                        default: font_row = 8'h00;
                     endcase

                // Lowercase used on start screen
                "a": case (row)
                        0: font_row = 8'h00;
                        1: font_row = 8'h00;
                        2: font_row = 8'h3C;
                        3: font_row = 8'h02;
                        4: font_row = 8'h3E;
                        5: font_row = 8'h42;
                        6: font_row = 8'h3E;
                        default: font_row = 8'h00;
                     endcase
                "e": case (row)
                        0: font_row = 8'h00;
                        1: font_row = 8'h00;
                        2: font_row = 8'h3C;
                        3: font_row = 8'h42;
                        4: font_row = 8'h7E;
                        5: font_row = 8'h40;
                        6: font_row = 8'h3C;
                        default: font_row = 8'h00;
                     endcase
                "k": case (row)
                        0: font_row = 8'h40;
                        1: font_row = 8'h40;
                        2: font_row = 8'h44;
                        3: font_row = 8'h48;
                        4: font_row = 8'h70;
                        5: font_row = 8'h48;
                        6: font_row = 8'h44;
                        default: font_row = 8'h00;
                     endcase
                "o": case (row)
                        0: font_row = 8'h00;
                        1: font_row = 8'h00;
                        2: font_row = 8'h3C;
                        3: font_row = 8'h42;
                        4: font_row = 8'h42;
                        5: font_row = 8'h42;
                        6: font_row = 8'h3C;
                        default: font_row = 8'h00;
                     endcase
                "r": case (row)
                        0: font_row = 8'h00;
                        1: font_row = 8'h00;
                        2: font_row = 8'h5C;
                        3: font_row = 8'h62;
                        4: font_row = 8'h40;
                        5: font_row = 8'h40;
                        6: font_row = 8'h40;
                        default: font_row = 8'h00;
                     endcase
                "s": case (row)
                        0: font_row = 8'h00;
                        1: font_row = 8'h00;
                        2: font_row = 8'h3E;
                        3: font_row = 8'h40;
                        4: font_row = 8'h3C;
                        5: font_row = 8'h02;
                        6: font_row = 8'h7C;
                        default: font_row = 8'h00;
                     endcase
                "t": case (row)
                        0: font_row = 8'h10;
                        1: font_row = 8'h10;
                        2: font_row = 8'h7C;
                        3: font_row = 8'h10;
                        4: font_row = 8'h10;
                        5: font_row = 8'h12;
                        6: font_row = 8'h0C;
                        default: font_row = 8'h00;
                     endcase
                "u": case (row)
                        0: font_row = 8'h00;
                        1: font_row = 8'h00;
                        2: font_row = 8'h42;
                        3: font_row = 8'h42;
                        4: font_row = 8'h42;
                        5: font_row = 8'h46;
                        6: font_row = 8'h3A;
                        default: font_row = 8'h00;
                     endcase

                default: font_row = 8'h00;
            endcase
        end
    endfunction

    function [BRICKS_N*2-1:0] init_bricks_lvl;
        input dummy;
        integer rr;
        integer cc;
        integer idx;
        reg [1:0] lvl;
        reg [BRICKS_N*2-1:0] tmp;
        begin
            tmp = {BRICKS_N*2{1'b0}};
            for (rr = 0; rr < BRICK_ROWS; rr = rr + 1) begin
                if (rr < 2) lvl = 2'b11;         // yellow
                else if (rr < 4) lvl = 2'b10;    // blue
                else lvl = 2'b01;                // red
                for (cc = 0; cc < BRICK_COLS; cc = cc + 1) begin
                    idx = rr*BRICK_COLS + cc;
                    tmp[(idx*2) +: 2] = lvl;
                end
            end
            init_bricks_lvl = tmp;
        end
    endfunction

    function integer iabs;
        input integer v;
        begin
            if (v < 0) iabs = -v;
            else iabs = v;
        end
    endfunction

    function integer clamp_i;
        input integer v;
        input integer lo;
        input integer hi;
        begin
            if (v < lo) clamp_i = lo;
            else if (v > hi) clamp_i = hi;
            else clamp_i = v;
        end
    endfunction

    function integer isign;
        input integer v;
        begin
            if (v > 0) isign = 1;
            else if (v < 0) isign = -1;
            else isign = 0;
        end
    endfunction

    function font_bit;
        input [7:0] ch;
        input [2:0] row;
        input [2:0] col;
        reg [7:0] bits;
        begin
            bits = font_row(ch, row);
            font_bit = bits[7 - col];
        end
    endfunction

    function char_pixel_s2;
        input [7:0] ch;
        input [9:0] x0;
        input [9:0] y0;
        input [9:0] px;
        input [9:0] py;
        integer lx;
        integer ly;
        reg [2:0] row;
        reg [2:0] col;
        begin
            if ((px < x0) || (py < y0) || (px >= (x0 + 16)) || (py >= (y0 + 16))) begin
                char_pixel_s2 = 1'b0;
            end else begin
                lx = px - x0; // 0..15
                ly = py - y0; // 0..15
                row = ly[3:1];
                col = lx[3:1];
                char_pixel_s2 = font_bit(ch, row, col);
            end
        end
    endfunction

    function char_pixel_s4;
        input [7:0] ch;
        input [9:0] x0;
        input [9:0] y0;
        input [9:0] px;
        input [9:0] py;
        integer lx;
        integer ly;
        reg [2:0] row;
        reg [2:0] col;
        begin
            if ((px < x0) || (py < y0) || (px >= (x0 + 32)) || (py >= (y0 + 32))) begin
                char_pixel_s4 = 1'b0;
            end else begin
                lx = px - x0; // 0..31
                ly = py - y0; // 0..31
                row = ly[4:2];
                col = lx[4:2];
                char_pixel_s4 = font_bit(ch, row, col);
            end
        end
    endfunction

    function char_pixel_s8;
        input [7:0] ch;
        input [9:0] x0;
        input [9:0] y0;
        input [9:0] px;
        input [9:0] py;
        integer lx;
        integer ly;
        reg [2:0] row;
        reg [2:0] col;
        begin
            if ((px < x0) || (py < y0) || (px >= (x0 + 64)) || (py >= (y0 + 64))) begin
                char_pixel_s8 = 1'b0;
            end else begin
                lx = px - x0; // 0..63
                ly = py - y0; // 0..63
                row = ly[5:3];
                col = lx[5:3];
                char_pixel_s8 = font_bit(ch, row, col);
            end
        end
    endfunction

    function draw_char;
        input [9:0] px;
        input [9:0] py;
        input [9:0] x0;
        input [9:0] y0;
        input [7:0] ch;
        begin
            draw_char = char_pixel_s8(ch, x0, y0, px, py);
        end
    endfunction

    // Start screen "START" (scale 8 -> 64x64 per character)
    localparam [9:0] START_TEXT_X = 10'd160;
    localparam [9:0] START_TEXT_Y = 10'd180;
    localparam [9:0] CHAR_STEP    = 10'd64;

    // Precompute text display signals
    wire start_text_on =
        draw_char(pixel_x, pixel_y, START_TEXT_X + 10'd0*CHAR_STEP, START_TEXT_Y, "S") |
        draw_char(pixel_x, pixel_y, START_TEXT_X + 10'd1*CHAR_STEP, START_TEXT_Y, "T") |
        draw_char(pixel_x, pixel_y, START_TEXT_X + 10'd2*CHAR_STEP, START_TEXT_Y, "A") |
        draw_char(pixel_x, pixel_y, START_TEXT_X + 10'd3*CHAR_STEP, START_TEXT_Y, "R") |
        draw_char(pixel_x, pixel_y, START_TEXT_X + 10'd4*CHAR_STEP, START_TEXT_Y, "T");

    // WIN / LOSE overlays (simple)
    localparam [9:0] END_X = 10'd240;
    localparam [9:0] END_Y = 10'd200;
    wire win_on =
        char_pixel_s4("W", END_X + 10'd0,  END_Y, pixel_x, pixel_y) |
        char_pixel_s4("I", END_X + 10'd32, END_Y, pixel_x, pixel_y) |
        char_pixel_s4("N", END_X + 10'd64, END_Y, pixel_x, pixel_y);

    wire lose_on =
        char_pixel_s4("L", END_X + 10'd0,  END_Y, pixel_x, pixel_y) |
        char_pixel_s4("O", END_X + 10'd32, END_Y, pixel_x, pixel_y) |
        char_pixel_s4("S", END_X + 10'd64, END_Y, pixel_x, pixel_y) |
        char_pixel_s4("E", END_X + 10'd96, END_Y, pixel_x, pixel_y);

    // ---------------------------------------------------------------------
    // FSM + datapath (Moore-style structure for reporting)
    // - next-state / next-data are combinational
    // - registers update on clock edge
    // ---------------------------------------------------------------------
    reg [2:0] state_n;
    reg [9:0] paddle_x_n;
    reg [9:0] ball_x_n;
    reg [9:0] ball_y_n;
    reg signed [4:0] ball_vx_n;
    reg signed [4:0] ball_vy_n;
    reg [1:0] lives_n;
    reg [15:0] score_n;
    reg [BRICKS_N*2-1:0] bricks_lvl_n;
    reg launch_dir_n;
    reg [1:0] paddle_cd_n;
    reg [7:0] start_blink_cnt;
    reg [1:0] start_blink_phase;
    reg [7:0] start_blink_cnt_n;
    reg [1:0] start_blink_phase_n;

    localparam integer START_BLINK_DIV = 8'd12; // frames per color step (~0.2s at 60Hz)

    always @(*) begin
        // Default: hold
        state_n        = state;
        paddle_x_n     = paddle_x;
        ball_x_n       = ball_x;
        ball_y_n       = ball_y;
        ball_vx_n      = ball_vx;
        ball_vy_n      = ball_vy;
        lives_n        = lives;
        score_n        = score;
        bricks_lvl_n = bricks_lvl;
        launch_dir_n = launch_dir;
        paddle_cd_n  = paddle_cd;
        start_blink_cnt_n = start_blink_cnt;
        start_blink_phase_n = start_blink_phase;

        // State transitions driven by input pulse (synchronous Moore FSM)
        if (btn_start) begin
            if (state == ST_START) begin
                state_n        = ST_PLAY;
                lives_n        = 2'd1;
                score_n        = 16'd0;
                bricks_lvl_n   = init_bricks_lvl(1'b0);
                paddle_x_n     = (H_RES - PADDLE_W) / 2;
                ball_x_n       = H_RES / 2;
                ball_y_n       = V_RES / 2;
                ball_vx_n      = launch_dir ? 5'sd2 : -5'sd2;
                ball_vy_n      = 5'sd2; // start by launching downward
                launch_dir_n   = ~launch_dir;
                paddle_cd_n    = 2'd0;
            end else if (state == ST_WIN || state == ST_LOSE) begin
                state_n = ST_START;
            end else if (state == ST_READY) begin
                state_n   = ST_PLAY;
                ball_vx_n = launch_dir ? 5'sd2 : -5'sd2;
                ball_vy_n = 5'sd2; // start by launching downward
                launch_dir_n = ~launch_dir;
                paddle_cd_n = 2'd0;
            end
        end

        // Start screen blink animation (blue/white/red cycling)
        if (frame_start_tick) begin
            if (state == ST_START) begin
                if (start_blink_cnt >= (START_BLINK_DIV - 1)) begin
                    start_blink_cnt_n = 8'd0;
                    if (start_blink_phase == 2'd2)
                        start_blink_phase_n = 2'd0;
                    else
                        start_blink_phase_n = start_blink_phase + 2'd1;
                end else begin
                    start_blink_cnt_n = start_blink_cnt + 8'd1;
                end
            end else begin
                start_blink_cnt_n = 8'd0;
                start_blink_phase_n = 2'd0;
            end
        end

        // Gameplay (movement/physics) tick
        if (game_tick) begin
            if (paddle_cd > 0)
                paddle_cd_n = paddle_cd - 2'd1;

            // Paddle movement (READY/PLAY)
            if (state == ST_READY || state == ST_PLAY) begin
                if (btn_left && !btn_right) begin
                    if (paddle_x > PADDLE_SPEED)
                        paddle_x_n = paddle_x - PADDLE_SPEED;
                    else
                        paddle_x_n = 10'd0;
                end else if (btn_right && !btn_left) begin
                    if (paddle_x + PADDLE_W + PADDLE_SPEED < H_RES)
                        paddle_x_n = paddle_x + PADDLE_SPEED;
                    else
                        paddle_x_n = H_RES - PADDLE_W;
                end
            end

            // READY: center ball and stop it (unless launching this cycle)
            if (state == ST_READY) begin
                ball_x_n = H_RES / 2;
                ball_y_n = V_RES / 2;
                if (!btn_start) begin
                    ball_vx_n = 5'sd0;
                    ball_vy_n = 5'sd0;
                end
            end

            // PLAY: physics + collision
            if (state == ST_PLAY) begin : play_physics
                integer next_x;
                integer next_y;
                integer vx_tmp;
                integer vy_tmp;
                integer prev_x;
                integer prev_y;
                reg [BRICKS_N*2-1:0] bricks_work;
                reg brick_hit;
                integer hit_idx;
                integer brick_x0;
                integer brick_y0;
                integer brick_x1;
                integer brick_y1;
                integer cx;
                integer cy;
                integer dx;
                integer dy;
                integer dist2;
                integer hit_rect_x0;
                integer hit_rect_y0;
                integer hit_rect_x1;
                integer hit_rect_y1;
                integer hit_dx;
                integer hit_dy;
                integer nx;
                integer ny;
                integer hit_x;
                integer seg_w;
                integer seg;
                integer rr;
                integer cc;
                integer idx;
                integer paddle_dir_cmd;

                bricks_work = bricks_lvl;
                brick_hit   = 1'b0;
                hit_idx     = -1;

                vx_tmp = ball_vx;
                vy_tmp = ball_vy;
                prev_x = $signed({1'b0, ball_x});
                prev_y = $signed({1'b0, ball_y});
                next_x = $signed({1'b0, ball_x}) + vx_tmp;
                next_y = $signed({1'b0, ball_y}) + vy_tmp;

                // Current paddle direction command (used for "paddle english")
                paddle_dir_cmd = 0;
                if (btn_left && !btn_right) paddle_dir_cmd = -1;
                else if (btn_right && !btn_left) paddle_dir_cmd = 1;

                // Wall collisions
                if (next_x - BALL_R <= 0) begin
                    next_x = BALL_R;
                    vx_tmp = -vx_tmp;
                end else if (next_x + BALL_R >= (H_RES - 1)) begin
                    next_x = (H_RES - 1) - BALL_R;
                    vx_tmp = -vx_tmp;
                end

                if (next_y - BALL_R <= 0) begin
                    next_y = BALL_R;
                    vy_tmp = -vy_tmp;
                end

                // Bottom (lose life)
                if (next_y + BALL_R >= (V_RES - 1)) begin
                    if (lives > 0)
                        lives_n = lives - 1'b1;

                    if (lives <= 1)
                        state_n = ST_LOSE;
                    else
                        state_n = ST_READY;
                end else begin
                    // Paddle collision (circle vs AABB). Only when moving down, with cooldown.
                    if ((paddle_cd == 0) && (vy_tmp > 0)) begin
                        brick_x0 = $signed({1'b0, paddle_x});
                        brick_x1 = $signed({1'b0, paddle_x}) + PADDLE_W - 1;
                        brick_y0 = PADDLE_Y;
                        brick_y1 = PADDLE_Y + PADDLE_H - 1;

                        cx = clamp_i(next_x, brick_x0, brick_x1);
                        cy = clamp_i(next_y, brick_y0, brick_y1);
                        dx = next_x - cx;
                        dy = next_y - cy;
                        dist2 = dx*dx + dy*dy;

                        if (dist2 <= (BALL_R*BALL_R)) begin
                            // Tangent push-out: place ball just above the paddle.
                            next_y = PADDLE_Y - BALL_R;

                            // Segment-based reflection (hit position -> vx)
                            hit_x = cx - $signed({1'b0, paddle_x}); // 0..PADDLE_W-1
                            seg_w = (PADDLE_W / 5);
                            if (hit_x < seg_w) seg = 0;
                            else if (hit_x < seg_w*2) seg = 1;
                            else if (hit_x < seg_w*3) seg = 2;
                            else if (hit_x < seg_w*4) seg = 3;
                            else seg = 4;

                            case (seg)
                                0: vx_tmp = -3;
                                1: vx_tmp = -2;
                                2: vx_tmp =  0;
                                3: vx_tmp =  2;
                                default: vx_tmp =  3;
                            endcase

                            // Paddle english: add a portion of paddle motion to vx
                            vx_tmp = vx_tmp + paddle_dir_cmd;

                            // Clamp vx to avoid extreme angles
                            if (vx_tmp > VX_MAX) vx_tmp = VX_MAX;
                            else if (vx_tmp < -VX_MAX) vx_tmp = -VX_MAX;

                            // Enforce minimum |vx| (avoid near-vertical ping-pong)
                            if (iabs(vx_tmp) < VX_MIN) begin
                                if (paddle_dir_cmd != 0)
                                    vx_tmp = (paddle_dir_cmd > 0) ? VX_MIN : -VX_MIN;
                                else if (ball_vx != 0)
                                    vx_tmp = ($signed(ball_vx) > 0) ? VX_MIN : -VX_MIN;
                                else
                                    vx_tmp = launch_dir ? VX_MIN : -VX_MIN;
                            end

                            // Ensure the ball goes upward after paddle
                            vy_tmp = -iabs(vy_tmp);
                            if (iabs(vy_tmp) < VY_MIN) vy_tmp = -VY_MIN;

                            paddle_cd_n = PADDLE_CD_FRAMES;
                        end
                    end

                    // Brick collisions (circle vs AABB closest-point test). First-hit policy: process at most one brick per tick.
                    for (rr = 0; rr < BRICK_ROWS; rr = rr + 1) begin
                        for (cc = 0; cc < BRICK_COLS; cc = cc + 1) begin
                            idx = rr*BRICK_COLS + cc;
                            if (!brick_hit && (bricks_work[(idx*2) +: 2] != 2'b00)) begin
                                brick_x0 = BRICK_LEFT + cc*BRICK_PITCH_X;
                                brick_y0 = BRICK_TOP  + rr*BRICK_PITCH_Y;
                                brick_x1 = brick_x0 + BRICK_W - 1;
                                brick_y1 = brick_y0 + BRICK_H - 1;

                                cx = clamp_i(next_x, brick_x0, brick_x1);
                                cy = clamp_i(next_y, brick_y0, brick_y1);
                                dx = next_x - cx;
                                dy = next_y - cy;
                                dist2 = dx*dx + dy*dy;

                                if (dist2 <= (BALL_R*BALL_R)) begin
                                    brick_hit = 1'b1;
                                    hit_idx   = idx;
                                    hit_rect_x0 = brick_x0;
                                    hit_rect_y0 = brick_y0;
                                    hit_rect_x1 = brick_x1;
                                    hit_rect_y1 = brick_y1;
                                    hit_dx = dx;
                                    hit_dy = dy;
                                end
                            end
                        end
                    end

                    if (brick_hit && hit_idx >= 0) begin
                        // Decide reflection axis using overlap direction; tie-break uses previous position for determinism.
                        nx = 0;
                        ny = 0;
                        if (iabs(hit_dx) > iabs(hit_dy)) begin
                            nx = isign(hit_dx);
                            ny = 0;
                        end else if (iabs(hit_dy) > iabs(hit_dx)) begin
                            nx = 0;
                            ny = isign(hit_dy);
                        end else begin
                            // Ambiguous corner / dx==dy: prefer previous-position classification, then deterministic fallback.
                            if ((prev_x >= hit_rect_x0) && (prev_x <= hit_rect_x1)) begin
                                nx = 0;
                                ny = isign(hit_dy);
                                if (ny == 0) ny = (vy_tmp > 0) ? -1 : 1;
                            end else if ((prev_y >= hit_rect_y0) && (prev_y <= hit_rect_y1)) begin
                                nx = isign(hit_dx);
                                if (nx == 0) nx = (vx_tmp > 0) ? -1 : 1;
                                ny = 0;
                            end else begin
                                // Fixed priority fallback: flip vy (stable for course projects).
                                nx = 0;
                                ny = isign(hit_dy);
                                if (ny == 0) ny = (vy_tmp > 0) ? -1 : 1;
                            end
                        end

                        if (nx != 0) vx_tmp = -vx_tmp;
                        if (ny != 0) vy_tmp = -vy_tmp;

                        // Position correction: move the ball to the tangent point to avoid repeated hits.
                        if (nx == -1) next_x = hit_rect_x0 - BALL_R;
                        else if (nx == 1) next_x = hit_rect_x1 + BALL_R;
                        if (ny == -1) next_y = hit_rect_y0 - BALL_R;
                        else if (ny == 1) next_y = hit_rect_y1 + BALL_R;

                        bricks_work[(hit_idx*2) +: 2] = bricks_work[(hit_idx*2) +: 2] - 2'b01;
                        score_n = score + 16'd1;
                    end

                    bricks_lvl_n = bricks_work;

                    // Commit updated ball position/velocity
                    ball_x_n  = next_x[9:0];
                    ball_y_n  = next_y[9:0];
                    ball_vx_n = vx_tmp[4:0];
                    ball_vy_n = vy_tmp[4:0];

                    if (brick_hit && (bricks_work == {BRICKS_N*2{1'b0}}))
                        state_n = ST_WIN;
                end
            end
        end
    end

    always @(posedge clk) begin
        if (!rst_n) begin
            state <= ST_START;

            paddle_x <= (H_RES - PADDLE_W) / 2;
            ball_x   <= H_RES / 2;
            ball_y   <= V_RES / 2;
            ball_vx  <= 5'sd0;
            ball_vy  <= 5'sd0;

            lives <= 2'd1;
            score <= 16'd0;
            bricks_lvl <= init_bricks_lvl(1'b0);
            launch_dir <= 1'b0;
            paddle_cd <= 2'd0;
            start_blink_cnt <= 8'd0;
            start_blink_phase <= 2'd0;
        end else begin
            state        <= state_n;
            paddle_x     <= paddle_x_n;
            ball_x       <= ball_x_n;
            ball_y       <= ball_y_n;
            ball_vx      <= ball_vx_n;
            ball_vy      <= ball_vy_n;
            lives        <= lives_n;
            score        <= score_n;
            bricks_lvl   <= bricks_lvl_n;
            launch_dir   <= launch_dir_n;
            paddle_cd    <= paddle_cd_n;
            start_blink_cnt <= start_blink_cnt_n;
            start_blink_phase <= start_blink_phase_n;
        end
    end

    // ---------------------------------------------------------------------
    // Rendering
    // ---------------------------------------------------------------------
    wire in_paddle =
        (pixel_x >= paddle_x) && (pixel_x < (paddle_x + PADDLE_W)) &&
        (pixel_y >= PADDLE_Y) && (pixel_y < (PADDLE_Y + PADDLE_H));

    // Ball: square in active area (requested)
    wire ball_bbox =
        (pixel_x >= (ball_x - BALL_R)) && (pixel_x <= (ball_x + BALL_R)) &&
        (pixel_y >= (ball_y - BALL_R)) && (pixel_y <= (ball_y + BALL_R));
    wire ball_on = ball_bbox;

    // Brick rendering (single brick lookup)
    wire in_brick_area =
        (pixel_x >= BRICK_LEFT) &&
        (pixel_x < (BRICK_LEFT + BRICK_AREA_W)) &&
        (pixel_y >= BRICK_TOP) &&
        (pixel_y < (BRICK_TOP + (BRICK_ROWS*BRICK_PITCH_Y - BRICK_GAPY)));

    integer px_rel;
    integer py_rel;
    integer col_idx;
    integer row_idx;
    integer col_off;
    integer row_off;
    reg brick_on;
    reg [1:0] brick_lvl_pix;
    integer brick_idx;
    always @(*) begin
        brick_on = 1'b0;
        brick_lvl_pix = 2'b00;
        brick_idx = 0;
        if (in_brick_area) begin
            px_rel = pixel_x - BRICK_LEFT;
            py_rel = pixel_y - BRICK_TOP;

            col_idx = px_rel / BRICK_PITCH_X;
            row_idx = py_rel / BRICK_PITCH_Y;

            col_off = px_rel - (col_idx * BRICK_PITCH_X);
            row_off = py_rel - (row_idx * BRICK_PITCH_Y);

            if ((col_idx >= 0) && (col_idx < BRICK_COLS) &&
                (row_idx >= 0) && (row_idx < BRICK_ROWS) &&
                (col_off < BRICK_W) && (row_off < BRICK_H)) begin
                brick_idx = row_idx*BRICK_COLS + col_idx;
                brick_lvl_pix = bricks_lvl[(brick_idx*2) +: 2];
                if (brick_lvl_pix != 2'b00)
                    brick_on = 1'b1;
            end
        end
    end

    wire end_text_on = (state == ST_WIN) ? win_on : ((state == ST_LOSE) ? lose_on : 1'b0);

    always @(*) begin
        if (!video_on) begin
            vga_r = 4'h0;
            vga_g = 4'h0;
            vga_b = 4'h0;
        end else begin
            // Default background
            vga_r = 4'h0;
            vga_g = 4'h0;
            vga_b = 4'h0;

            if (state == ST_START) begin
                // Blue background
                vga_r = 4'h0;
                vga_g = 4'h0;
                vga_b = 4'h8;
                if (start_text_on) begin
                    case (start_blink_phase)
                        2'd0: begin vga_r = 4'h0; vga_g = 4'h0; vga_b = 4'hF; end // blue
                        2'd1: begin vga_r = 4'hF; vga_g = 4'hF; vga_b = 4'hF; end // white
                        default: begin vga_r = 4'hF; vga_g = 4'h0; vga_b = 4'h0; end // red
                    endcase
                end
            end else if (state == ST_WIN || state == ST_LOSE) begin
                if (end_text_on) begin
                    vga_r = 4'hF;
                    vga_g = 4'hF;
                    vga_b = 4'hF;
                end
            end else begin
                // READY / PLAY: bricks + paddle + ball
                if (brick_on) begin
                    case (brick_lvl_pix)
                        2'b11: begin vga_r = 4'hF; vga_g = 4'hF; vga_b = 4'h0; end // yellow
                        2'b10: begin vga_r = 4'h0; vga_g = 4'h0; vga_b = 4'hF; end // blue
                        2'b01: begin vga_r = 4'hF; vga_g = 4'h0; vga_b = 4'h0; end // red
                        default: begin vga_r = 4'h0; vga_g = 4'h0; vga_b = 4'h0; end
                    endcase
                end
                if (in_paddle) begin
                    vga_r = 4'hF;
                    vga_g = 4'hF;
                    vga_b = 4'hF;
                end
                if (ball_on) begin
                    vga_r = 4'hF;
                    vga_g = 4'hF;
                    vga_b = 4'h0; // yellow square ball
                end
            end
        end
    end

endmodule
