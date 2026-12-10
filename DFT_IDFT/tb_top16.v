// Testbench do sistema completo: serial entrando, serial saindo (baud acelerado)
`timescale 1ns/1ps
module tb_top16;
	localparam BITNS = 1000;           // BAUD = 1 Mbaud com clock de 50 MHz
	reg clk = 0, rst_n = 0, rx = 1;
	wire tx; wire [2:0] led;
	always #10 clk = ~clk;

	top16 #(.CLK_HZ(50_000_000), .BAUD(1_000_000)) dut(
		.CLOCK_50(clk), .KEY0(rst_n), .UART_RX(rx), .UART_TX(tx), .LEDR(led));

	// ---------- envio ----------
	task send_byte(input [7:0] b);
		integer i;
		begin
			rx = 0; #(BITNS);
			for (i = 0; i < 8; i = i + 1) begin rx = b[i]; #(BITNS); end
			rx = 1; #(BITNS);
		end
	endtask
	function [7:0] hexc(input [3:0] n);
		hexc = (n < 10) ? (8'h30 + n) : (8'h61 + n - 10);
	endfunction
	task send_w(input [31:0] w);
		integer i;
		begin
			send_byte(" ");
			for (i = 7; i >= 0; i = i - 1) send_byte(hexc(w[4*i +: 4]));
		end
	endtask

	// ---------- recepção ----------
	reg [7:0] line [0:255];
	integer len = 0;
	reg got = 0;
	reg [7:0] rb;
	integer k;
	initial forever begin
		@(negedge tx);
		#(BITNS + BITNS/2);
		for (k = 0; k < 8; k = k + 1) begin rb[k] = tx; #(BITNS); end
		line[len] = rb; len = len + 1;
		if (rb == 8'h0A) got = 1;
	end

	task wait_line;
		integer i;
		begin
			while (!got) #(BITNS);
			$write("LINE:");
			for (i = 0; i < len - 2; i = i + 1) $write("%c", line[i]);
			$write("\n");
			got = 0;
		end
	endtask
	task send_back_as_idft;      // reenvia a última linha recebida com "I " na frente
		integer i;
		begin
			send_byte("I"); send_byte(" ");
			for (i = 0; i < len - 2; i = i + 1) send_byte(line[i]);
			send_byte(8'h0A);
			len = 0;
		end
	endtask

	initial begin
		#100 rst_n = 1; #1000;
		// vetor 1: [1,2,3,4,0,0,0,0]
		send_byte("F"); send_w(32'h04030201); send_w(32'h00000000); send_byte(8'h0A);
		wait_line; send_back_as_idft; len = 0; wait_line; len = 0;
		// vetor 2: [-1,5,-128,127,3,-7,0,64]
		send_byte("F"); send_w(32'h7F80_05FF); send_w(32'h40_00_F9_03); send_byte(8'h0A);
		len = 0; wait_line; send_back_as_idft; wait_line; len = 0;
		// linha invalida (erro) e depois vetor valido
		send_byte("X"); send_byte(8'h0A);
		#2000 $display("LED apos erro = %b", led);
		send_byte("F"); send_w(32'h0000_0001); send_w(32'h0); send_byte(8'h0A);
		len = 0; wait_line; len = 0;
		$display("FIM");
		$finish;
	end
	initial begin #20_000_000 $display("TIMEOUT"); $finish; end
endmodule
