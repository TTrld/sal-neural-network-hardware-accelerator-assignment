`timescale 1ns / 1ps

module mac_unit_vector_tb #(
    parameter int N = 4,
    parameter int ACC_W = 16 + $clog2(N),
    parameter string VECTOR_FILE = "mac_vectors.txt",
    parameter string RESULT_FILE = "result.txt"
);

    logic clk;
    logic rst_n;
    logic valid_in;
    logic valid_out;
    logic signed [N-1:0][7:0] weights;
    logic signed [N-1:0][7:0] activations;
    logic signed [ACC_W-1:0] dot_product;

    integer vector_file;
    integer result_file;
    integer scan_count;
    integer reset_value;
    integer valid_value;
    integer weight_value;
    integer activation_value;
    integer expected_valid;
    longint signed expected_dot_product;
    integer cycle;
    integer cycle_pass;
    integer all_pass;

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

    initial clk = 1'b0;
    always #5 clk = ~clk;

    initial begin
        rst_n = 1'b0;
        valid_in = 1'b0;
        weights = '0;
        activations = '0;
        cycle = 0;
        all_pass = 1;

        @(negedge clk);
        vector_file = $fopen(VECTOR_FILE, "r");
        if (vector_file == 0)
            $fatal(1, "Could not open vector file: %s", VECTOR_FILE);
        result_file = $fopen(RESULT_FILE, "w");
        if (result_file == 0)
            $fatal(1, "Could not create result file: %s", RESULT_FILE);
        $fdisplay(result_file, "MAC unit reference comparison");
        $fdisplay(result_file, "N=%0d ACC_W=%0d", N, ACC_W);
        $fdisplay(
            result_file,
            "Each cycle includes status, reset/valid inputs, lane vectors, expected output, and RTL output."
        );

        while (1) begin
            scan_count = $fscanf(vector_file, "%d %d", reset_value, valid_value);
            if (scan_count == -1)
                break;
            if (scan_count != 2)
                $fatal(1, "Malformed input at cycle %0d", cycle + 1);

            for (int i = 0; i < N; i++) begin
                scan_count = $fscanf(
                    vector_file,
                    "%d %d",
                    weight_value,
                    activation_value
                );
                if (scan_count != 2)
                    $fatal(1, "Malformed lane %0d at cycle %0d", i, cycle + 1);
                weights[i] = weight_value;
                activations[i] = activation_value;
            end

            scan_count = $fscanf(
                vector_file,
                "%d %d",
                expected_valid,
                expected_dot_product
            );
            if (scan_count != 2)
                $fatal(1, "Missing expected output at cycle %0d", cycle + 1);

            rst_n = (reset_value != 0);
            valid_in = (valid_value != 0);

            @(posedge clk);
            #1;
            cycle++;
            cycle_pass = (
                valid_out === expected_valid[0] &&
                $signed(dot_product) === expected_dot_product
            );
            if (!cycle_pass)
                all_pass = 0;

            $fwrite(result_file, "%s cycle=%0d rst_n=%0d valid_in=%0d weights=[",
                cycle_pass ? "PASS" : "FAIL",
                cycle,
                rst_n,
                valid_in
            );
            for (int i = 0; i < N; i++) begin
                if (i != 0) begin
                    $fwrite(result_file, ",");
                end
                $fwrite(result_file, "%0d", $signed(weights[i]));
            end
            $fwrite(result_file, "] activations=[");
            for (int i = 0; i < N; i++) begin
                if (i != 0) begin
                    $fwrite(result_file, ",");
                end
                $fwrite(result_file, "%0d", $signed(activations[i]));
            end
            $fdisplay(
                result_file,
                "] expected_valid=%0d expected_dot=%0d actual_valid=%0b actual_dot=%0d",
                expected_valid,
                expected_dot_product,
                valid_out,
                $signed(dot_product)
            );
            @(negedge clk);
        end

        $fclose(vector_file);
        $fdisplay(
            result_file,
            "OVERALL: %s cycles=%0d N=%0d ACC_W=%0d",
            all_pass ? "PASS" : "FAIL",
            cycle,
            N,
            ACC_W
        );
        $fclose(result_file);
        $display(
            "OVERALL: %s cycles=%0d N=%0d ACC_W=%0d",
            all_pass ? "PASS" : "FAIL",
            cycle,
            N,
            ACC_W
        );
        $finish;
    end

    initial begin
        #10000000;
        $fatal(1, "Simulation timeout");
    end

endmodule
