// =============================================================
// fft_butterfly.sv  (TOP-LEVEL / INTEGRATOR)
// Radix-2 DIT FFT Butterfly Unit
// Instantiates the four separated blocks from PDF Section 3:
//   1. fft_controller      (Controller FSM)
//   2. fft_complex_mult    (Complex Multiplier Datapath)
//   3. fft_butterfly_addsub (Butterfly Adder/Subtractor)
//   4. fft_pkg             (Overflow/Saturation Logic - final stage)
// =================================================================
import fft_pkg::*;

module fft_butterfly #(
    parameter int FRAC_BITS = 12   // Q4.12 default; set to 8 for Q8.8
) (
    input  logic clk,
    input  logic rst,
    input  logic start,

    // Complex Input A
    input  logic signed [15:0] a_re,
    input  logic signed [15:0] a_im,
    // Complex Input B
    input  logic signed [15:0] b_re,
    input  logic signed [15:0] b_im,
    // Complex Twiddle Factor W
    input  logic signed [15:0] w_re,
    input  logic signed [15:0] w_im,

    // Complex Output X_top (A + B*W)
    output logic signed [15:0] x_top_re,
    output logic signed [15:0] x_top_im,
    // Complex Output X_bottom (A - B*W)
    output logic signed [15:0] x_bot_re,
    output logic signed [15:0] x_bot_im,

    // Control Outputs
    output logic busy,
    output logic done
);

    //  Control signals coming from the Controller FSM 
    logic capture_en, mult_en, addsub_en, sat_en;

    fft_controller u_ctrl (
        .clk        (clk),
        .rst        (rst),
        .start      (start),
        .capture_en (capture_en),
        .mult_en    (mult_en),
        .addsub_en  (addsub_en),
        .sat_en     (sat_en),
        .busy       (busy),
        .done       (done)
    );

    // Input capture register (snapshot A,B,W at start)
    logic signed [15:0] a_re_r, a_im_r, b_re_r, b_im_r, w_re_r, w_im_r;

    always_ff @(posedge clk) begin
        if (rst) begin
            a_re_r <= '0; a_im_r <= '0;
            b_re_r <= '0; b_im_r <= '0;
            w_re_r <= '0; w_im_r <= '0;
        end else if (capture_en) begin
            a_re_r <= a_re; a_im_r <= a_im;
            b_re_r <= b_re; b_im_r <= b_im;
            w_re_r <= w_re; w_im_r <= w_im;
        end
    end

    //  Block 2: Complex Multiplier Datapath
    // Widened, UNSATURATED B*W (24-bit) -- see fft_complex_mult fix.
    logic signed [23:0] bw_re, bw_im;

    fft_complex_mult #(.FRAC_BITS(FRAC_BITS)) u_mult (
        .clk     (clk),
        .rst     (rst),
        .mult_en (mult_en),
        .b_re    (b_re_r),
        .b_im    (b_im_r),
        .w_re    (w_re_r),
        .w_im    (w_im_r),
        .bw_re   (bw_re),
        .bw_im   (bw_im)
    );

    //  Block 3: Butterfly Adder/Subtractor
    logic signed [25:0] xtop_re_w, xtop_im_w, xbot_re_w, xbot_im_w;

    fft_butterfly_addsub u_addsub (
        .clk       (clk),
        .rst       (rst),
        .addsub_en (addsub_en),
        .a_re      (a_re_r),
        .a_im      (a_im_r),
        .bw_re     (bw_re),
        .bw_im     (bw_im),
        .xtop_re   (xtop_re_w),
        .xtop_im   (xtop_im_w),
        .xbot_re   (xbot_re_w),
        .xbot_im   (xbot_im_w)
    );

    //  Block 4: Overflow/Saturation Logic (SINGLE final stage)
    always_ff @(posedge clk) begin
        if (rst) begin
            x_top_re <= '0; x_top_im <= '0;
            x_bot_re <= '0; x_bot_im <= '0;
        end else if (sat_en) begin
            x_top_re <= saturate32({{6{xtop_re_w[25]}}, xtop_re_w});
            x_top_im <= saturate32({{6{xtop_im_w[25]}}, xtop_im_w});
            x_bot_re <= saturate32({{6{xbot_re_w[25]}}, xbot_re_w});
            x_bot_im <= saturate32({{6{xbot_im_w[25]}}, xbot_im_w});
        end
    end

endmodule
