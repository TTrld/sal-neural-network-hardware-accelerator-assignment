`timescale 1ns/1ps

module mac_controller (
    input  logic                clk,
    input  logic                rst_n,
    input  logic                start_request,
    input  logic                mac_valid_out,
    input  logic signed [17:0]  mac_dot_product,

    output logic                mac_valid_in,
    output logic                busy,
    output logic                done,
    output logic signed [17:0]  result
);

    typedef enum logic [1:0] {
        IDLE,
        COMPUTE,
        DONE_STATE
    } state_t;

    state_t state;

    // START is accepted in IDLE or DONE_STATE, but never while COMPUTE.
    always_comb begin
        mac_valid_in = start_request && (state != COMPUTE);
        busy         = (state == COMPUTE);
    end

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            state  <= IDLE;
            done   <= 1'b0;
            result <= '0;
        end else begin
            case (state)
                IDLE: begin
                    if (start_request) begin
                        state <= COMPUTE;
                        done  <= 1'b0;
                    end
                end

                COMPUTE: begin
                    if (mac_valid_out) begin
                        result <= mac_dot_product;
                        done   <= 1'b1;
                        state  <= DONE_STATE;
                    end
                end

                DONE_STATE: begin
                    if (start_request) begin
                        state <= COMPUTE;
                        done  <= 1'b0;
                    end
                end

                default: begin
                    state  <= IDLE;
                    done   <= 1'b0;
                    result <= '0;
                end
            endcase
        end
    end

endmodule
