	jtag_system u0 (
		.clk_clk                 (<connected-to-clk_clk>),                 //         clk.clk
		.reset_reset_n           (<connected-to-reset_reset_n>),           //       reset.reset_n
		.jtag_uart_0_chipselect  (<connected-to-jtag_uart_0_chipselect>),  // jtag_uart_0.chipselect
		.jtag_uart_0_address     (<connected-to-jtag_uart_0_address>),     //            .address
		.jtag_uart_0_read_n      (<connected-to-jtag_uart_0_read_n>),      //            .read_n
		.jtag_uart_0_readdata    (<connected-to-jtag_uart_0_readdata>),    //            .readdata
		.jtag_uart_0_write_n     (<connected-to-jtag_uart_0_write_n>),     //            .write_n
		.jtag_uart_0_writedata   (<connected-to-jtag_uart_0_writedata>),   //            .writedata
		.jtag_uart_0_waitrequest (<connected-to-jtag_uart_0_waitrequest>)  //            .waitrequest
	);

