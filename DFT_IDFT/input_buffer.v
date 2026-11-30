/**
Buffers de entrada (captura do vetor antes do núcleo)

Guarda as palavras de 32 bits vindas do cmd_parser em 8 registradores e
entrega o vetor completo em PARALELO ao núcleo (fft8 / idft8).

Controle:
  clear      : zera o buffer e os flags (usado pela FSM ao terminar uma operação)
  frame_err  : também zera (descarta vetor parcial)
  frame_done : marca o vetor como completo -> loaded_dft ou loaded_idft = 1
               (conforme cmd_idft); é o "pode iniciar" para a FSM
  Um novo vetor só deve ser aceito com loaded_* = 0 (responsabilidade da FSM).

Saídas em paralelo (barramentos achatados, elemento k em [k*16 +: 16]):
  x_bus  : 8 amostras da DFT, 8 bits com sinal estendidos para 16 bits
           (entradas x0..x7 do fft8)
  Zr_bus : 8 componentes reais       da IDFT (16 bits com sinal)
  Zi_bus : 8 componentes imaginárias da IDFT (16 bits com sinal)

Empacotamento: ver cmd_parser.v.
**/

module input_buffer (clk, rst_n, clear,
                     cmd_idft, word_valid, word_data, word_idx,
                     frame_done, frame_err,
                     x_bus, Zr_bus, Zi_bus,
                     loaded_dft, loaded_idft);

	input         clk, rst_n, clear;
	input         cmd_idft, word_valid, frame_done, frame_err;
	input  [31:0] word_data;
	input  [2:0]  word_idx;
	output [127:0] x_bus, Zr_bus, Zi_bus;
	output reg    loaded_dft, loaded_idft;

	reg [31:0] w [0:7];
	integer i;

	always @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			for (i = 0; i < 8; i = i + 1) w[i] <= 32'd0;
			loaded_dft <= 1'b0; loaded_idft <= 1'b0;
		end else if (clear || frame_err) begin
			for (i = 0; i < 8; i = i + 1) w[i] <= 32'd0;
			loaded_dft <= 1'b0; loaded_idft <= 1'b0;
		end else begin
			if (word_valid) w[word_idx] <= word_data;
			if (frame_done) begin
				if (cmd_idft) loaded_idft <= 1'b1;
				else          loaded_dft  <= 1'b1;
			end
		end
	end

	genvar n;
	generate
		for (n = 0; n < 8; n = n + 1) begin : g_out
			// DFT: byte (n%4) da palavra n/4, estendido em sinal para 16 bits
			wire [7:0] xb = w[n/4][8*(n%4) +: 8];
			assign x_bus[n*16 +: 16] = {{8{xb[7]}}, xb};
			// IDFT: Zr[n] nas palavras 0..3, Zi[n] nas palavras 4..7
			assign Zr_bus[n*16 +: 16] = w[n/2    ][16*(n%2) +: 16];
			assign Zi_bus[n*16 +: 16] = w[4 + n/2][16*(n%2) +: 16];
		end
	endgenerate

endmodule
