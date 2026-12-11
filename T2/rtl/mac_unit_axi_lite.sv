`timescale 1ns / 1ps

module mac_unit_axi_lite #(
    parameter int N = 8,
    parameter int ACC_W = 16 + $clog2(N),
    parameter int ADDR_WIDTH = 8
) (
    input  logic                  s_axi_aclk,
    input  logic                  s_axi_aresetn,

    input  logic [ADDR_WIDTH-1:0] s_axi_awaddr,
    input  logic                  s_axi_awvalid,
    output logic                  s_axi_awready,

    input  logic [31:0]           s_axi_wdata,
    input  logic [3:0]            s_axi_wstrb,
    input  logic                  s_axi_wvalid,
    output logic                  s_axi_wready,

    output logic [1:0]            s_axi_bresp,
    output logic                  s_axi_bvalid,
    input  logic                  s_axi_bready,

    input  logic [ADDR_WIDTH-1:0] s_axi_araddr,
    input  logic                  s_axi_arvalid,
    output logic                  s_axi_arready,

    output logic [31:0]           s_axi_rdata,
    output logic [1:0]            s_axi_rresp,
    output logic                  s_axi_rvalid,
    input  logic                  s_axi_rready
);

    localparam int CONTROL_ADDR = 'h00;
    localparam int STATUS_ADDR = 'h04;
    localparam int WEIGHT_BASE = 'h08;
    localparam int WORDS_PER_VECTOR = (N + 3) / 4;
    localparam int ACTIVATION_BASE = WEIGHT_BASE + 4 * WORDS_PER_VECTOR;
    localparam int RESULT_ADDR = ACTIVATION_BASE + 4 * WORDS_PER_VECTOR;

    localparam logic [1:0] RESP_OKAY = 2'b00;
    localparam logic [1:0] RESP_SLVERR = 2'b10;
    localparam logic [1:0] RESP_DECERR = 2'b11;

    logic aw_pending;
    logic w_pending;
    logic [ADDR_WIDTH-1:0] awaddr_hold;
    logic [31:0] wdata_hold;
    logic [3:0] wstrb_hold;
    logic write_have_aw;
    logic write_have_w;
    logic [ADDR_WIDTH-1:0] write_addr;
    logic [31:0] write_data;
    logic [3:0] write_strobes;
    logic [1:0] write_response;

    logic signed [N-1:0][7:0] weights_reg;
    logic signed [N-1:0][7:0] activations_reg;
    logic signed [ACC_W-1:0] result_reg;
    logic busy_reg;
    logic done_reg;

    logic mac_valid_in;
    logic mac_valid_out;
    logic signed [ACC_W-1:0] mac_dot_product;

    logic [31:0] read_data_next;
    logic [1:0] read_resp_next;
    logic [31:0] result_read_data;

    assign s_axi_awready = s_axi_aresetn && !aw_pending && !s_axi_bvalid;
    assign s_axi_wready = s_axi_aresetn && !w_pending && !s_axi_bvalid;
    assign s_axi_arready = s_axi_aresetn && !s_axi_rvalid;

    generate
        if (ACC_W <= 32) begin : gen_result_sign_extend
            assign result_read_data =
                {{(32-ACC_W){result_reg[ACC_W-1]}}, result_reg};
        end
        else begin : gen_result_truncate
            assign result_read_data = result_reg[31:0];
        end
    endgenerate

    mac_unit #(
        .N(N),
        .ACC_W(ACC_W)
    ) dot_product_engine (
        .clk(s_axi_aclk),
        .rst_n(s_axi_aresetn),
        .valid_in(mac_valid_in),
        .weights(weights_reg),
        .activations(activations_reg),
        .valid_out(mac_valid_out),
        .dot_product(mac_dot_product)
    );

    always_comb begin : read_decode
        integer word_index;
        integer lane_index;

        read_data_next = '0;
        read_resp_next = RESP_DECERR;

        if (s_axi_araddr[1:0] == 2'b00) begin
            if (s_axi_araddr == CONTROL_ADDR) begin
                read_resp_next = RESP_OKAY;
            end
            else if (s_axi_araddr == STATUS_ADDR) begin
                read_resp_next = RESP_OKAY;
                read_data_next[0] = busy_reg;
                read_data_next[1] = done_reg;
            end
            else if (s_axi_araddr == RESULT_ADDR) begin
                read_resp_next = RESP_OKAY;
                read_data_next = result_read_data;
            end
            else if (
                s_axi_araddr >= WEIGHT_BASE &&
                s_axi_araddr < ACTIVATION_BASE
            ) begin
                read_resp_next = RESP_OKAY;
                word_index = (s_axi_araddr - WEIGHT_BASE) >> 2;
                for (int byte_lane = 0; byte_lane < 4; byte_lane++) begin
                    lane_index = word_index * 4 + byte_lane;
                    if (lane_index < N)
                        read_data_next[byte_lane*8 +: 8] = weights_reg[lane_index];
                end
            end
            else if (
                s_axi_araddr >= ACTIVATION_BASE &&
                s_axi_araddr < RESULT_ADDR
            ) begin
                read_resp_next = RESP_OKAY;
                word_index = (s_axi_araddr - ACTIVATION_BASE) >> 2;
                for (int byte_lane = 0; byte_lane < 4; byte_lane++) begin
                    lane_index = word_index * 4 + byte_lane;
                    if (lane_index < N)
                        read_data_next[byte_lane*8 +: 8] =
                            activations_reg[lane_index];
                end
            end
        end
    end

    always_comb begin : write_decode
        write_have_aw = aw_pending || (s_axi_awvalid && s_axi_awready);
        write_have_w = w_pending || (s_axi_wvalid && s_axi_wready);
        write_addr = aw_pending ? awaddr_hold : s_axi_awaddr;
        write_data = w_pending ? wdata_hold : s_axi_wdata;
        write_strobes = w_pending ? wstrb_hold : s_axi_wstrb;
        write_response = RESP_OKAY;

        if (write_have_aw && write_have_w) begin
            if (write_addr[1:0] != 2'b00)
                write_response = RESP_DECERR;
            else if (write_addr == RESULT_ADDR)
                write_response = RESP_SLVERR;
            else if (
                write_addr != CONTROL_ADDR &&
                write_addr != STATUS_ADDR &&
                !(write_addr >= WEIGHT_BASE &&
                  write_addr < ACTIVATION_BASE) &&
                !(write_addr >= ACTIVATION_BASE &&
                  write_addr < RESULT_ADDR)
            )
                write_response = RESP_DECERR;
            else if (
                write_addr == CONTROL_ADDR &&
                write_strobes[0] &&
                write_data[0] &&
                busy_reg
            )
                write_response = RESP_SLVERR;
        end
    end

    always_ff @(posedge s_axi_aclk) begin : axi_write_state
        if (!s_axi_aresetn) begin
            aw_pending <= 1'b0;
            w_pending <= 1'b0;
            awaddr_hold <= '0;
            wdata_hold <= '0;
            wstrb_hold <= '0;
            s_axi_bresp <= RESP_OKAY;
            s_axi_bvalid <= 1'b0;
            weights_reg <= '0;
            activations_reg <= '0;
            result_reg <= '0;
            busy_reg <= 1'b0;
            done_reg <= 1'b0;
            mac_valid_in <= 1'b0;
        end
        else begin
            mac_valid_in <= 1'b0;

            if (s_axi_awvalid && s_axi_awready) begin
                awaddr_hold <= s_axi_awaddr;
                aw_pending <= 1'b1;
            end
            if (s_axi_wvalid && s_axi_wready) begin
                wdata_hold <= s_axi_wdata;
                wstrb_hold <= s_axi_wstrb;
                w_pending <= 1'b1;
            end

            if (s_axi_bvalid && s_axi_bready)
                s_axi_bvalid <= 1'b0;

            if (!s_axi_bvalid && write_have_aw && write_have_w) begin
                s_axi_bresp <= write_response;
                s_axi_bvalid <= 1'b1;
                aw_pending <= 1'b0;
                w_pending <= 1'b0;

                if (write_response == RESP_OKAY) begin
                    if (write_addr == CONTROL_ADDR) begin
                        if (write_strobes[0] && write_data[0]) begin
                            mac_valid_in <= 1'b1;
                            busy_reg <= 1'b1;
                            done_reg <= 1'b0;
                        end
                    end
                    else if (write_addr == STATUS_ADDR) begin
                        if (write_strobes[0] && write_data[1])
                            done_reg <= 1'b0;
                    end
                    else if (
                        write_addr >= WEIGHT_BASE &&
                        write_addr < ACTIVATION_BASE
                    ) begin
                        for (int byte_lane = 0; byte_lane < 4; byte_lane++) begin
                            if (
                                write_strobes[byte_lane] &&
                                (((write_addr - WEIGHT_BASE) >> 2) * 4 +
                                 byte_lane) < N
                            )
                                weights_reg[
                                    ((write_addr - WEIGHT_BASE) >> 2) * 4 +
                                    byte_lane
                                ] <=
                                    write_data[byte_lane*8 +: 8];
                        end
                    end
                    else if (
                        write_addr >= ACTIVATION_BASE &&
                        write_addr < RESULT_ADDR
                    ) begin
                        for (int byte_lane = 0; byte_lane < 4; byte_lane++) begin
                            if (
                                write_strobes[byte_lane] &&
                                (((write_addr - ACTIVATION_BASE) >> 2) * 4 +
                                 byte_lane) < N
                            )
                                activations_reg[
                                    ((write_addr - ACTIVATION_BASE) >> 2) * 4 +
                                    byte_lane
                                ] <=
                                    write_data[byte_lane*8 +: 8];
                        end
                    end
                end
            end

            if (mac_valid_out) begin
                result_reg <= mac_dot_product;
                busy_reg <= 1'b0;
                done_reg <= 1'b1;
            end
        end
    end

    always_ff @(posedge s_axi_aclk) begin
        if (!s_axi_aresetn) begin
            s_axi_rdata <= '0;
            s_axi_rresp <= RESP_OKAY;
            s_axi_rvalid <= 1'b0;
        end
        else begin
            if (s_axi_rvalid && s_axi_rready)
                s_axi_rvalid <= 1'b0;

            if (s_axi_arvalid && s_axi_arready) begin
                s_axi_rdata <= read_data_next;
                s_axi_rresp <= read_resp_next;
                s_axi_rvalid <= 1'b1;
            end
        end
    end

    initial begin
        if (N < 1)
            $fatal(1, "N must be at least 1");
        if (ACC_W < 16 || ACC_W > 32)
            $fatal(1, "ACC_W must be between 16 and 32 for the 32-bit result register");
        if (ADDR_WIDTH < 8)
            $fatal(1, "ADDR_WIDTH must be at least 8");
        if (
            ADDR_WIDTH < 63 &&
            (RESULT_ADDR + 3) >= (64'd1 << ADDR_WIDTH)
        )
            $fatal(1, "CSR register map does not fit in ADDR_WIDTH");
    end

endmodule
