
import fft_pkg::*;

module fft_complex_mult #(
    parameter int FRAC_BITS = 12
) (
    input  logic clk,
    input  logic rst,
    input  logic mult_en,             

    input  logic signed [15:0] b_re,
    input  logic signed [15:0] b_im,
    input  logic signed [15:0] w_re,
    input  logic signed [15:0] w_im,


    output logic signed [23:0] bw_re,
    output logic signed [23:0] bw_im
);

    // Four real multipliers (16 x 16 = 32-bit each)
    logic signed [31:0] mult1, mult2, mult3, mult4;

    // Two adders/subtractors 
    logic signed [32:0] bw_re_wide, bw_im_wide;
    logic signed [32:0] bw_re_shifted, bw_im_shifted;

    always_comb begin
        mult1 = b_re * w_re;
        mult2 = b_im * w_im;
        mult3 = b_re * w_im;
        mult4 = b_im * w_re;

        bw_re_wide = mult1 - mult2;   // real part of B*W
        bw_im_wide = mult3 + mult4;   // imag part of B*W

        // Rescale back to the original Q-format
        bw_re_shifted = bw_re_wide >>> FRAC_BITS;
        bw_im_shifted = bw_im_wide >>> FRAC_BITS;
    end

    always_ff @(posedge clk) begin
        if (rst) begin
            bw_re <= '0;
            bw_im <= '0;
        end else if (mult_en) begin
            bw_re <= bw_re_shifted[23:0];
            bw_im <= bw_im_shifted[23:0];
        end
    end

endmodule
