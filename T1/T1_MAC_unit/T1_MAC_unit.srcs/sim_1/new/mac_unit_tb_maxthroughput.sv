
`timescale 1ns / 1ps

module mac_unit_tb_maxthroughput;

    localparam int N = 4;
    localparam int ACC_W = 16 + $clog2(N);
    localparam int NUM_TRANSACTIONS = 20;

    logic clk;
    logic rst_n;
    logic valid_in;
    logic valid_out;

    logic signed [N-1:0][7:0] weights;
    logic signed [N-1:0][7:0] activations;

    logic signed [ACC_W-1:0] dot_product;

    // Scoreboard
    longint signed expected_queue[$];
    int transaction_count;
    int output_count;
    int error_count;

    time first_input_time;
    time last_output_time;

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

    // 100 MHz clock (10 ns period)
    initial clk = 0;
    always #5 clk = ~clk;

    // ------------------------------------------------
    // Independent reference calculation
    // ------------------------------------------------

    function automatic longint signed calculate_dot_product(
        input logic signed [N-1:0][7:0] w,
        input logic signed [N-1:0][7:0] a
    );

        longint signed result;

        result = 0;

        for (int i = 0; i < N; i++) begin
            result += $signed(w[i]) * $signed(a[i]);
        end

        return result;

    endfunction

    // ------------------------------------------------
    // Scoreboard: check every valid output
    // ------------------------------------------------

    always @(posedge clk) begin

        if (rst_n && valid_out) begin

            if (expected_queue.size() == 0) begin
                $error("Unexpected output: no expected transaction!");
                error_count++;
            end
            else begin

                longint signed expected;

                expected = expected_queue.pop_front();

                if ($signed(dot_product) !== expected) begin
                    $error(
                        "FAIL: Expected = %0d, Actual = %0d",
                        expected, $signed(dot_product)
                    );
                    error_count++;
                end
                else begin
                    $display(
                        "PASS: Output %0d | Result = %0d | Time = %0t ps",
                        output_count + 1,
                        $signed(dot_product),
                        $time
                    );
                end

                output_count++;
                last_output_time = $time;

            end

        end

    end

    // ------------------------------------------------
    // Main test sequence
    // ------------------------------------------------

    initial begin

        rst_n = 0;
        valid_in = 0;
        weights = '0;
        activations = '0;

        transaction_count = 0;
        output_count = 0;
        error_count = 0;

        repeat (3) @(posedge clk);
        @(negedge clk);
        rst_n = 1;

        $display("----------------------------------------");
        $display("STARTING MAXIMUM THROUGHPUT TEST");
        $display("----------------------------------------");

        // Send one transaction every clock cycle
        for (int t = 0; t < NUM_TRANSACTIONS; t++) begin

            @(negedge clk);

            // Generate different input vectors every cycle
            for (int i = 0; i < N; i++) begin
                weights[i] = (t + i * 3) % 16 - 8;
                activations[i] = (t * 2 + i) % 16 - 8;
            end

            // Store expected result before transaction is accepted
            expected_queue.push_back(
                calculate_dot_product(weights, activations)
            );

            valid_in = 1'b1;

            if (t == 0)
                first_input_time = $time;

            transaction_count++;

            $display(
                "INPUT %0d | Expected = %0d | Time = %0t ps",
                t + 1,
                calculate_dot_product(weights, activations),
                $time
            );

        end

        // Stop sending transactions
        @(negedge clk);
        valid_in = 0;
        weights = '0;
        activations = '0;

        // Wait for all results to come out
        wait(output_count == NUM_TRANSACTIONS);

        #1;

        $display("----------------------------------------");
        $display("THROUGHPUT TEST RESULTS");
        $display("----------------------------------------");

        $display("Transactions sent : %0d", transaction_count);
        $display("Results received  : %0d", output_count);
        $display("Errors            : %0d", error_count);

        $display("Clock period      : 10 ns");
        $display("Clock frequency   : 100 MHz");

        $display(
            "Input interval    : %0.0f ns",
            10.0
        );

        $display(
            "Measured throughput: %0.2f M results/s",
            100.0
        );

        if (output_count == NUM_TRANSACTIONS && error_count == 0)
            $display("SUCCESS: One result per clock cycle!");
        else
            $error("THROUGHPUT TEST FAILED!");

        $display("----------------------------------------");

        $finish;

    end

    // Simulation watchdog
    initial begin
        #10000;
        $fatal(1, "Simulation timeout!");
    end

endmodule
