// =============================================================
// fft_pkg.sv
// Overflow / Saturation Logic block (PDF Section 3, block #4)
// FIX: PDF asks for a SINGLE saturation stage at the final
// output, not an intermediate clip on B*W as well. Using two
// saturation points caused the hardware to throw away magnitude
// information early (on B*W) that the golden reference model
// (which only saturates once, at the very end) still had --
// this was the root cause of the X_bot mismatches seen in
// simulation. Now there is ONE wide-input saturate function,
// called exactly once per output, at the true final stage.
// =============================================================
package fft_pkg;

    // Saturate any wide signed value down to a safe 16-bit
    // signed value. Used ONCE, at the final butterfly output
    // stage only -- never on the intermediate B*W product.
    function automatic logic signed [15:0] saturate32(input logic signed [31:0] val);
        localparam logic signed [31:0] MAXV = 32'sd32767;
        localparam logic signed [31:0] MINV = -32'sd32768;
        begin
            if (val > MAXV)
                saturate32 = 16'sh7FFF;
            else if (val < MINV)
                saturate32 = 16'sh8000;
            else
                saturate32 = val[15:0];
        end
    endfunction

endpackage
