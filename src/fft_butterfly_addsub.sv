// =============================================================

// "To compute the final cross-additions"
// X_top = A + B*W , X_bot = A - B*W
// =============================================================
module fft_butterfly_addsub (
    input  logic clk,
    input  logic rst,
    input  logic addsub_en,           

    input  logic signed [15:0] a_re,
    input  logic signed [15:0] a_im,
    input  logic signed [23:0] bw_re,
    input  logic signed [23:0] bw_im,

    output logic signed [25:0] xtop_re,
    output logic signed [25:0] xtop_im,
    output logic signed [25:0] xbot_re,
    output logic signed [25:0] xbot_im
);

    logic signed [25:0] xtop_re_w, xtop_im_w, xbot_re_w, xbot_im_w;
    logic signed [25:0] a_re_ext, a_im_ext, bw_re_ext, bw_im_ext;

    always_comb begin
        // sign-extend everything to the common 26-bit width
        // before adding/subtracting -- no data is lost here.
        a_re_ext  = a_re;
        a_im_ext  = a_im;
        bw_re_ext = bw_re;
        bw_im_ext = bw_im;

        xtop_re_w = a_re_ext + bw_re_ext;
        xtop_im_w = a_im_ext + bw_im_ext;
        xbot_re_w = a_re_ext - bw_re_ext;
        xbot_im_w = a_im_ext - bw_im_ext;
    end

    always_ff @(posedge clk) begin
        if (rst) begin
            xtop_re <= '0; xtop_im <= '0;
            xbot_re <= '0; xbot_im <= '0;
        end else if (addsub_en) begin
            xtop_re <= xtop_re_w;
            xtop_im <= xtop_im_w;
            xbot_re <= xbot_re_w;
            xbot_im <= xbot_im_w;
        end
    end

endmodule
