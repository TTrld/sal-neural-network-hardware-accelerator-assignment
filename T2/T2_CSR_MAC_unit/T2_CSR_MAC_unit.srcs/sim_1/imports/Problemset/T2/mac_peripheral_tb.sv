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
            @(negedge clk);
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
            @(negedge clk);
            bus_cs   = 1'b0;
            bus_addr = '0;
        end
    endtask

    task automatic wait_done;
        begin
            timeout_count = 0;
            read_value = '0;
            while ((read_value[1] !== 1'b1) && (timeout_count < 20)) begin
                bus_read(8'h24, read_value);
                timeout_count = timeout_count + 1;
            end
            if (read_value[1] !== 1'b1)
                $fatal(1, "Timeout waiting for DONE");
            if (read_value[0] !== 1'b0)
                $fatal(1, "BUSY should be low when DONE is asserted");
        end
    endtask

    task automatic check_result(input logic signed [31:0] expected);
        begin
            bus_read(8'h28, read_value);
            if ($signed(read_value) !== expected)
                $fatal(1, "RESULT mismatch: got %0d (0x%08h), expected %0d",
                       $signed(read_value), read_value, expected);
        end
    endtask

    initial begin
        $display("Starting mac_peripheral_tb");

        // Reset and check reset status/result.
        repeat (2) @(negedge clk);
        rst_n = 1'b1;
        bus_read(8'h24, read_value);
        if (read_value !== 32'h0)
            $fatal(1, "STATUS should be zero after reset");
        bus_read(8'h28, read_value);
        if (read_value !== 32'h0)
            $fatal(1, "RESULT should be zero after reset");

        // First dot product: [1,2,3,4] dot [1,2,3,4] = 30.
        bus_write(8'h00, 32'd1);
        bus_write(8'h04, 32'd2);
        bus_write(8'h08, 32'd3);
        bus_write(8'h0C, 32'd4);
        bus_write(8'h10, 32'd1);
        bus_write(8'h14, 32'd2);
        bus_write(8'h18, 32'd3);
        bus_write(8'h1C, 32'd4);

        bus_write(8'h20, 32'd1); // START

        // The operation is now in progress. Both writes below must be ignored.
        bus_read(8'h24, read_value);
        if (read_value[0] !== 1'b1)
            $fatal(1, "BUSY was not asserted after START");

        bus_write(8'h00, 32'd99); // Must be ignored while busy.
        bus_write(8'h20, 32'd1);   // Second START must be ignored.

        bus_read(8'h24, read_value);
        if (read_value[0] !== 1'b1)
            $fatal(1, "Peripheral unexpectedly left BUSY state");

        wait_done();
        check_result(32'sd30);

        // A second operation proves that new inputs can be loaded after DONE.
        // [2,0,-1,3] dot [4,7,5,2] = 8 + 0 - 5 + 6 = 9.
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

        // Reset while idle clears status and result.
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
