// =============================================================
// fft_butterfly_tb.sv
// Self-checking testbench for fft_butterfly
// Covers PDF Section 4 (self-checking, real-number reference
// model, tolerance-based compare, PASS/FAIL report) and
// Section 5 (all 6 required verification scenarios).
// =============================================================
`timescale 1ns/1ps

module fft_butterfly_tb;

    // ---------------------------------------------------------
    // Parameters
    // ---------------------------------------------------------
    localparam int FRAC_BITS   = 12;     // must match DUT
    localparam int CLK_PERIOD  = 10;
    localparam int NUM_RANDOM  = 300;    // PDF: "hundreds of randomized combinations"
    localparam int TOL_LSB     = 2;      // acceptable quantization-noise margin

    // ---------------------------------------------------------
    // DUT signals
    // ---------------------------------------------------------
    logic clk, rst, start;
    logic signed [15:0] a_re, a_im, b_re, b_im, w_re, w_im;
    logic signed [15:0] x_top_re, x_top_im, x_bot_re, x_bot_im;
    logic busy, done;

    // ---------------------------------------------------------
    // Scoreboard counters
    // ---------------------------------------------------------
    int pass_count = 0;
    int fail_count = 0;

    // ---------------------------------------------------------
    // DUT instantiation
    // ---------------------------------------------------------
    fft_butterfly #(.FRAC_BITS(FRAC_BITS)) dut (
        .clk(clk), .rst(rst), .start(start),
        .a_re(a_re), .a_im(a_im),
        .b_re(b_re), .b_im(b_im),
        .w_re(w_re), .w_im(w_im),
        .x_top_re(x_top_re), .x_top_im(x_top_im),
        .x_bot_re(x_bot_re), .x_bot_im(x_bot_im),
        .busy(busy), .done(done)
    );

    // ---------------------------------------------------------
    // Clock generation
    // ---------------------------------------------------------
    always #(CLK_PERIOD/2) clk = ~clk;

    // ---------------------------------------------------------
    // Fixed-point <-> real conversion helpers
    // ---------------------------------------------------------
    function automatic real fixed_to_real(input logic signed [15:0] val);
        return $itor(val) / (2.0 ** FRAC_BITS);
    endfunction

    // Converts a real value back to Q-format, WITH saturation,
    // so the reference model clips exactly like the hardware does.
    function automatic logic signed [15:0] real_to_fixed_sat(input real val);
        real scaled;
        real max_r, min_r;
        begin
            max_r  = 32767.0;
            min_r  = -32768.0;
            scaled = val * (2.0 ** FRAC_BITS);

            // round to nearest (not truncate) since this is the
            // "ideal" golden answer, not a hardware shortcut
            if (scaled >= 0) scaled = scaled + 0.5;
            else              scaled = scaled - 0.5;

            if (scaled > max_r)       real_to_fixed_sat = 16'sh7FFF;
            else if (scaled < min_r)  real_to_fixed_sat = 16'sh8000;
            else                       real_to_fixed_sat = $rtoi(scaled);
        end
    endfunction

    // ---------------------------------------------------------
    // Golden reference model (uses SystemVerilog real numbers,
    // as required by PDF Section 4)
    // ---------------------------------------------------------
    task automatic compute_expected(
        input  logic signed [15:0] ar, ai, br, bi, wr, wi,
        output logic signed [15:0] exp_top_re, exp_top_im,
        output logic signed [15:0] exp_bot_re, exp_bot_im
    );
        real far, fai, fbr, fbi, fwr, fwi;
        real bw_re, bw_im;
        real xt_re, xt_im, xb_re, xb_im;
        begin
            far = fixed_to_real(ar); fai = fixed_to_real(ai);
            fbr = fixed_to_real(br); fbi = fixed_to_real(bi);
            fwr = fixed_to_real(wr); fwi = fixed_to_real(wi);

            // complex multiply: B * W
            bw_re = (fbr * fwr) - (fbi * fwi);
            bw_im = (fbr * fwi) + (fbi * fwr);

            // butterfly add/sub
            xt_re = far + bw_re;   xt_im = fai + bw_im;
            xb_re = far - bw_re;   xb_im = fai - bw_im;

            exp_top_re = real_to_fixed_sat(xt_re);
            exp_top_im = real_to_fixed_sat(xt_im);
            exp_bot_re = real_to_fixed_sat(xb_re);
            exp_bot_im = real_to_fixed_sat(xb_im);
        end
    endtask

    // ---------------------------------------------------------
    // Tolerance compare
    // ---------------------------------------------------------
    function automatic bit within_tol(input logic signed [15:0] dut_v, exp_v);
        int diff;
        begin
            diff = dut_v - exp_v;
            if (diff < 0) diff = -diff;
            return (diff <= TOL_LSB);
        end
    endfunction

    // ---------------------------------------------------------
    // Drives one operation into the DUT, waits for done,
    // then self-checks against the golden model.
    // ---------------------------------------------------------
    task automatic run_case(
        input logic signed [15:0] ar, ai, br, bi, wr, wi,
        input string test_name
    );
        logic signed [15:0] exp_tr, exp_ti, exp_br, exp_bi;
        bit ok;
        begin
            @(posedge clk);
            a_re <= ar; a_im <= ai;
            b_re <= br; b_im <= bi;
            w_re <= wr; w_im <= wi;
            start <= 1;

            @(posedge clk);
            start <= 0;

            // wait until the FSM reaches DONE_ST
            while (!done) @(posedge clk);

            compute_expected(ar, ai, br, bi, wr, wi, exp_tr, exp_ti, exp_br, exp_bi);

            ok = within_tol(x_top_re, exp_tr) && within_tol(x_top_im, exp_ti) &&
                 within_tol(x_bot_re, exp_br) && within_tol(x_bot_im, exp_bi);

            if (ok) begin
                pass_count++;
            end else begin
                fail_count++;
                $display("[FAIL] %-14s  DUT(top=%0d,%0d bot=%0d,%0d)  EXP(top=%0d,%0d bot=%0d,%0d)",
                          test_name, x_top_re, x_top_im, x_bot_re, x_bot_im,
                          exp_tr, exp_ti, exp_br, exp_bi);
            end

            @(posedge clk); // let the done pulse pass before next case
        end
    endtask

    // ---------------------------------------------------------
    // Main stimulus
    // ---------------------------------------------------------
    initial begin
        clk = 0;
        rst = 1;
        start = 0;
        a_re = 0; a_im = 0; b_re = 0; b_im = 0; w_re = 0; w_im = 0;
        repeat (3) @(posedge clk);
        rst = 0;
        @(posedge clk);

        // ---- Scenario 1: Trivial twiddle W0_N = 1 + j0 ----
        run_case(real_to_fixed_sat(0.25), real_to_fixed_sat(0.15),
                  real_to_fixed_sat(0.30), real_to_fixed_sat(-0.20),
                  real_to_fixed_sat(1.0),  real_to_fixed_sat(0.0),
                  "W0_TRIVIAL");

        // ---- Scenario 2: Trivial twiddle W(N/4)_N = 0 - j1 ----
        run_case(real_to_fixed_sat(0.25), real_to_fixed_sat(0.15),
                  real_to_fixed_sat(0.30), real_to_fixed_sat(-0.20),
                  real_to_fixed_sat(0.0),  real_to_fixed_sat(-1.0),
                  "W_N4_ROTATE");

        // ---- Scenario 3: Zero inputs ----
        run_case(16'sd0, 16'sd0, 16'sd0, 16'sd0,
                  real_to_fixed_sat(0.5), real_to_fixed_sat(0.5),
                  "ZERO_INPUTS");

        // ---- Scenario 4a: Max positive saturation ----
        run_case(real_to_fixed_sat(7.5), real_to_fixed_sat(0.0),
                  real_to_fixed_sat(7.5), real_to_fixed_sat(0.0),
                  real_to_fixed_sat(1.0), real_to_fixed_sat(0.0),
                  "SAT_MAX_POS");

        // ---- Scenario 4b: Min negative saturation ----
        run_case(real_to_fixed_sat(-8.0), real_to_fixed_sat(0.0),
                  real_to_fixed_sat(-8.0), real_to_fixed_sat(0.0),
                  real_to_fixed_sat(1.0),  real_to_fixed_sat(0.0),
                  "SAT_MAX_NEG");

        // ---- Scenario 5: Phase rotation across all 4 quadrants ----
        // A = 0, B = 1 + j0, so X_top = W directly -> checks sign flips
        run_case(16'sd0, 16'sd0, real_to_fixed_sat(1.0), real_to_fixed_sat(0.0),
                  real_to_fixed_sat(0.7071), real_to_fixed_sat(0.7071),
                  "PHASE_Q1_45DEG");

        run_case(16'sd0, 16'sd0, real_to_fixed_sat(1.0), real_to_fixed_sat(0.0),
                  real_to_fixed_sat(-0.7071), real_to_fixed_sat(0.7071),
                  "PHASE_Q2_135DEG");

        run_case(16'sd0, 16'sd0, real_to_fixed_sat(1.0), real_to_fixed_sat(0.0),
                  real_to_fixed_sat(-0.7071), real_to_fixed_sat(-0.7071),
                  "PHASE_Q3_225DEG");

        run_case(16'sd0, 16'sd0, real_to_fixed_sat(1.0), real_to_fixed_sat(0.0),
                  real_to_fixed_sat(0.7071), real_to_fixed_sat(-0.7071),
                  "PHASE_Q4_315DEG");

        // ---- Scenario 6: Hundreds of randomized combinations ----
        // Full 16-bit signed random range on every operand -- this
        // also stresses the saturation logic randomly, not just A/B.
        for (int i = 0; i < NUM_RANDOM; i++) begin
            logic signed [15:0] rar, rai, rbr, rbi, rwr, rwi;
            rar = $random; rai = $random;
            rbr = $random; rbi = $random;
            rwr = $random; rwi = $random;
            run_case(rar, rai, rbr, rbi, rwr, rwi, $sformatf("RAND_%0d", i));
        end

        // ---------------------------------------------------------
        // Final report
        // ---------------------------------------------------------
        $display("=================================================");
        $display("TOTAL TESTS : %0d", pass_count + fail_count);
        $display("PASS        : %0d", pass_count);
        $display("FAIL        : %0d", fail_count);
        if (fail_count == 0)
            $display("RESULT      : PASS");
        else
            $display("RESULT      : FAIL");
        $display("=================================================");

        $finish;
    end

endmodule
