/**
UART TX - 8N1, LSB primeiro

Uso: com busy = 0, colocar o byte em "data" e dar um pulso de 1 ciclo em
"send". O byte é capturado no ciclo do pulso (data não precisa ficar
estável depois). Enquanto busy = 1, novos pulsos de send são ignorados.
busy volta a 0 ao fim do stop bit.

Parâmetros: CLK_HZ (padrão 50 MHz) e BAUD. rst_n ativo em nível baixo.
Linha ociosa em nível alto.
**/

module uart_tx #(parameter CLK_HZ = 50_000_000, parameter BAUD = 115200)
	(clk, rst_n, data, send, tx_out, busy);

	input        clk, rst_n, send;
	input  [7:0] data;
	output reg   tx_out;
	output       busy;

	localparam integer CPB = CLK_HZ / BAUD;

	reg        busy_r;
	reg [3:0]  nbits;       // 0..9 : índice do bit em transmissão
	reg [9:0]  shreg;       // {stop, d7..d0, start}
	reg [15:0] cnt;

	assign busy = busy_r;

	always @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			tx_out <= 1'b1; busy_r <= 1'b0; nbits <= 4'd0;
			shreg <= 10'h3FF; cnt <= 16'd0;
		end else begin
			if (!busy_r) begin
				tx_out <= 1'b1;
				if (send) begin
					shreg  <= {1'b1, data, 1'b0};
					busy_r <= 1'b1;
					nbits  <= 4'd0;
					cnt    <= 16'd0;
					tx_out <= 1'b0;            // start bit
				end
			end else begin
				if (cnt == CPB - 1) begin
					cnt <= 16'd0;
					if (nbits == 4'd9) begin   // terminou o stop bit
						busy_r <= 1'b0;
						tx_out <= 1'b1;
					end else begin
						nbits  <= nbits + 4'd1;
						tx_out <= shreg[nbits + 4'd1];
					end
				end else
					cnt <= cnt + 16'd1;
			end
		end
	end

endmodule
