/**
Parser de comandos do terminal (entrada: bytes do uart_rx)

Protocolo - uma linha de texto ASCII por vetor, cada palavra = 8 dígitos hex:

  F  w0 w1<ENTER>                      DFT : 2 palavras
  I  w0 w1 w2 w3 w4 w5 w6 w7<ENTER>    IDFT: 8 palavras

  'F'/'f' e 'I'/'i' escolhem a operação. Dígitos hex 0-9 a-f A-F.
  Espaço, TAB e ',' só são aceitos ENTRE palavras. Fim de linha = '\n'
  ou '\r'. Linhas em branco são ignoradas.

Empacotamento (definido pelo grupo; bytes/halfwords com o menor índice
nos bits menos significativos):
  DFT : w0 = {x3,x2,x1,x0}  w1 = {x7,x6,x5,x4}        (x[n] com 8 bits)
  IDFT: w0 = {Zr1,Zr0} w1 = {Zr3,Zr2} w2 = {Zr5,Zr4} w3 = {Zr7,Zr6}
        w4 = {Zi1,Zi0} w5 = {Zi3,Zi2} w6 = {Zi5,Zi4} w7 = {Zi7,Zi6}
        (Zr[k], Zi[k] com 16 bits, complemento de dois)

Saídas (registradas):
  cmd_idft   : 0 = DFT, 1 = IDFT (válido da 1ª palavra até frame_done/err)
  word_valid : pulso de 1 ciclo; word_data/word_idx válidos nesse ciclo
  frame_done : pulso de 1 ciclo ao receber o fim de linha de um vetor completo
  frame_err  : pulso de 1 ciclo em erro (caractere inválido, palavra ou
               linha incompleta, dados em excesso). Quem consome as palavras
               deve descartar o vetor parcial.
**/

module cmd_parser (clk, rst_n, rx_data, rx_valid,
                   cmd_idft, word_valid, word_data, word_idx,
                   frame_done, frame_err);

	input        clk, rst_n, rx_valid;
	input  [7:0] rx_data;
	output reg        cmd_idft;
	output reg        word_valid;
	output reg [31:0] word_data;
	output reg [2:0]  word_idx;
	output reg        frame_done, frame_err;

	localparam [2:0] S_IDLE = 3'd0, S_WORDS = 3'd1, S_EOL = 3'd2, S_DISC = 3'd3;

	reg [2:0]  st;
	reg [27:0] acc;        // 7 nibbles anteriores
	reg [2:0]  ndig;       // dígitos já recebidos na palavra (0..7)
	reg [2:0]  widx;       // palavras já completas
	reg [2:0]  last_idx;   // índice da última palavra do comando (1 ou 7)

	// classificação do caractere
	wire is_nl  = (rx_data == 8'h0A) || (rx_data == 8'h0D);
	wire is_sep = (rx_data == 8'h20) || (rx_data == 8'h09) || (rx_data == 8'h2C);
	wire is_dig = (rx_data >= "0" && rx_data <= "9");
	wire is_lo  = (rx_data >= "a" && rx_data <= "f");
	wire is_up  = (rx_data >= "A" && rx_data <= "F");
	wire is_hex = is_dig | is_lo | is_up;
	wire [3:0] nib = is_dig ? (rx_data - "0")
	               : is_lo  ? (rx_data - "a" + 4'd10)
	               :          (rx_data - "A" + 4'd10);

	always @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			st <= S_IDLE; acc <= 28'd0; ndig <= 3'd0; widx <= 3'd0;
			last_idx <= 3'd1; cmd_idft <= 1'b0;
			word_valid <= 1'b0; word_data <= 32'd0; word_idx <= 3'd0;
			frame_done <= 1'b0; frame_err <= 1'b0;
		end else begin
			word_valid <= 1'b0;
			frame_done <= 1'b0;
			frame_err  <= 1'b0;

			if (rx_valid) begin
				case (st)
					S_IDLE: begin
						ndig <= 3'd0; widx <= 3'd0;
						if (is_nl || is_sep) begin
							// ignora linhas em branco
						end else if (rx_data == "F" || rx_data == "f") begin
							cmd_idft <= 1'b0; last_idx <= 3'd1; st <= S_WORDS;
						end else if (rx_data == "I" || rx_data == "i") begin
							cmd_idft <= 1'b1; last_idx <= 3'd7; st <= S_WORDS;
						end else begin
							frame_err <= 1'b1; st <= S_DISC;
						end
					end

					S_WORDS: begin
						if (is_hex) begin
							if (ndig == 3'd7) begin           // 8º dígito: palavra completa
								word_data  <= {acc, nib};
								word_idx   <= widx;
								word_valid <= 1'b1;
								ndig <= 3'd0;
								if (widx == last_idx) st <= S_EOL;
								else                  widx <= widx + 3'd1;
							end else begin
								acc  <= {acc[23:0], nib};
								ndig <= ndig + 3'd1;
							end
						end else if (is_sep && ndig == 3'd0) begin
							// separador entre palavras: ignora
						end else if (is_nl) begin             // linha incompleta
							frame_err <= 1'b1; st <= S_IDLE;
						end else begin                        // separador no meio da palavra ou char inválido
							frame_err <= 1'b1; st <= S_DISC;
						end
					end

					S_EOL: begin                               // vetor completo, espera fim de linha
						if (is_nl) begin
							frame_done <= 1'b1; st <= S_IDLE;
						end else if (is_sep) begin
							// espaços finais: ignora
						end else begin                         // dado em excesso / char inválido
							frame_err <= 1'b1; st <= S_DISC;
						end
					end

					S_DISC: begin                              // descarta até o fim da linha
						if (is_nl) st <= S_IDLE;
					end

					default: st <= S_IDLE;
				endcase
			end
		end
	end

endmodule
