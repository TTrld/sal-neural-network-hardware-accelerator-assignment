`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 10.12.2026 22:58:32
// Design Name: 
// Module Name: mac_unit
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


module mac_unit #(

    parameter int N = 4,//defines the length of the input vectors == multiplications performed by the MAC unit.
    parameter int ACC_W = 16 + $clog2(N) //defines the width of the accumulator and final output
)(
    input  logic clk,
    input  logic rst_n,

    input  logic valid_in,

    // Packed arrays of signed INT8 values
    input  logic signed [N-1:0][7:0] weights,
    input  logic signed [N-1:0][7:0] activations,

    output logic valid_out,
    output logic signed [ACC_W-1:0] dot_product
);

    // Number of levels required by the adder tree
    localparam int LEVELS = (N > 1) ? $clog2(N) : 0;
    localparam int PAD_N = 2**LEVELS;

    // Stage 1: registered multiplication results
    logic signed [15:0] product_reg [0:PAD_N-1];

    // Adder tree pipeline
    logic signed [ACC_W-1:0] tree [0:LEVELS][0:PAD_N-1];

    // Valid pipeline
    logic [0:LEVELS] valid_pipe;

    // ------------------------------------------------
    // STAGE 1: PARALLEL MULTIPLICATION
    // ------------------------------------------------

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            for (int i = 0; i < PAD_N; i++) begin
                product_reg[i] <= '0;
            end
            valid_pipe[0] <= 1'b0;
        end
        else begin
            valid_pipe[0] <= valid_in;

            for (int i = 0; i < PAD_N; i++) begin
                if (i < N)
                    product_reg[i] <=
                        $signed(weights[i]) *
                        $signed(activations[i]);
                else
                    product_reg[i] <= '0;
            end
        end
    end

    // ------------------------------------------------
    // Connect multiplication results to tree level 0
    // ------------------------------------------------

    generate
        for (genvar i = 0; i < PAD_N; i++) begin : gen_tree_input

            if (i < N) begin
                assign tree[0][i] =
                    {{(ACC_W-16){product_reg[i][15]}},
                      product_reg[i]};
            end
            else begin
                assign tree[0][i] = '0;
            end

        end
    endgenerate

    // ------------------------------------------------
    // STAGE 2+: PIPELINED BALANCED ADDER TREE
    // ------------------------------------------------

    generate
        for (genvar level = 1;
             level <= LEVELS;
             level++) begin : gen_tree_level

            for (genvar j = 0;
                 j < (PAD_N >> level);
                 j++) begin : gen_adder

                always_ff @(posedge clk) begin
                    if (!rst_n) begin
                        tree[level][j] <= '0;
                    end
                    else begin
                        tree[level][j] <=
                            tree[level-1][2*j] +
                            tree[level-1][2*j+1];
                    end
                end

            end
        end
    endgenerate

    // ------------------------------------------------
    // VALID SIGNAL PIPELINE
    // ------------------------------------------------

    generate
        for (genvar level = 1;
             level <= LEVELS;
             level++) begin : gen_valid

            always_ff @(posedge clk) begin
                if (!rst_n)
                    valid_pipe[level] <= 1'b0;
                else
                    valid_pipe[level] <= valid_pipe[level-1];
            end

        end
    endgenerate

    // ------------------------------------------------
    // OUTPUT
    // ------------------------------------------------

    assign dot_product = tree[LEVELS][0];
    assign valid_out = valid_pipe[LEVELS];

endmodule
