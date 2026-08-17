module fft_controller (
    input  logic clk,
    input  logic rst,
    input  logic start,

    output logic capture_en,  // high for 1 cycle: latch A,B,W
    output logic mult_en,     // high for 1 cycle: register B*W
    output logic addsub_en,   // high for 1 cycle: register A+/-BW
    output logic sat_en,      // high for 1 cycle: register final output
    output logic busy,
    output logic done
);

    typedef enum logic [2:0] {
        IDLE, MULTIPLY, ADD_SUB, SATURATE, DONE_ST
    } state_t;

    state_t state, next_state;

    // State register
    always_ff @(posedge clk) begin
        if (rst)
            state <= IDLE;
        else
            state <= next_state;
    end

    // Next-state logic 
    always_comb begin
        next_state = state;
        case (state)
            IDLE:      next_state = start ? MULTIPLY : IDLE;
            MULTIPLY:  next_state = ADD_SUB;
            ADD_SUB:   next_state = SATURATE;
            SATURATE:  next_state = DONE_ST;
            DONE_ST:   next_state = IDLE;
            default:   next_state = IDLE;
        endcase
    end

    // Control signal outputs 
    assign capture_en = (state == IDLE) && start;
    assign mult_en     = (state == MULTIPLY);
    assign addsub_en   = (state == ADD_SUB);
    assign sat_en       = (state == SATURATE);
    assign busy         = (state != IDLE);
    assign done          = (state == DONE_ST);

endmodule
