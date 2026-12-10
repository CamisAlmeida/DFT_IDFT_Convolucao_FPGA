
module jtag_system (
	clk_clk,
	reset_reset_n,
	jtag_uart_0_chipselect,
	jtag_uart_0_address,
	jtag_uart_0_read_n,
	jtag_uart_0_readdata,
	jtag_uart_0_write_n,
	jtag_uart_0_writedata,
	jtag_uart_0_waitrequest);	

	input		clk_clk;
	input		reset_reset_n;
	input		jtag_uart_0_chipselect;
	input		jtag_uart_0_address;
	input		jtag_uart_0_read_n;
	output	[31:0]	jtag_uart_0_readdata;
	input		jtag_uart_0_write_n;
	input	[31:0]	jtag_uart_0_writedata;
	output		jtag_uart_0_waitrequest;
endmodule
