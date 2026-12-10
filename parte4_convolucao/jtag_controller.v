
module jtag_controller (
    input wire clk,
    input wire rst,

    output reg jtag_chipselect,
    output reg jtag_address,
    output reg jtag_read_n,
    input wire [31:0] jtag_readdata,
    output reg jtag_write_n,
    output reg [31:0] jtag_writedata,
    input wire jtag_waitrequest,

    output reg load_x,
    output reg [31:0] x_packed,
    output reg start,
    input wire done,
    input wire [55:0] y_packed
);

    localparam S_RX_REQ       = 3'd0;
    localparam S_RX_CAPTURE  = 3'd1;
    localparam S_LOAD        = 3'd2;
    localparam S_START       = 3'd3;
    localparam S_WAIT_DONE   = 3'd4;
    localparam S_CTRL_REQ    = 3'd5;
    localparam S_CTRL_CAPTURE = 3'd6;
    localparam S_TX_WRITE    = 3'd7;

    reg [2:0] state;

    reg [31:0] read_data_reg;
    reg [31:0] rx_shift;

    reg [1:0] rx_count;
    reg [2:0] tx_index;

    // Interface Avalon-MM
    always @(*) begin
        jtag_chipselect = 1'b0;
        jtag_address = 1'b0;
        jtag_read_n = 1'b1;
        jtag_write_n = 1'b1;
        jtag_writedata = 32'b0;

        case (state)

            S_RX_REQ: begin
                jtag_chipselect = 1'b1;
                jtag_address = 1'b0;
                jtag_read_n = 1'b0;
            end

            S_CTRL_REQ: begin
                jtag_chipselect = 1'b1;
                jtag_address = 1'b1;
                jtag_read_n = 1'b0;
            end

            S_TX_WRITE: begin
                jtag_chipselect = 1'b1;
                jtag_address = 1'b0;
                jtag_write_n = 1'b0;

                jtag_writedata = {
                    24'b0,
                    y_packed[tx_index * 8 +: 8]
                };
            end

        endcase
    end

    // Maquina de estados
    always @(posedge clk) begin
        if (rst) begin
            state <= S_RX_REQ;

            read_data_reg <= 32'b0;
            rx_shift <= 32'b0;

            rx_count <= 2'b0;
            tx_index <= 3'b0;

            x_packed <= 32'b0;

            load_x <= 1'b0;
            start <= 1'b0;

        end else begin

            load_x <= 1'b0;
            start <= 1'b0;

            case (state)

                S_RX_REQ: begin
                    if (!jtag_waitrequest) begin
                        read_data_reg <= jtag_readdata;
                        state <= S_RX_CAPTURE;
                    end
                end

                S_RX_CAPTURE: begin
                    if (read_data_reg[15]) begin

                        rx_shift <= {
                            read_data_reg[7:0],
                            rx_shift[31:8]
                        };

                        if (rx_count == 2'd3) begin
                            x_packed <= {
                                read_data_reg[7:0],
                                rx_shift[31:8]
                            };

                            rx_count <= 2'b0;
                            state <= S_LOAD;

                        end else begin
                            rx_count <= rx_count + 1'b1;
                            state <= S_RX_REQ;
                        end

                    end else begin
                        state <= S_RX_REQ;
                    end
                end

                S_LOAD: begin
                    load_x <= 1'b1;
                    state <= S_START;
                end

                S_START: begin
                    start <= 1'b1;
                    state <= S_WAIT_DONE;
                end

                S_WAIT_DONE: begin
                    if (done) begin
                        tx_index <= 3'b0;
                        state <= S_CTRL_REQ;
                    end
                end

                S_CTRL_REQ: begin
                    if (!jtag_waitrequest) begin
                        read_data_reg <= jtag_readdata;
                        state <= S_CTRL_CAPTURE;
                    end
                end

                S_CTRL_CAPTURE: begin
                    if (|read_data_reg[31:16]) begin
                        state <= S_TX_WRITE;
                    end else begin
                        state <= S_CTRL_REQ;
                    end
                end

                S_TX_WRITE: begin
                    if (!jtag_waitrequest) begin

                        if (tx_index == 3'd6) begin
                            tx_index <= 3'b0;

                            rx_shift <= 32'b0;
                            rx_count <= 2'b0;

                            state <= S_RX_REQ;

                        end else begin
                            tx_index <= tx_index + 1'b1;
                            state <= S_CTRL_REQ;
                        end

                    end
                end

                default: begin
                    state <= S_RX_REQ;
                end

            endcase
        end
    end

endmodule
