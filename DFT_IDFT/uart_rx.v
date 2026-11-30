/**
UART RX - 8N1 (8 bits de dados, sem paridade, 1 stop bit), LSB primeiro

rx_in é assíncrono: passa por 2 flip-flops (sincronizador). Cada bit é
amostrado no meio do seu período.

Parâmetros: CLK_HZ (padrão 50 MHz, CLOCK_50 da DE10-Lite) e BAUD.

Saídas (registradas):
  data      : último byte recebido (válido quando valid = 1)
  valid     : pulso de 1 ciclo de clock quando um byte chegou com stop bit ok
  frame_err : pulso de 1 ciclo quando o stop bit veio em nível baixo

rst_n é ativo em nível baixo.
**/

module uart_rx #(parameter CLK_HZ = 50_000_000, parameter BAUD = 115200)
	(clk, rst_n, rx_in, data, valid, frame_err);

	input        clk, rst_n, rx_in;
	output reg [7:0] data;
	output reg       valid, frame_err;

	localparam integer CPB  = CLK_HZ / BAUD;   // ciclos por bit
	localparam integer HALF = CPB / 2;

	localparam [1:0] S_IDLE = 2'd0, S_START = 2'd1, S_DATA = 2'd2, S_STOP = 2'd3;

	reg [1:0]  st;
	reg [15:0] cnt;
	reg [2:0]  bit_i;
	reg [7:0]  sh;
	reg        rx_s1, rx_s2;

	always @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			st <= S_IDLE; cnt <= 16'd0; bit_i <= 3'd0; sh <= 8'd0;
			rx_s1 <= 1'b1; rx_s2 <= 1'b1;
			data <= 8'd0; valid <= 1'b0; frame_err <= 1'b0;
		end else begin
			rx_s1 <= rx_in;
			rx_s2 <= rx_s1;
			valid <= 1'b0;
			frame_err <= 1'b0;

			case (st)
				S_IDLE: begin
					if (!rx_s2) begin          // borda de descida = start bit
						cnt <= 16'd0;
						st  <= S_START;
					end
				end

				S_START: begin                 // confirma start no meio do bit
					if (cnt == HALF - 1) begin
						cnt <= 16'd0;
						if (!rx_s2) begin
							bit_i <= 3'd0;
							st <= S_DATA;
						end else
							st <= S_IDLE;      // pulso curto: ruído
					end else
						cnt <= cnt + 16'd1;
				end

				S_DATA: begin
					if (cnt == CPB - 1) begin
						cnt <= 16'd0;
						sh  <= {rx_s2, sh[7:1]};   // LSB primeiro
						if (bit_i == 3'd7) st <= S_STOP;
						else               bit_i <= bit_i + 3'd1;
					end else
						cnt <= cnt + 16'd1;
				end

				S_STOP: begin
					if (cnt == CPB - 1) begin
						cnt <= 16'd0;
						st  <= S_IDLE;
						data <= sh;
						if (rx_s2) valid <= 1'b1;
						else       frame_err <= 1'b1;
					end else
						cnt <= cnt + 16'd1;
				end
			endcase
		end
	end

endmodule
