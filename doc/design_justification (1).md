# Design Justification: Radix-2 DIT FFT Butterfly Unit

## 1. Diagrams Before Code
The datapath block diagram and the controller FSM state diagram were both drawn before any RTL was written. The butterfly needs several stages — four multipliers, two adders to form B×W, two more adders for the final outputs, and a saturation stage — so planning this on paper first made it clear how every signal should connect. Each RTL module was then written to match one labeled block from the diagram directly, which avoided wiring mistakes and made the first version of the code simulate correctly.

## 2. Sequential FSM Instead of Fully-Pipelined
A sequential, multi-cycle FSM (IDLE, MULTIPLY, ADD_SUB, SATURATE, DONE) was chosen over a fully-pipelined design. In this design only one operation runs at a time, so the FSM state alone tells you which stage is active on the waveform, making debugging fast and direct. A pipelined design would process operations faster, but multiple stages would overlap and be harder to trace. Since correctness mattered more than speed for a two-day project, sequential was the safer choice. Each operation takes exactly 4 clock cycles from start to done.

## 3. Splitting the RTL Into Separate Modules
The design was split into a controller (FSM only), a complex multiplier, a butterfly adder/subtractor, and a shared saturation function, instead of one large file. The controller contains no arithmetic, and the arithmetic modules do not know the FSM state — they only respond to enable pulses. This clean separation, required by the project brief, made it much faster to isolate which block was wrong when a bug was later found during verification.

## 4. Choosing Q4.12 Fixed-Point Format
16-bit signed Q4.12 was used for all real and imaginary values, giving roughly a −8.0 to +7.9998 range with fine precision. Q4.12 was chosen over Q8.8 because twiddle factors and typical signal samples are small in magnitude, close to the unit circle, so extra fractional bits matter more than extra integer range. The number of fractional bits was kept as a parameter in the RTL, so the same code can switch to Q8.8 later without changing any arithmetic logic.

## 5. Saturating Only Once, at the Final Output
The first working version saturated the B×W product early inside the multiplier, then saturated the final result again at the output — two clipping points. This caused 278 of 309 test cases to fail, mostly on X_bottom, because clipping B×W early threw away magnitude before it was combined with A, which no longer matched the reference model's math. The fix was to widen the intermediate signals and saturate only once, at the true final stage, matching the golden model exactly. After this fix, all 309 test cases passed.

## 6. Verification Approach and Result
A self-checking testbench computes each expected result independently using real-number arithmetic, converts it back to Q4.12 with rounding, and compares it to the DUT output with a ±2 LSB tolerance for truncation-versus-rounding differences. It covers all six required scenarios: trivial twiddle W⁰=1+j0, trivial twiddle W^(N/4)=0−j1, zero inputs, maximum and minimum saturation, phase rotation across all four quadrants, and 300 randomized operand combinations. The final simulation run reported 309 out of 309 tests passing, with zero failures, confirmed in both the transcript summary and the waveform's live pass counter.
