
module de10_lite_conv (
    input  wire        MAX10_CLK1_50,
    input  wire [0:0]  KEY,
    output wire [9:0]  LEDR
);

    wire jtag_chipselect;
    wire jtag_address;
    wire jtag_read_n;
    wire [31:0] jtag_readdata;
    wire jtag_write_n;
    wire [31:0] jtag_writedata;
    wire jtag_waitrequest;

    wire busy;
    wire transaction_done;

    wire [3:0] debug_state;
    wire [1:0] debug_rx_count;
    wire debug_conv_busy;
    wire debug_conv_done;

    assign LEDR[3:0] = debug_state;
    assign LEDR[5:4] = debug_rx_count;
    assign LEDR[6] = debug_conv_busy;
    assign LEDR[7] = debug_conv_done;
    assign LEDR[9:8] = 2'b00;

    jtag_system u_jtag_system (
        .clk_clk                 (MAX10_CLK1_50),
        .reset_reset_n           (KEY[0]),

        .jtag_uart_0_chipselect  (jtag_chipselect),
        .jtag_uart_0_address     (jtag_address),
        .jtag_uart_0_read_n      (jtag_read_n),
        .jtag_uart_0_readdata    (jtag_readdata),
        .jtag_uart_0_write_n     (jtag_write_n),
        .jtag_uart_0_writedata   (jtag_writedata),
        .jtag_uart_0_waitrequest (jtag_waitrequest)
    );

    jtag_conv_controller u_controller (
        .clk               (MAX10_CLK1_50),
        .rst_n             (KEY[0]),

        .jtag_chipselect   (jtag_chipselect),
        .jtag_address      (jtag_address),
        .jtag_read_n       (jtag_read_n),
        .jtag_readdata     (jtag_readdata),
        .jtag_write_n      (jtag_write_n),
        .jtag_writedata    (jtag_writedata),
        .jtag_waitrequest  (jtag_waitrequest),

        .busy              (busy),
        .transaction_done  (transaction_done),

        .debug_state       (debug_state),
        .debug_rx_count    (debug_rx_count),
        .debug_conv_busy   (debug_conv_busy),
        .debug_conv_done   (debug_conv_done)
    );

endmodule
