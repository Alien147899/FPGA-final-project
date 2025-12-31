# FPGA Breakout (Brick Ball)



## RTL (4 files)

- `RTL/brickball_game.v` – top-level integration (buttons, VGA, game logic)
- `RTL/vga_controller.v` – VGA timing generator
- `RTL/button_debouncer.v` – button synchronizer + debounce
- `RTL/game_logic.v` – gameplay FSM + motion + collision + rendering

## Simulation (WSL Ubuntu Linux)

- `Sim/run_simulation.sh` – simulation script
- `Sim/DevelopmentBoard.v` – simulation wrapper top
- `Sim/simulator.cpp` – C++ simulator entry (used by the harness)
- `Sim/brickball_game_tb.v` – integration testbench (generates `brickball_game_tb.vcd`)
