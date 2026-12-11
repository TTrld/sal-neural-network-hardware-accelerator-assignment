`timescale 1ns / 1ps

module mac_unit_axi_lite_tb #(
    parameter int N = 8,
    parameter int ACC_W = 16 + $clog2(N),
    parameter int ADDR_WIDTH = 8,
    parameter string RESULT_FILE = "result.txt"
);

    localparam logic [1:0] RESP_OKAY = 2'b00;
    localparam logic [1:0] RESP_SLVERR = 2'b10;
    localparam logic [1:0] RESP_DECERR = 2'b11;
    localparam int WEIGHT_BASE = 'h08;
    localparam int WORDS_PER_VECTOR = (N + 3) / 4;
    localparam int ACTIVATION_BASE = WEIGHT_BASE + 4 * WORDS_PER_VECTOR;
    localparam int RESULT_ADDR = ACTIVATION_BASE + 4 * WORDS_PER_VECTOR;

    logic aclk;
    logic aresetn;

    logic [ADDR_WIDTH-1:0] s_axi_awaddr;
    logic s_axi_awvalid;
    logic s_axi_awready;
    logic [31:0] s_axi_wdata;
    logic [3:0] s_axi_wstrb;
    logic s_axi_wvalid;
    logic s_axi_wready;
    logic [1:0] s_axi_bresp;
    logic s_axi_bvalid;
    logic s_axi_bready;
    logic [ADDR_WIDTH-1:0] s_axi_araddr;
    logic s_axi_arvalid;
    logic s_axi_arready;
    logic [31:0] s_axi_rdata;
    logic [1:0] s_axi_rresp;
    logic s_axi_rvalid;
    logic s_axi_rready;

    integer report_file;
    logic [1:0] last_bresp;
    logic [31:0] read_value;
    logic [1:0] read_response;
    logic [31:0] status_value;
    logic [31:0] write_word;
    logic [31:0] first_weight_word;
    logic [31:0] expected_result;
    integer lane_index;
    logic saw_done;

    mac_unit_axi_lite #(
        .N(N),
        .ACC_W(ACC_W),
        .ADDR_WIDTH(ADDR_WIDTH)
    ) dut (
        .s_axi_aclk(aclk),
        .s_axi_aresetn(aresetn),
        .s_axi_awaddr(s_axi_awaddr),
        .s_axi_awvalid(s_axi_awvalid),
        .s_axi_awready(s_axi_awready),
        .s_axi_wdata(s_axi_wdata),
        .s_axi_wstrb(s_axi_wstrb),
        .s_axi_wvalid(s_axi_wvalid),
        .s_axi_wready(s_axi_wready),
        .s_axi_bresp(s_axi_bresp),
        .s_axi_bvalid(s_axi_bvalid),
        .s_axi_bready(s_axi_bready),
        .s_axi_araddr(s_axi_araddr),
        .s_axi_arvalid(s_axi_arvalid),
        .s_axi_arready(s_axi_arready),
        .s_axi_rdata(s_axi_rdata),
        .s_axi_rresp(s_axi_rresp),
        .s_axi_rvalid(s_axi_rvalid),
        .s_axi_rready(s_axi_rready)
    );

    initial aclk = 1'b0;
    always #5 aclk = ~aclk;

    task automatic check_condition(
        input logic condition,
        input string description
    );
        if (condition !== 1'b1) begin
            $fdisplay(report_file, "FAIL: %s", description);
            $fclose(report_file);
            $fatal(1, "FAIL: %s", description);
        end
        $fdisplay(report_file, "PASS: %s", description);
    endtask

    task automatic axi_write(
        input logic [ADDR_WIDTH-1:0] address,
        input logic [31:0] data,
        input logic [3:0] strobes,
        input logic address_first,
        output logic [1:0] response
    );
        logic [1:0] held_bresp;
        begin
            if (address_first) begin
                @(negedge aclk);
                s_axi_awaddr = address;
                s_axi_awvalid = 1'b1;
                do @(posedge aclk); while (s_axi_awready !== 1'b1);
                @(negedge aclk);
                s_axi_awvalid = 1'b0;
                repeat (2) @(negedge aclk);

                s_axi_wdata = data;
                s_axi_wstrb = strobes;
                s_axi_wvalid = 1'b1;
                do @(posedge aclk); while (s_axi_wready !== 1'b1);
                @(negedge aclk);
                s_axi_wvalid = 1'b0;
            end
            else begin
                @(negedge aclk);
                s_axi_wdata = data;
                s_axi_wstrb = strobes;
                s_axi_wvalid = 1'b1;
                do @(posedge aclk); while (s_axi_wready !== 1'b1);
                @(negedge aclk);
                s_axi_wvalid = 1'b0;
                repeat (2) @(negedge aclk);

                s_axi_awaddr = address;
                s_axi_awvalid = 1'b1;
                do @(posedge aclk); while (s_axi_awready !== 1'b1);
                @(negedge aclk);
                s_axi_awvalid = 1'b0;
            end

            @(negedge aclk);
            held_bresp = s_axi_bresp;
            repeat (2) begin
                if (s_axi_bvalid !== 1'b1 || s_axi_bresp !== held_bresp)
                    $fatal(1, "Write response changed while BREADY was low");
                @(negedge aclk);
            end
            s_axi_bready = 1'b1;
            do @(posedge aclk); while (s_axi_bvalid !== 1'b1);
            response = s_axi_bresp;
            @(negedge aclk);
            s_axi_bready = 1'b0;
        end
    endtask

    task automatic axi_read(
        input logic [ADDR_WIDTH-1:0] address,
        output logic [31:0] data,
        output logic [1:0] response
    );
        logic [31:0] held_rdata;
        logic [1:0] held_rresp;
        begin
            @(negedge aclk);
            s_axi_araddr = address;
            s_axi_arvalid = 1'b1;
            do @(posedge aclk); while (s_axi_arready !== 1'b1);
            @(negedge aclk);
            s_axi_arvalid = 1'b0;
            held_rdata = s_axi_rdata;
            held_rresp = s_axi_rresp;
            repeat (2) begin
                if (
                    s_axi_rvalid !== 1'b1 ||
                    s_axi_rdata !== held_rdata ||
                    s_axi_rresp !== held_rresp
                )
                    $fatal(1, "Read response changed while RREADY was low");
                @(negedge aclk);
            end
            s_axi_rready = 1'b1;
            do @(posedge aclk); while (s_axi_rvalid !== 1'b1);
            data = s_axi_rdata;
            response = s_axi_rresp;
            @(negedge aclk);
            s_axi_rready = 1'b0;
        end
    endtask

    initial begin
        report_file = $fopen(RESULT_FILE, "w");
        if (report_file == 0)
            $fatal(1, "Could not create result file: %s", RESULT_FILE);
        $fdisplay(report_file, "AXI4-Lite MAC CSR integration test");
        $fdisplay(report_file, "N=%0d ACC_W=%0d", N, ACC_W);

        aresetn = 1'b0;
        s_axi_awaddr = '0;
        s_axi_awvalid = 1'b0;
        s_axi_wdata = '0;
        s_axi_wstrb = '0;
        s_axi_wvalid = 1'b0;
        s_axi_bready = 1'b0;
        s_axi_araddr = '0;
        s_axi_arvalid = 1'b0;
        s_axi_rready = 1'b0;

        repeat (3) @(posedge aclk);
        @(negedge aclk);
        aresetn = 1'b1;

        first_weight_word = '0;
        for (int word_index = 0; word_index < WORDS_PER_VECTOR; word_index++) begin
            write_word = '0;
            for (int byte_lane = 0; byte_lane < 4; byte_lane++) begin
                lane_index = word_index * 4 + byte_lane;
                if (lane_index < N)
                    write_word[byte_lane*8 +: 8] = lane_index + 1;
            end
            if (word_index == 0)
                first_weight_word = write_word;

            axi_write(
                WEIGHT_BASE + 4 * word_index,
                write_word,
                4'hF,
                (word_index % 2) == 0,
                last_bresp
            );
            check_condition(last_bresp == RESP_OKAY, "write packed weight word");
            axi_read(WEIGHT_BASE + 4 * word_index, read_value, read_response);
            check_condition(
                read_response == RESP_OKAY && read_value == write_word,
                "read back packed weight word"
            );

            write_word = '0;
            for (int byte_lane = 0; byte_lane < 4; byte_lane++) begin
                lane_index = word_index * 4 + byte_lane;
                if (lane_index < N)
                    write_word[byte_lane*8 +: 8] = 8'hFF;
            end
            axi_write(
                ACTIVATION_BASE + 4 * word_index,
                write_word,
                4'hF,
                (word_index % 2) != 0,
                last_bresp
            );
            check_condition(last_bresp == RESP_OKAY, "write packed activation word");
        end

        axi_write(WEIGHT_BASE, 32'h000000AA, 4'b0001, 1'b1, last_bresp);
        check_condition(last_bresp == RESP_OKAY, "accept byte-strobed write");
        axi_read(WEIGHT_BASE, read_value, read_response);
        check_condition(
            read_response == RESP_OKAY &&
                read_value == {first_weight_word[31:8], 8'hAA},
            "byte strobe changes only the selected INT8 lane"
        );
        axi_write(WEIGHT_BASE, first_weight_word, 4'hF, 1'b0, last_bresp);
        check_condition(last_bresp == RESP_OKAY, "restore first weight word");

        axi_write('h00, 32'h00000001, 4'h1, 1'b1, last_bresp);
        check_condition(last_bresp == RESP_OKAY, "start dot product");
        expected_result = -((N * (N + 1)) / 2);

        saw_done = 1'b0;
        for (int poll = 0; poll < 20; poll++) begin
            axi_read('h04, status_value, read_response);
            check_condition(read_response == RESP_OKAY, "read status register");
            if (status_value[1]) begin
                saw_done = 1'b1;
                break;
            end
        end
        check_condition(saw_done, "completion status asserts");
        check_condition(!status_value[0], "busy clears after completion");

        axi_read(RESULT_ADDR, read_value, read_response);
        check_condition(
            read_response == RESP_OKAY && read_value == expected_result,
            "result register returns the sign-extended dot product"
        );

        axi_write('h04, 32'h00000002, 4'h1, 1'b0, last_bresp);
        check_condition(last_bresp == RESP_OKAY, "clear sticky done status with write-one-to-clear");
        axi_read('h04, status_value, read_response);
        check_condition(
            read_response == RESP_OKAY && status_value[1:0] == 2'b00,
            "done clears while busy remains low"
        );

        axi_read('hFC, read_value, read_response);
        check_condition(read_response == RESP_DECERR, "unmapped read returns DECERR");
        axi_write(RESULT_ADDR, 32'h0, 4'hF, 1'b1, last_bresp);
        check_condition(last_bresp == RESP_SLVERR, "write to result register returns SLVERR");
        axi_write(WEIGHT_BASE + 1, 32'h0, 4'hF, 1'b0, last_bresp);
        check_condition(last_bresp == RESP_DECERR, "unaligned write returns DECERR");

        $fdisplay(report_file, "OVERALL: PASS");
        $fclose(report_file);
        $display("OVERALL: PASS (N=%0d, ACC_W=%0d)", N, ACC_W);
        $finish;
    end

    initial begin
        #100000;
        $fatal(1, "AXI4-Lite integration test timeout");
    end

endmodule
