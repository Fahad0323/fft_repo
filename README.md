# Radix-2 DIT FFT Butterfly Unit

A SystemVerilog implementation of a Radix-2 Decimation-in-Time (DIT) FFT Butterfly unit,
built for a 2-day RTL design and verification project.

## What This Project Does

The butterfly unit is the core building block of the FFT algorithm. It takes two complex
numbers (`A` and `B`) and a complex twiddle factor (`W`), and computes:

```
X_top    = A + (B x W)
X_bottom = A - (B x W)
```

All values are 16-bit signed fixed-point numbers in Q4.12 format (1 sign bit, 3 integer
bits, 12 fraction bits), giving a range of about -8.0 to +7.9998.

## Repository Structure

```
.
├── src/     RTL design files (the actual hardware)
├── verif/   Self-checking testbench
├── doc/     Design diagrams, waveforms, and reports
└── README.md
```

### src/ — RTL Design

| File | What It Does |
|---|---|
| `fft_butterfly.sv` | Top-level module. Connects all the blocks below and holds the single final saturation stage. |
| `fft_controller.sv` | Controller FSM only. No arithmetic — just generates enable pulses for each stage. |
| `fft_complex_mult.sv` | Complex multiplier. Computes B x W using four real multipliers and two adders. |
| `fft_butterfly_addsub.sv` | Computes A + (B x W) and A - (B x W). |
| `fft_pkg.sv` | Shared saturation function, used once at the final output stage. |

### verif/ — Verification

| File | What It Does |
|---|---|
| `fft_butterfly_tb.sv` | Self-checking testbench. Runs 309 test cases and reports PASS/FAIL automatically. |

### doc/ — Documentation

| File | What It Is |
|---|---|
| `fftdatapath.drawio` / `fftdatapath_drawio.png` | Datapath block diagram |
| `FFTFSM.drawio` / `FFTFSM_drawio.png` | Controller FSM state diagram |
| `waveform.png` | Simulation waveform showing test cases running and passing |
| `summary_report.txt` | Final simulation transcript (309/309 PASS) |
| `design_justification.docx` | Explanation of the design choices made |
| `FFT_Butterfly_2_Day_Project.pdf` | Original project specification |

## The FSM (Controller)

The controller moves through 5 states, taking exactly 4 clock cycles per operation:

```
IDLE --(start=1)--> MULTIPLY --> ADD_SUB --> SATURATE --> DONE --(back to)--> IDLE
```

- **IDLE** — waiting for `start`
- **MULTIPLY** — computes B x W
- **ADD_SUB** — computes A + BW and A - BW
- **SATURATE** — clips the result to the safe 16-bit range if it overflowed
- **DONE** — `done` is high for one cycle, result is ready

## Verification Approach

The testbench is **self-checking**: for every test case, it computes an answer two
different ways and compares them.

1. **DUT (hardware) result** — the actual fixed-point circuit is given inputs, `start`
   is pulsed, and the testbench waits for `done`.
2. **Golden model result** — the same calculation is done independently using
   SystemVerilog `real` numbers (full floating-point precision, no fixed-point limits),
   then converted back into Q4.12 with proper rounding and saturation.
3. **Compare** — the two results are compared with a tolerance of **±2 LSB** (Least
   Significant Bit). This small tolerance exists because the hardware truncates during
   an internal rescale step, while the golden model rounds — this creates a tiny,
   expected difference that is not a functional bug. Anything larger than 2 LSB is
   treated as a real failure.

If all 4 outputs (`x_top_re`, `x_top_im`, `x_bot_re`, `x_bot_im`) are within tolerance,
the test passes; otherwise it fails and the exact mismatch is printed.

### The 6 Required Test Scenarios

| # | Scenario | What It Checks |
|---|---|---|
| 1 | Trivial twiddle `W = 1 + j0` | Pure addition/subtraction, no rotation |
| 2 | Trivial twiddle `W = 0 - j1` | Pure imaginary-axis rotation |
| 3 | Zero inputs (`A = 0`, `B = 0`) | Output should be exactly zero |
| 4 | Max/min saturation | Values large enough to force clipping to ±32767/-32768 |
| 5 | Phase rotation, all 4 quadrants | Real/imaginary signs flip correctly at 45°, 135°, 225°, 315° |
| 6 | 300 randomized operand combinations | Full-range random stress testing |

Total: **309 test cases**, all passing (see `doc/summary_report.txt`).

## How to Run the Simulation (QuestaSim / ModelSim on Linux)

Compile the files in this exact order — `fft_pkg.sv` must be compiled first because two
other files import it, and the testbench must be compiled last because it instantiates
the top-level module:

```bash
vlib work
vmap work work

vlog src/fft_pkg.sv
vlog src/fft_controller.sv
vlog src/fft_complex_mult.sv
vlog src/fft_butterfly_addsub.sv
vlog src/fft_butterfly.sv
vlog verif/fft_butterfly_tb.sv

vsim -voptargs=+acc work.fft_butterfly_tb -c -do "run -all; quit"
```

Or, to see the waveform in the GUI instead of running headless, drop the `-c` flag and
`-do` script, then inside the QuestaSim console:

```tcl
add wave -position insertpoint sim:/fft_butterfly_tb/*
run -all
```

### Expected Output

```
=================================================
TOTAL TESTS : 309
PASS        : 309
FAIL        : 0
RESULT      : PASS
=================================================
```

## Design Decisions

A short summary — full reasoning is in `doc/design_justification.docx`:

- **Sequential FSM**, not fully-pipelined, chosen for easier debugging within the
  project timeframe. Each operation takes 4 clock cycles.
- **Four separate modules** (controller, multiplier, adder/subtractor, saturation) with
  a clean split between control logic and arithmetic logic.
- **Q4.12 fixed-point format**, chosen over Q8.8 because twiddle factors and typical
  signal samples are small in magnitude, so extra fractional precision matters more
  than extra integer range.
- **Saturation happens exactly once**, at the final output stage only. An earlier
  version saturated the B×W product early as well, which caused 278 out of 309 tests to
  fail because it discarded magnitude information the reference model still had. Moving
  to a single final saturation point fixed this completely.
