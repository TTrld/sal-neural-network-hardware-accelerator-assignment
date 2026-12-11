`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 11.12.2026 00:21:50
// Design Name: 
// Module Name: mac_unit_tb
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



module mac_unit_tb;

    localparam int N = 4;
    localparam int ACC_W = 16 + $clog2(N);

    logic clk;
    logic rst_n;
    logic valid_in;
    logic valid_out;

    logic signed [N-1:0][7:0] weights;
    logic signed [N-1:0][7:0] activations;

    logic signed [ACC_W-1:0] dot_product;

    // DUT
    mac_unit #(
        .N(N),
        .ACC_W(ACC_W)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .valid_in(valid_in),
        .weights(weights),
        .activations(activations),
        .valid_out(valid_out),
        .dot_product(dot_product)
    );

    // Clock: 100 MHz
    initial clk = 0;
    always #5 clk = ~clk;

    // ------------------------------------------------
    // TEST TASK
    // ------------------------------------------------

    task automatic run_test(
        input string test_name,
        input logic signed [N-1:0][7:0] w,
        input logic signed [N-1:0][7:0] a
    );

        longint signed expected;

        begin
            expected = 0;

            // Independent reference calculation
            for (int i = 0; i < N; i++) begin
                expected += $signed(w[i]) * $signed(a[i]);
            end

            // Apply inputs
            @(negedge clk);
            weights = w;
            activations = a;
            valid_in = 1'b1;

            // Input accepted at next rising edge
            @(negedge clk);
            valid_in = 1'b0;

            // Wait for the corresponding output
            wait(valid_out === 1'b1);
            #1;

            // Compare result
            if ($signed(dot_product) == expected) begin
                $display(
                    "PASS: %s | Expected = %0d | Actual = %0d",
                    test_name, expected, $signed(dot_product)
                );
            end
            else begin
                $error(
                    "FAIL: %s | Expected = %0d | Actual = %0d",
                    test_name, expected, $signed(dot_product)
                );
            end
        end

    endtask

    // ------------------------------------------------
    // MAIN TEST SEQUENCE
    // ------------------------------------------------

    initial begin

        rst_n = 0;
        valid_in = 0;
        weights = '0;
        activations = '0;

        repeat(3) @(posedge clk);
        @(negedge clk);
        rst_n = 1;

        // Test 1: Normal calculation
        weights[0] = 1;
        weights[1] = 2;
        weights[2] = 3;
        weights[3] = 4;

        activations[0] = 1;
        activations[1] = 2;
        activations[2] = 3;
        activations[3] = 4;

        run_test("Normal calculation", weights, activations);

        // Test 2: Mixed positive and negative values
        weights[0] = -2;
        weights[1] = 3;
        weights[2] = -4;
        weights[3] = 5;

        activations[0] = 3;
        activations[1] = -2;
        activations[2] = 2;
        activations[3] = -1;

        run_test("Mixed signs", weights, activations);

        // Test 3: Zero inputs
        weights = '0;

        run_test("Zero inputs", weights, activations);

        // Test 4: Maximum positive INT8 values
        for (int i = 0; i < N; i++) begin
            weights[i] = 127;
            activations[i] = 127;
        end

        run_test("Maximum positive INT8", weights, activations);

        // Test 5: Minimum negative INT8 values
        for (int i = 0; i < N; i++) begin
            weights[i] = -128;
            activations[i] = -128;
        end

        run_test("Minimum negative INT8", weights, activations);

        // Test 6: Maximum negative products
        for (int i = 0; i < N; i++) begin
            weights[i] = -128;
            activations[i] = 127;
        end

        run_test("Maximum negative products", weights, activations);

        $display("--------------------------------");
        $display("ALL TESTS COMPLETED");
        $display("--------------------------------");

        $finish;
    end

    // Simulation watchdog
    initial begin
        #10000;
    //    $fatal(1, "Simulation timeout!");
    end

endmodule
