`timescale 1ns/1ps

module mac_peripheral (
    input  logic        clk,
    input  logic        rst_n,

    // Simple zero-wait-state memory-mapped bus.
    input  logic        bus_cs,
    input  logic        bus_we,
    input  logic [7:0]  bus_addr,
    input  logic [31:0] bus_wdata,
    output logic [31:0] bus_rdata,
    output logic        bus_ready
);

    localparam logic [7:0] ADDR_WEIGHT_0 = 8'h00;
    localparam logic [7:0] ADDR_WEIGHT_1 = 8'h04;
    localparam logic [7:0] ADDR_WEIGHT_2 = 8'h08;
    localparam logic [7:0] ADDR_WEIGHT_3 = 8'h0C;
    localparam logic [7:0] ADDR_ACT_0    = 8'h10;
    localparam logic [7:0] ADDR_ACT_1    = 8'h14;
    localparam logic [7:0] ADDR_ACT_2    = 8'h18;
    localparam logic [7:0] ADDR_ACT_3    = 8'h1C;
    localparam logic [7:0] ADDR_CONTROL  = 8'h20;
    localparam logic [7:0] ADDR_STATUS   = 8'h24;
    localparam logic [7:0] ADDR_RESULT   = 8'h28;

    logic signed [7:0] weight_reg [0:3];
    logic signed [7:0] activation_reg [0:3];

    logic signed [3:0][7:0] weights;
    logic signed [3:0][7:0] activations;

    logic start_request;
    logic mac_valid_in;
    logic mac_valid_out;
    logic busy;
    logic done;
    logic signed [17:0] mac_dot_product;
    logic signed [17:0] result_reg;

    integer i;

    assign bus_ready = 1'b1;

    // Pack the scalar input registers for the MAC.
    always_comb begin
        for (int k = 0; k < 4; k++) begin
            weights[k]     = weight_reg[k];
            activations[k] = activation_reg[k];
        end
    end

    // A write of bit 0 = 1 to CONTROL requests a new calculation.
    // The controller accepts it only when not busy.
    assign start_request =
        bus_cs && bus_we &&
        (bus_addr == ADDR_CONTROL) &&
        bus_wdata[0];

    // Input register writes are ignored while the MAC is busy.
    always_ff @(posedge clk) begin
        if (!rst_n) begin
            for (i = 0; i < 4; i++) begin
                weight_reg[i]     <= '0;
                activation_reg[i] <= '0;
            end
        end else if (bus_cs && bus_we && !busy) begin
            case (bus_addr)
                ADDR_WEIGHT_0: weight_reg[0]     <= bus_wdata[7:0];
                ADDR_WEIGHT_1: weight_reg[1]     <= bus_wdata[7:0];
                ADDR_WEIGHT_2: weight_reg[2]     <= bus_wdata[7:0];
                ADDR_WEIGHT_3: weight_reg[3]     <= bus_wdata[7:0];
                ADDR_ACT_0:    activation_reg[0] <= bus_wdata[7:0];
                ADDR_ACT_1:    activation_reg[1] <= bus_wdata[7:0];
                ADDR_ACT_2:    activation_reg[2] <= bus_wdata[7:0];
                ADDR_ACT_3:    activation_reg[3] <= bus_wdata[7:0];
                default: ; // CONTROL and unmapped writes do not alter input registers.
            endcase
        end
    end

    mac_controller u_controller (
        .clk             (clk),
        .rst_n           (rst_n),
        .start_request   (start_request),
        .mac_valid_out   (mac_valid_out),
        .mac_dot_product (mac_dot_product),
        .mac_valid_in    (mac_valid_in),
        .busy            (busy),
        .done            (done),
        .result          (result_reg)
    );

    mac_unit #(.N(4)) u_mac (
        .clk         (clk),
        .rst_n       (rst_n),
        .valid_in    (mac_valid_in),
        .weights     (weights),
        .activations (activations),
        .valid_out   (mac_valid_out),
        .dot_product (mac_dot_product)
    );

    // Combinational, zero-wait-state read path.
    always_comb begin
        bus_rdata = 32'h0000_0000;

        if (bus_cs && !bus_we) begin
            case (bus_addr)
                ADDR_WEIGHT_0: bus_rdata = {{24{weight_reg[0][7]}}, weight_reg[0]};
                ADDR_WEIGHT_1: bus_rdata = {{24{weight_reg[1][7]}}, weight_reg[1]};
                ADDR_WEIGHT_2: bus_rdata = {{24{weight_reg[2][7]}}, weight_reg[2]};
                ADDR_WEIGHT_3: bus_rdata = {{24{weight_reg[3][7]}}, weight_reg[3]};
                ADDR_ACT_0:    bus_rdata = {{24{activation_reg[0][7]}}, activation_reg[0]};
                ADDR_ACT_1:    bus_rdata = {{24{activation_reg[1][7]}}, activation_reg[1]};
                ADDR_ACT_2:    bus_rdata = {{24{activation_reg[2][7]}}, activation_reg[2]};
                ADDR_ACT_3:    bus_rdata = {{24{activation_reg[3][7]}}, activation_reg[3]};
                ADDR_STATUS:  bus_rdata = {30'b0, done, busy};
                ADDR_RESULT:  bus_rdata = {{14{result_reg[17]}}, result_reg};
                ADDR_CONTROL: bus_rdata = 32'h0000_0000;
                default:      bus_rdata = 32'h0000_0000;
            endcase
        end
    end

endmodule
