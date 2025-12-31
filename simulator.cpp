#include <GL/glut.h>
#include <thread>
#include <iostream>
#include <atomic>

#include "VDevelopmentBoard.h"

using namespace std;

VDevelopmentBoard* display;
uint64_t main_time = 0;
double sc_time_stamp() {
    return main_time;
}

bool gl_setup_complete = false;

const int ACTIVE_WIDTH = 640;
const int ACTIVE_HEIGHT = 480;

float graphics_buffer[ACTIVE_WIDTH][ACTIVE_HEIGHT][3] = {};
float pixel_w = 2.0 / ACTIVE_WIDTH * 0.8f;
float pixel_h = 2.0 / ACTIVE_HEIGHT * 0.8f;

bool restart_triggered = false;

std::atomic<int> leds_state[5] = { {1}, {1}, {1}, {1}, {1} };

const int WINDOW_WIDTH = 800;
const int WINDOW_HEIGHT = 600;

void drawCircle(float cx, float cy, float r, int num_segments) {
    glBegin(GL_TRIANGLE_FAN);
    for(int i = 0; i < num_segments; i++) {
        float theta = 2.0f * 3.1415926f * float(i) / float(num_segments);
        float x = r * cosf(theta);
        float y = r * sinf(theta);
        glVertex2f(x + cx, y + cy);
    }
    glEnd();
}

void render(void) {
    glClear(GL_COLOR_BUFFER_BIT);
    glColor3f(0.1f, 0.1f, 0.1f);
    glRectf(-1.0f, -1.0f, 1.0f, 1.0f);

    glColor3f(1.0f, 1.0f, 1.0f);
    glRasterPos2f(-0.9f, 0.9f);
    string vga_title = "VGA screen";
    for (char c : vga_title) glutBitmapCharacter(GLUT_BITMAP_9_BY_15, c);
    
    for(int i = 0; i < ACTIVE_WIDTH; i++){
        for(int j = 0; j < ACTIVE_HEIGHT; j++){
            glColor3f(graphics_buffer[i][j][0], graphics_buffer[i][j][1], graphics_buffer[i][j][2]);
            float x1 = (i * pixel_w - 0.8f) * 0.8f;
            float y1 = (-j * pixel_h + 0.6f) * 0.8f+0.3f;
            float x2 = ((i+1) * pixel_w - 0.8f) * 0.8f;
            float y2 = (-(j+1) * pixel_h + 0.6f) * 0.8f+0.3f;
            glRectf(x1, y1, x2, y2);
        }
    }

    glColor3f(0.2f, 0.2f, 0.2f);
    glRectf(-1.0f, -1.0f, 1.0f, -0.8f);

    glColor3f(1.0f, 1.0f, 1.0f);
    glRasterPos2f(-0.9f, -0.85f);
    string led_title = "LED";
    for (char c : led_title) glutBitmapCharacter(GLUT_BITMAP_9_BY_15, c);

    float led_spacing = 1.6f / 6.0f;
    float led_radius = 0.04f;
    
    for(int i = 0; i < 5; i++){
        float x_pos = -0.8f + (i+1) * led_spacing;
        float y_pos = -0.9f;
        
        glColor3f(0.3f, 0.3f, 0.3f);
        drawCircle(x_pos, y_pos, led_radius * 1.2f, 20);
        
        if(leds_state[i] == 0) glColor3f(1.0f, 0.0f, 0.0f);
        else glColor3f(0.1f, 0.0f, 0.0f);
        drawCircle(x_pos, y_pos, led_radius, 20);
        
        glColor3f(1.0f, 1.0f, 1.0f);
        glRasterPos2f(x_pos - 0.01f, y_pos - 0.06f);
        glutBitmapCharacter(GLUT_BITMAP_9_BY_15, '1' + i);
    }
    
    glFlush();
}

void glutTimer(int t) {
    glutPostRedisplay();
    glutTimerFunc(t, glutTimer, t);
}

std::atomic<int> keys[5] = { {0}, {1}, {1}, {1}, {1} };  // reset=0(released), others=1(not pressed)

void keyPressed(unsigned char key, int x, int y) {
    switch(key) {
        case 'a': keys[0] = 1; restart_triggered = true; break;  // Press reset (active high)
        case 's': keys[1] = 0; break;  // Press start (active low)
        case 'd': keys[2] = 0; break;
        case 'f': keys[3] = 0; break;  // Press left (active low)
		case 'g': keys[4] = 0; break;  // Press right (active low)
    }
}
void keyReleased(unsigned char key, int x, int y) {
    switch(key) {
        case 'a': keys[0] = 0; break;  // Release reset
        case 's': keys[1] = 1; break;  // Release start
        case 'd': keys[2] = 1; break;
        case 'f': keys[3] = 1; break;  // Release left
		case 'g': keys[4] = 1; break;  // Release right
    }
}

void graphics_loop(int argc, char** argv) {
    glutInit(&argc, argv);
    glutInitDisplayMode(GLUT_SINGLE);
    glutInitWindowSize(WINDOW_WIDTH, WINDOW_HEIGHT);
    glutInitWindowPosition(100, 100);
    glutCreateWindow("VGA and LED Simulator");
    glutDisplayFunc(render);
    glutSetKeyRepeat(GLUT_KEY_REPEAT_OFF);
    glutKeyboardFunc(keyPressed);
    glutKeyboardUpFunc(keyReleased);
    
    gl_setup_complete = true;
    glutTimerFunc(16, glutTimer, 16);
    glutMainLoop();
}

void apply_input() {
    display->reset = keys[0];
    display->B2 = keys[1];
    display->B3 = keys[2];
    display->B4 = keys[3];
    display->B5 = keys[4];
}

void update_leds(){
    leds_state[0] = display->led1;
    leds_state[1] = display->led2;
    leds_state[2] = display->led3;
    leds_state[3] = display->led4;
    leds_state[4] = display->led5;
}

// *** MODIFICATION START ***
// This function now only advances the clock by one half-cycle (one edge).
// It also evaluates the design after applying inputs.
void half_tick() {
    apply_input();
    display->eval();
    update_leds();
    main_time++;
}
// *** MODIFICATION END ***

void reset() {
    display->reset = 1;  // Assert reset (rst_n = 0 in Verilog)
    display->B2 = 1;
    display->B3 = 1;
    display->B4 = 1;
    display->B5 = 1;
    display->clk = 0;
    
    // Use half_tick for reset sequence
    for(int i = 0; i < 20; i++) {
        display->clk = !display->clk;
        half_tick();
    }

	display->reset = 0;  // Deassert reset (rst_n = 1 in Verilog)
	 
    for(int i = 0; i < ACTIVE_WIDTH; i++) {
        for(int j = 0; j < ACTIVE_HEIGHT; j++) {
            graphics_buffer[i][j][0] = 0.0f;
            graphics_buffer[i][j][1] = 0.0f;
            graphics_buffer[i][j][2] = 0.0f;
        }
    }
	
    keys[0].store(0);  // reset released
    for (int i = 1; i < 5; i++) keys[i].store(1);  // other buttons not pressed
	 
	restart_triggered = false;
}

int main(int argc, char** argv) {
    thread thread(graphics_loop, argc, argv);
    while(!gl_setup_complete);

    Verilated::commandArgs(argc, argv);
    display = new VDevelopmentBoard;
    reset();

    // Main simulation loop
    while (!Verilated::gotFinish()) {
		if (restart_triggered) {
            reset();
        }
		
        // === 50MHz Clock Rising Edge ===
        display->clk = 1;
        half_tick();
        
        // After the rising edge of the 50MHz clock, the internal 25MHz clock
        // in the Verilog model might have just risen. THIS IS THE PERFECT TIME TO SAMPLE.
        if (display->video_on) {
            int x = display->pixel_x;
            int y = display->pixel_y;
            if (x < ACTIVE_WIDTH && y < ACTIVE_HEIGHT) {
                int rgb = display->rgb;
                graphics_buffer[x][y][0] = float((rgb & 0xF000) >> 12) / 15.0f;
                graphics_buffer[x][y][1] = float((rgb & 0x0F00) >> 8)  / 15.0f;
                graphics_buffer[x][y][2] = float((rgb & 0x00F0) >> 4)  / 15.0f;
            }
        }

        // === 50MHz Clock Falling Edge ===
        display->clk = 0;
        half_tick();
    }

    display->final();
    delete display;
    return 0;
}