`timescale 1ns/1ps

module mac_peripheral_tb;

    logic clk = 1'b0;
    logic rst_n = 1'b0;

    logic        bus_cs = 1'b0;
    logic        bus_we = 1'b0;
    logic [7:0]  bus_addr = '0;
    logic [31:0] bus_wdata = '0;
    logic [31:0] bus_rdata;
    logic        bus_ready;

    logic [31:0] read_value;
    integer timeout_count;

    mac_peripheral dut (
        .clk       (clk),
        .rst_n     (rst_n),
        .bus_cs    (bus_cs),
        .bus_we    (bus_we),
        .bus_addr  (bus_addr),
        .bus_wdata (bus_wdata),
        .bus_rdata (bus_rdata),
        .bus_ready (bus_ready)
    );

    always #5 clk = ~clk;

    task automatic bus_write(
        input logic [7:0]  address,
        input logic [31:0] data
    );
        begin
            @(negedge clk);
            bus_cs    = 1'b1;
            bus_we    = 1'b1;
            bus_addr  = address;
            bus_wdata = data;
            @(posedge clk);
            #1;
            $display("[%0.0f ns] BUS WRITE address=0x%02h data=0x%08h",
                     $realtime, address, data);
            bus_cs    = 1'b0;
            bus_we    = 1'b0;
            bus_addr  = '0;
            bus_wdata = '0;
        end
    endtask

    task automatic bus_read(
        input  logic [7:0] address,
        output logic [31:0] data
    );
        begin
            @(negedge clk);
            bus_cs   = 1'b1;
            bus_we   = 1'b0;
            bus_addr = address;
            #1;
            data = bus_rdata;
            $display("[%0.0f ns] BUS READ  address=0x%02h data=0x%08h",
                     $realtime, address, data);
            @(posedge clk);
            #1;
            bus_cs   = 1'b0;
            bus_addr = '0;
        end
    endtask

    task automatic wait_done;
        begin
            timeout_count = 0;
            read_value = '0;
            $display("[%0.0f ns] Waiting for DONE", $realtime);
            while ((read_value[1] !== 1'b1) && (timeout_count < 20)) begin
                bus_read(8'h24, read_value);
                timeout_count = timeout_count + 1;
            end
            if (read_value[1] !== 1'b1)
                $fatal(1, "Timeout waiting for DONE");
            if (read_value[0] !== 1'b0)
                $fatal(1, "BUSY should be low when DONE is asserted");
            $display("[%0.0f ns] DONE observed after %0d status read(s)",
                     $realtime, timeout_count);
        end
    endtask

    task automatic check_result(input logic signed [31:0] expected);
        begin
            bus_read(8'h28, read_value);
            if ($signed(read_value) !== expected)
                $fatal(1, "RESULT mismatch: got %0d (0x%08h), expected %0d",
                       $signed(read_value), read_value, expected);
            $display("PASS: RESULT is %0d (0x%08h)", $signed(read_value), read_value);
        end
    endtask

    initial begin
        $display("[%0.0f ns] Starting mac_peripheral_tb", $realtime);

        // Reset and check reset status/result.
        $display("[%0.0f ns] Checking reset STATUS and RESULT", $realtime);
        repeat (2) @(negedge clk);
        rst_n = 1'b1;
        bus_read(8'h24, read_value);
        if (read_value !== 32'h0)
            $fatal(1, "STATUS should be zero after reset");
        bus_read(8'h28, read_value);
        if (read_value !== 32'h0)
            $fatal(1, "RESULT should be zero after reset");

        // First dot product: [1,2,3,4] dot [1,2,3,4] = 30.
        $display("[%0.0f ns] Test 1: dot product [1,2,3,4] . [1,2,3,4]", $realtime);
        bus_write(8'h00, 32'd1);
        bus_write(8'h04, 32'd2);
        bus_write(8'h08, 32'd3);
        bus_write(8'h0C, 32'd4);
        bus_write(8'h10, 32'd1);
        bus_write(8'h14, 32'd2);
        bus_write(8'h18, 32'd3);
        bus_write(8'h1C, 32'd4);

        bus_write(8'h20, 32'd1); // START

        // The operation is now in progress. The back-to-back bus transfers
        // below reach the peripheral before the MAC operation can complete.
        $display("[%0.0f ns] Checking BUSY-time input and START writes are ignored",
                 $realtime);
        bus_read(8'h24, read_value);
        if (read_value[0] !== 1'b1)
            $fatal(1, "BUSY was not asserted after START");

        bus_write(8'h00, 32'd99); // Must be ignored while busy.
        bus_write(8'h20, 32'd1);   // Second START must be ignored.

        bus_read(8'h24, read_value);
        if ((read_value[1] !== 1'b1) || (read_value[0] !== 1'b0))
            $fatal(1, "Busy START should be ignored and original operation should complete");
        bus_read(8'h00, read_value);
        if (read_value !== 32'd1)
            $fatal(1, "Input write while BUSY should be ignored");

        wait_done();
        check_result(32'sd30);

        // Reset during a second operation aborts it and clears all registers.
        $display("[%0.0f ns] Reset-abort test: starting a calculation", $realtime);
        bus_write(8'h20, 32'd1);
        bus_read(8'h24, read_value);
        if (read_value[0] !== 1'b1)
            $fatal(1, "BUSY was not asserted before mid-calculation reset");

        $display("[%0.0f ns] Asserting reset while BUSY", $realtime);
        @(negedge clk);
        rst_n = 1'b0;
        repeat (2) @(posedge clk);
        @(negedge clk);
        rst_n = 1'b1;

        bus_read(8'h24, read_value);
        if (read_value !== 32'h0)
            $fatal(1, "STATUS should clear after reset during calculation");
        bus_read(8'h28, read_value);
        if (read_value !== 32'h0)
            $fatal(1, "RESULT should clear after reset during calculation");
        for (int i = 0; i < 4; i++) begin
            bus_read(i * 4, read_value);
            if (read_value !== 32'h0)
                $fatal(1, "Weight register %0d should clear after reset", i);
            bus_read(8'h10 + (i * 4), read_value);
            if (read_value !== 32'h0)
                $fatal(1, "Activation register %0d should clear after reset", i);
        end
        $display("[%0.0f ns] PASS: reset aborted the calculation and cleared all registers",
                 $realtime);

        // A new operation proves inputs can be loaded and calculations restarted.
        // [2,0,-1,3] dot [4,7,5,2] = 8 + 0 - 5 + 6 = 9.
        $display("[%0.0f ns] Test 2: mixed-sign dot product = 9", $realtime);
        bus_write(8'h00, 32'd2);
        bus_write(8'h04, 32'd0);
        bus_write(8'h08, 32'h0000_00FF); // -1 as signed INT8
        bus_write(8'h0C, 32'd3);
        bus_write(8'h10, 32'd4);
        bus_write(8'h14, 32'd7);
        bus_write(8'h18, 32'd5);
        bus_write(8'h1C, 32'd2);

        bus_write(8'h20, 32'd1);
        bus_read(8'h24, read_value);
        if (read_value[1] !== 1'b0)
            $fatal(1, "DONE should clear when a new START is accepted");

        wait_done();
        check_result(32'sd9);

        // INT8 minimum values exercise the full positive accumulator range.
        $display("[%0.0f ns] Test 3: INT8 minimum values, expected result = 65536",
                 $realtime);
        for (int i = 0; i < 4; i++) begin
            bus_write(8'h00 + (i * 4), 32'h0000_0080);
            bus_write(8'h10 + (i * 4), 32'h0000_0080);
        end
        bus_write(8'h20, 32'd1);
        wait_done();
        check_result(32'sd65536);

        // Reset while idle clears status and result.
        $display("[%0.0f ns] Checking reset clears STATUS and RESULT", $realtime);
        rst_n = 1'b0;
        repeat (2) @(negedge clk);
        rst_n = 1'b1;
        bus_read(8'h24, read_value);
        if (read_value !== 32'h0)
            $fatal(1, "STATUS should clear after reset");
        bus_read(8'h28, read_value);
        if (read_value !== 32'h0)
            $fatal(1, "RESULT should clear after reset");

        $display("PASS: all peripheral tests completed successfully");
        $finish;
    end

endmodule
