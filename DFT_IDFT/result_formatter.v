/**
Formatador de resultados (alimenta o uart_tx)

Transforma um vetor de palavras de 32 bits em uma linha de texto ASCII:
  "w0 w1 ... w(n-1)\r\n"      cada palavra = 8 dígitos hex minúsculos (MSB primeiro),
                              palavras separadas por 1 espaço.

Interface:
  start   : pulso de 1 ciclo (com busy = 0); data e nwords são capturados nesse ciclo
  data    : até 8 palavras; palavra k em [32*k +: 32]; palavra 0 é enviada primeiro
  nwords  : quantidade de palavras a enviar (1..8)
  busy    : 1 durante a transmissão
  done    : pulso de 1 ciclo ao terminar de enviar o '\n'
  tx_*    : ligação ao uart_tx (tx_send pulso de 1 ciclo, tx_data, tx_busy)
**/

module result_formatter (clk, rst_n, start, data, nwords,
                         tx_busy, tx_send, tx_data, busy, done);

	input          clk, rst_n, start;
	input  [255:0] data;
	input  [3:0]   nwords;
	input          tx_busy;
	output reg     tx_send;
	output reg [7:0] tx_data;
	output reg     busy, done;

	localparam [1:0] S_IDLE = 2'd0, S_PUT = 2'd1, S_W1 = 2'd2, S_W2 = 2'd3;

	reg [1:0]   st;
	reg [255:0] dat;
	reg [3:0]   nw, wcnt, pcnt;   // palavra atual, posição na palavra (0..7 dígitos, 8 = separador)
	reg         lf;               // próximo caractere é o '\n'

	wire [31:0] cw   = dat[{wcnt[2:0], 5'b00000} +: 32];
	wire [3:0]  nib  = cw[{(3'd7 - pcnt[2:0]), 2'b00} +: 4];
	wire        last = (wcnt == nw - 4'd1);
	wire [7:0]  hexc = (nib < 4'd10) ? (8'h30 + nib) : (8'h61 + nib - 8'd10);
	wire [7:0]  chr  = lf ? 8'h0A :
	                   (pcnt == 4'd8) ? (last ? 8'h0D : 8'h20) : hexc;

	always @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			st <= S_IDLE; dat <= 256'd0; nw <= 4'd0; wcnt <= 4'd0; pcnt <= 4'd0;
			lf <= 1'b0; tx_send <= 1'b0; tx_data <= 8'd0; busy <= 1'b0; done <= 1'b0;
		end else begin
			tx_send <= 1'b0;
			done    <= 1'b0;
			case (st)
				S_IDLE: begin
					if (start) begin
						dat <= data; nw <= nwords;
						wcnt <= 4'd0; pcnt <= 4'd0; lf <= 1'b0;
						busy <= 1'b1; st <= S_PUT;
					end
				end

				S_PUT: begin                       // espera uart_tx livre e entrega o caractere
					if (!tx_busy) begin
						tx_send <= 1'b1; tx_data <= chr; st <= S_W1;
					end
				end

				S_W1: st <= S_W2;                  // 1 ciclo: uart_tx captura o send e sobe busy

				S_W2: begin                        // espera o caractere sair
					if (!tx_busy) begin
						if (lf) begin
							busy <= 1'b0; done <= 1'b1; st <= S_IDLE;
						end else begin
							st <= S_PUT;
							if (pcnt == 4'd8) begin
								pcnt <= 4'd0;
								if (last) lf <= 1'b1;
								else      wcnt <= wcnt + 4'd1;
							end else
								pcnt <= pcnt + 4'd1;
						end
					end
				end
			endcase
		end
	end

endmodule
