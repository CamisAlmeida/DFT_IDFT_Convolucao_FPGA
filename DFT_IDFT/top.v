
/**
Top-level (DE10-Lite): terminal serial -> DFT / IDFT -> terminal serial

  UART_RX -> uart_rx -> cmd_parser -> input_buffer -> ctrl_fsm -> dft8_core_q / idft8_core_q
                                                           \-> result_formatter -> uart_tx -> UART_TX

Entrada (uma linha por vetor, ver cmd_parser.v):
  F w0 w1<ENTER>                        DFT
  I w0 w1 w2 w3 w4 w5 w6 w7<ENTER>      IDFT

Saída (uma linha, hex minúsculo, 8 dígitos por palavra, terminada em \r\n):
  DFT : 8 palavras = {Xr1,Xr0} {Xr3,Xr2} {Xr5,Xr4} {Xr7,Xr6} {Xi1,Xi0} ... {Xi7,Xi6}
        (mesmo empacotamento da entrada da IDFT: basta colocar "I " na frente
         para devolver a linha à IDFT)
  IDFT: 4 palavras = {z1,z0} {z3,z2} {z5,z4} {z7,z6}   (z[n] com 16 bits, complemento de dois)

Os núcleos trabalham em Q17.14 (32 bits). O console continua em inteiros de 16 bits:
adaptadores na entrada (valor << 14) e na saída (arredonda e >>> 14).

LEDR[0] = processando, LEDR[1] = erro de comando/UART (~170 ms), LEDR[2] = vetor carregado.
KEY0 = reset (ativo em nível baixo).
**/

module top (CLOCK_50, KEY0, UART_RX, UART_TX, LEDR);

	parameter CLK_HZ = 50_000_000;
	parameter BAUD   = 115200;

	input        CLOCK_50, KEY0, UART_RX;
	output       UART_TX;
	output [2:0] LEDR;

	wire clk   = CLOCK_50;
	wire rst_n = KEY0;

	// UART RX + parser + buffer
	wire [7:0]  rx_data;
	wire        rx_valid, rx_ferr;
	wire        cmd_idft, word_valid, frame_done, frame_err;
	wire [31:0] word_data;
	wire [2:0]  word_idx;
	wire [127:0] x_bus, Zr_bus, Zi_bus;
	wire        loaded_dft, loaded_idft;

	uart_rx #(CLK_HZ, BAUD) u_rx(.clk(clk), .rst_n(rst_n), .rx_in(UART_RX),
	                             .data(rx_data), .valid(rx_valid), .frame_err(rx_ferr));

	cmd_parser u_parser(.clk(clk), .rst_n(rst_n), .rx_data(rx_data), .rx_valid(rx_valid),
	                    .cmd_idft(cmd_idft), .word_valid(word_valid), .word_data(word_data),
	                    .word_idx(word_idx), .frame_done(frame_done), .frame_err(frame_err));

	wire buf_clear;
	input_buffer u_buf(.clk(clk), .rst_n(rst_n), .clear(buf_clear),
	                   .cmd_idft(cmd_idft), .word_valid(word_valid), .word_data(word_data),
	                   .word_idx(word_idx), .frame_done(frame_done), .frame_err(frame_err),
	                   .x_bus(x_bus), .Zr_bus(Zr_bus), .Zi_bus(Zi_bus),
	                   .loaded_dft(loaded_dft), .loaded_idft(loaded_idft));

	// núcleos
	wire dft_start, idft_start, dft_ready, idft_ready, dft_done, idft_done, dft_valid, idft_valid;


	// núcleos Q17.14 (32 bits) + adaptadores para o console (16 bits) 
	wire [127:0] Xr_bus, Xi_bus, z_bus;                 // continuam 16 bits (formatter não muda)
	wire [255:0] xq_bus, Zrq_bus, Ziq_bus;              // entradas dos núcleos, Q17.14
	wire [255:0] Xrq_bus, Xiq_bus, zq_bus, resq_bus;    // saídas dos núcleos, Q17.14

	genvar g;
	generate
		for (g = 0; g < 8; g = g + 1) begin : g_ad
			// entrada: inteiro de 16 bits -> Q17.14  (valor * 2^14)
			assign xq_bus [g*32 +: 32] = {{2{x_bus [g*16+15]}}, x_bus [g*16 +: 16], 14'd0};
			assign Zrq_bus[g*32 +: 32] = {{2{Zr_bus[g*16+15]}}, Zr_bus[g*16 +: 16], 14'd0};
			assign Ziq_bus[g*32 +: 32] = {{2{Zi_bus[g*16+15]}}, Zi_bus[g*16 +: 16], 14'd0};

			// saída: Q17.14 -> inteiro de 16 bits, arredondado para o mais próximo
			wire signed [31:0] a_xr = Xrq_bus[g*32 +: 32];
			wire signed [31:0] a_xi = Xiq_bus[g*32 +: 32];
			wire signed [31:0] a_z  = zq_bus [g*32 +: 32];
			wire signed [31:0] r_xr = (a_xr + 32'sd8192) >>> 14;
			wire signed [31:0] r_xi = (a_xi + 32'sd8192) >>> 14;
			wire signed [31:0] r_z  = (a_z  + 32'sd8192) >>> 14;
			assign Xr_bus[g*16 +: 16] = r_xr[15:0];
			assign Xi_bus[g*16 +: 16] = r_xi[15:0];
			assign z_bus [g*16 +: 16] = r_z [15:0];
		end
	endgenerate

	dft8_core_q  #(32) u_dft (.clk(clk), .rst_n(rst_n), .start(dft_start), .x_bus(xq_bus),
	                          .ready(dft_ready), .done(dft_done), .valid(dft_valid),
	                          .Xr_bus(Xrq_bus), .Xi_bus(Xiq_bus));

	idft8_core_q #(32) u_idft(.clk(clk), .rst_n(rst_n), .start(idft_start),
	                          .Zr_bus(Zrq_bus), .Zi_bus(Ziq_bus),
	                          .ready(idft_ready), .done(idft_done), .valid(idft_valid),
	                          .z_bus(zq_bus), .res_bus(resq_bus));

	// controle
	wire fmt_start, fmt_done, fmt_busy, sel_idft, ctrl_busy;

	ctrl_fsm u_ctrl(.clk(clk), .rst_n(rst_n),
	                .loaded_dft(loaded_dft), .loaded_idft(loaded_idft),
	                .dft_ready(dft_ready), .idft_ready(idft_ready),
	                .dft_done(dft_done), .idft_done(idft_done), .fmt_done(fmt_done),
	                .dft_start(dft_start), .idft_start(idft_start), .buf_clear(buf_clear),
	                .fmt_start(fmt_start), .sel_idft(sel_idft), .busy(ctrl_busy));

	// formatador + UART TX
	wire [255:0] fmt_data = sel_idft ? {128'd0, z_bus} : {Xi_bus, Xr_bus};
	wire [3:0]   fmt_nw   = sel_idft ? 4'd4 : 4'd8;
	wire        tx_send, tx_busy;
	wire [7:0]  tx_data;

	result_formatter u_fmt(.clk(clk), .rst_n(rst_n), .start(fmt_start), .data(fmt_data),
	                       .nwords(fmt_nw), .tx_busy(tx_busy), .tx_send(tx_send),
	                       .tx_data(tx_data), .busy(fmt_busy), .done(fmt_done));

	uart_tx #(CLK_HZ, BAUD) u_tx(.clk(clk), .rst_n(rst_n), .data(tx_data), .send(tx_send),
	                             .tx_out(UART_TX), .busy(tx_busy));

	// LEDs (erro esticado para ficar visível)
	reg [22:0] err_cnt;
	always @(posedge clk or negedge rst_n) begin
		if (!rst_n)                     err_cnt <= 23'd0;
		else if (frame_err | rx_ferr)   err_cnt <= {23{1'b1}};
		else if (err_cnt != 23'd0)      err_cnt <= err_cnt - 23'd1;
	end

	assign LEDR[0] = ctrl_busy;
	assign LEDR[1] = (err_cnt != 23'd0);
	assign LEDR[2] = loaded_dft | loaded_idft;

endmodule


/**
Top-level (DE10-Lite): terminal serial -> DFT / IDFT -> terminal serial

  UART_RX -> uart_rx -> cmd_parser -> input_buffer -> ctrl_fsm -> dft8_core / idft8_core
                                                           \-> result_formatter -> uart_tx -> UART_TX

Entrada (uma linha por vetor, ver cmd_parser.v):
  F w0 w1<ENTER>                        DFT
  I w0 w1 w2 w3 w4 w5 w6 w7<ENTER>      IDFT

Saída (uma linha, hex minúsculo, 8 dígitos por palavra, terminada em \r\n):
  DFT : 8 palavras = {Xr1,Xr0} {Xr3,Xr2} {Xr5,Xr4} {Xr7,Xr6} {Xi1,Xi0} ... {Xi7,Xi6}
        (mesmo empacotamento da entrada da IDFT: basta colocar "I " na frente
         para devolver a linha à IDFT)
  IDFT: 4 palavras = {z1,z0} {z3,z2} {z5,z4} {z7,z6}   (z[n] com 16 bits, complemento de dois)

LEDR[0] = processando, LEDR[1] = erro de comando/UART (~170 ms), LEDR[2] = vetor carregado.
KEY0 = reset (ativo em nível baixo).
**/

/*
module top (CLOCK_50, KEY0, UART_RX, UART_TX, LEDR);

	parameter CLK_HZ = 50_000_000;
	parameter BAUD   = 115200;

	input        CLOCK_50, KEY0, UART_RX;
	output       UART_TX;
	output [2:0] LEDR;

	wire clk   = CLOCK_50;
	wire rst_n = KEY0;

	// UART RX + parser + buffer
	wire [7:0]  rx_data;
	wire        rx_valid, rx_ferr;
	wire        cmd_idft, word_valid, frame_done, frame_err;
	wire [31:0] word_data;
	wire [2:0]  word_idx;
	wire [127:0] x_bus, Zr_bus, Zi_bus;
	wire        loaded_dft, loaded_idft;

	uart_rx #(CLK_HZ, BAUD) u_rx(.clk(clk), .rst_n(rst_n), .rx_in(UART_RX),
	                             .data(rx_data), .valid(rx_valid), .frame_err(rx_ferr));

	cmd_parser u_parser(.clk(clk), .rst_n(rst_n), .rx_data(rx_data), .rx_valid(rx_valid),
	                    .cmd_idft(cmd_idft), .word_valid(word_valid), .word_data(word_data),
	                    .word_idx(word_idx), .frame_done(frame_done), .frame_err(frame_err));

	wire buf_clear;
	input_buffer u_buf(.clk(clk), .rst_n(rst_n), .clear(buf_clear),
	                   .cmd_idft(cmd_idft), .word_valid(word_valid), .word_data(word_data),
	                   .word_idx(word_idx), .frame_done(frame_done), .frame_err(frame_err),
	                   .x_bus(x_bus), .Zr_bus(Zr_bus), .Zi_bus(Zi_bus),
	                   .loaded_dft(loaded_dft), .loaded_idft(loaded_idft));

	// núcleos
	wire dft_start, idft_start, dft_ready, idft_ready, dft_done, idft_done, dft_valid, idft_valid;
	wire [127:0] Xr_bus, Xi_bus, z_bus, res_bus;

	dft8_core  u_dft (.clk(clk), .rst_n(rst_n), .start(dft_start), .x_bus(x_bus),
	                  .ready(dft_ready), .done(dft_done), .valid(dft_valid),
	                  .Xr_bus(Xr_bus), .Xi_bus(Xi_bus));

	idft8_core u_idft(.clk(clk), .rst_n(rst_n), .start(idft_start), .Zr_bus(Zr_bus), .Zi_bus(Zi_bus),
	                  .ready(idft_ready), .done(idft_done), .valid(idft_valid),
	                  .z_bus(z_bus), .res_bus(res_bus));

	// controle
	wire fmt_start, fmt_done, fmt_busy, sel_idft, ctrl_busy;

	ctrl_fsm u_ctrl(.clk(clk), .rst_n(rst_n),
	                .loaded_dft(loaded_dft), .loaded_idft(loaded_idft),
	                .dft_ready(dft_ready), .idft_ready(idft_ready),
	                .dft_done(dft_done), .idft_done(idft_done), .fmt_done(fmt_done),
	                .dft_start(dft_start), .idft_start(idft_start), .buf_clear(buf_clear),
	                .fmt_start(fmt_start), .sel_idft(sel_idft), .busy(ctrl_busy));

	// formatador + UART TX
	wire [255:0] fmt_data = sel_idft ? {128'd0, z_bus} : {Xi_bus, Xr_bus};
	wire [3:0]   fmt_nw   = sel_idft ? 4'd4 : 4'd8;
	wire        tx_send, tx_busy;
	wire [7:0]  tx_data;

	result_formatter u_fmt(.clk(clk), .rst_n(rst_n), .start(fmt_start), .data(fmt_data),
	                       .nwords(fmt_nw), .tx_busy(tx_busy), .tx_send(tx_send),
	                       .tx_data(tx_data), .busy(fmt_busy), .done(fmt_done));

	uart_tx #(CLK_HZ, BAUD) u_tx(.clk(clk), .rst_n(rst_n), .data(tx_data), .send(tx_send),
	                             .tx_out(UART_TX), .busy(tx_busy));

	// LEDs (erro esticado para ficar visível)
	reg [22:0] err_cnt;
	always @(posedge clk or negedge rst_n) begin
		if (!rst_n)                     err_cnt <= 23'd0;
		else if (frame_err | rx_ferr)   err_cnt <= {23{1'b1}};
		else if (err_cnt != 23'd0)      err_cnt <= err_cnt - 23'd1;
	end

	assign LEDR[0] = ctrl_busy;
	assign LEDR[1] = (err_cnt != 23'd0);
	assign LEDR[2] = loaded_dft | loaded_idft;

endmodule
*/