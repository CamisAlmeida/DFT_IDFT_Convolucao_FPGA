
module fpga_top (
    input wire MAX10_CLK1_50,
    input wire [1:0] KEY
);

    // Reset ativo em nivel alto para os modulos internos
    wire rst;
    assign rst = ~KEY[0];

    // Interface Avalon-MM
    wire        jtag_chipselect;
    wire        jtag_address;
    wire        jtag_read_n;
    wire [31:0] jtag_readdata;
    wire        jtag_write_n;
    wire [31:0] jtag_writedata;
    wire        jtag_waitrequest;

    // Interface com a convolucao
    wire        load_x;
    wire [31:0] x_packed;
    wire        start;
    wire        done;
    wire [55:0] y_packed;

    // Sistema JTAG UART gerado pelo Platform Designer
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

    // Controlador de comunicacao
    jtag_controller u_jtag_controller (
        .clk                (MAX10_CLK1_50),
        .rst                (rst),

        .jtag_chipselect    (jtag_chipselect),
        .jtag_address       (jtag_address),
        .jtag_read_n        (jtag_read_n),
        .jtag_readdata      (jtag_readdata),
        .jtag_write_n       (jtag_write_n),
        .jtag_writedata     (jtag_writedata),
        .jtag_waitrequest   (jtag_waitrequest),

        .load_x             (load_x),
        .x_packed           (x_packed),
        .start              (start),
        .done               (done),
        .y_packed           (y_packed)
    );

    // Modulo de convolucao FFT
    convolucao_fft_top u_convolucao (
        .clk        (MAX10_CLK1_50),
        .rst        (rst),
        .load_x     (load_x),
        .x_packed   (x_packed),
        .start      (start),
        .done       (done),
        .y_packed   (y_packed)
    );

endmodule
