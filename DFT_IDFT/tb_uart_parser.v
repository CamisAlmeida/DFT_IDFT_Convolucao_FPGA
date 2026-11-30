`timescale 1ns/1ps
// Testbench: uart_tx -> uart_rx -> cmd_parser -> input_buffer
// (loopback; testa os 4 módulos juntos). Baud rápido para simular rápido.

module tb_uart_parser;

	parameter CLK_HZ = 1600;
	parameter BAUD   = 100;          // 16 ciclos por bit

	reg clk = 0, rst_n = 0;
	always #5 clk = ~clk;

	// TX (gerador de estímulo)
	reg  [7:0] tx_data = 0;
	reg        tx_send = 0;
	wire       line, tx_busy;
	uart_tx #(CLK_HZ, BAUD) utx(clk, rst_n, tx_data, tx_send, line, tx_busy);

	// RX + parser + buffer
	wire [7:0] rx_data; wire rx_valid, rx_ferr;
	uart_rx #(CLK_HZ, BAUD) urx(clk, rst_n, line, rx_data, rx_valid, rx_ferr);

	wire        cmd_idft, word_valid, frame_done, frame_err;
	wire [31:0] word_data; wire [2:0] word_idx;
	cmd_parser prs(clk, rst_n, rx_data, rx_valid,
	               cmd_idft, word_valid, word_data, word_idx, frame_done, frame_err);

	reg clear = 0;
	wire [127:0] x_bus, Zr_bus, Zi_bus; wire loaded_dft, loaded_idft;
	input_buffer buf0(clk, rst_n, clear, cmd_idft, word_valid, word_data, word_idx,
	                  frame_done, frame_err, x_bus, Zr_bus, Zi_bus,
	                  loaded_dft, loaded_idft);

	// contadores de eventos
	integer n_done = 0, n_err = 0, n_ferr = 0;
	always @(posedge clk) begin
		if (frame_done) n_done = n_done + 1;
		if (frame_err)  n_err  = n_err + 1;
		if (rx_ferr)    n_ferr = n_ferr + 1;
	end

	integer erros = 0, i;

	task send_byte(input [7:0] b);
		begin
			@(posedge clk);
			while (tx_busy) @(posedge clk);
			tx_data <= b; tx_send <= 1'b1;
			@(posedge clk);
			tx_send <= 1'b0;
		end
	endtask

	function [7:0] hexch(input [3:0] v);
		hexch = (v < 10) ? (8'd48 + v) : (8'd87 + v);   // '0'.. / 'a'..
	endfunction

	task send_word(input [31:0] w);
		integer k;
		begin
			for (k = 7; k >= 0; k = k - 1) send_byte(hexch(w[4*k +: 4]));
		end
	endtask

	task espera_fim;                 // espera o último byte sair e ser processado
		begin
			@(posedge clk);
			while (tx_busy) @(posedge clk);
			repeat (CLK_HZ/BAUD*14) @(posedge clk);
		end
	endtask

	task confere(input [511:0] nome, input ok);
		begin
			if (!ok) begin erros = erros + 1; $display("ERRO: %0s", nome); end
		end
	endtask

	initial begin
		repeat (4) @(posedge clk);
		rst_n = 1;
		repeat (4) @(posedge clk);

		// --- 1) DFT: "F 04030201 80ff7f00\n" ----------------------------
		send_byte("F"); send_byte(" ");
		send_word(32'h04030201); send_byte(" ");
		send_word(32'h80ff7f00); send_byte(8'h0A);
		espera_fim;
		confere("1: frame_done DFT", n_done == 1 && n_err == 0);
		confere("1: loaded_dft",     loaded_dft && !loaded_idft);
		confere("1: x0..x3 = 1,2,3,4",
		        x_bus[0 +:16]==16'd1 && x_bus[16 +:16]==16'd2 &&
		        x_bus[32+:16]==16'd3 && x_bus[48 +:16]==16'd4);
		confere("1: x4..x7 = 0,127,-1,-128 (sinal estendido)",
		        x_bus[64+:16]==16'd0 && x_bus[80 +:16]==16'd127 &&
		        x_bus[96+:16]==16'hFFFF && x_bus[112+:16]==16'hFF80);
		@(posedge clk); clear <= 1; @(posedge clk); clear <= 0; @(posedge clk);
		confere("1: clear", !loaded_dft && x_bus == 128'd0);

		// --- 2) IDFT: 8 palavras (Zr = 1..8, Zi = -1..-8) ----------------
		send_byte("I");
		send_byte(" "); send_word(32'h0002_0001);
		send_byte(" "); send_word(32'h0004_0003);
		send_byte(" "); send_word(32'h0006_0005);
		send_byte(" "); send_word(32'h0008_0007);
		send_byte(" "); send_word(32'hFFFE_FFFF);
		send_byte(" "); send_word(32'hFFFC_FFFD);
		send_byte(" "); send_word(32'hFFFA_FFFB);
		send_byte(" "); send_word(32'hFFF8_FFF9);
		send_byte(8'h0D);
		espera_fim;
		confere("2: frame_done IDFT", n_done == 2 && n_err == 0);
		confere("2: loaded_idft",     loaded_idft && !loaded_dft);
		for (i = 0; i < 8; i = i + 1) begin
			confere("2: Zr[n] = n+1",  Zr_bus[i*16 +: 16] == i + 1);
			confere("2: Zi[n] = -(n+1)", Zi_bus[i*16 +: 16] == (32'h10000 - (i + 1)));
		end
		@(posedge clk); clear <= 1; @(posedge clk); clear <= 0; @(posedge clk);

		// --- 3) erro: palavra incompleta ("F 0403\n") --------------------
		send_byte("F"); send_byte(" ");
		send_byte("0"); send_byte("4"); send_byte("0"); send_byte("3"); send_byte(8'h0A);
		espera_fim;
		confere("3: frame_err (palavra incompleta)", n_err == 1 && n_done == 2);
		confere("3: nada carregado", !loaded_dft && !loaded_idft);

		// --- 4) erro: caractere inválido, depois linha válida ------------
		send_byte("X"); send_byte("1"); send_byte(8'h0A);
		send_byte("f"); send_byte(" ");
		send_word(32'h0000_0001); send_byte(","); send_word(32'h0000_0002); send_byte(8'h0A);
		espera_fim;
		confere("4: 1 erro novo e 1 frame_done novo", n_err == 2 && n_done == 3);
		confere("4: x0=1, x4=2 (minúsculas e ',' aceitos)",
		        x_bus[0 +:16]==16'd1 && x_bus[64 +:16]==16'd2);

		confere("sem erro de frame UART", n_ferr == 0);

		$display("tb_uart_parser: %0d erros", erros);
		if (erros == 0) $display("PASSOU");
		else            $display("FALHOU");
		$finish;
	end

	// proteção contra travamento
	initial begin
		#5_000_000;
		$display("TIMEOUT");
		$finish;
	end

endmodule
