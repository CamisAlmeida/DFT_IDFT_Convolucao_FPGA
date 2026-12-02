/**
Núcleo DFT de 8 pontos em ponto fixo Q17.14 (32 bits) - wrapper registrado

Mesmo protocolo de controle do dft8_core (start/ready/done/valid, latência
de 2 ciclos). O que muda é o formato numérico: TODAS as portas de dados são
inteiros de IW bits (padrão 32) com 14 bits fracionários (Q17.14).

  valor_real = valor_porta / 2^14

Entrada: x_bus, 8 elementos de IW bits, elemento k em [k*IW +: IW].
         Para amostra inteira de 8 bits:  x_q14 = x * 2^14  (x <<< 14).
Saída:   Xr_bus / Xi_bus, 8 elementos de IW bits em Q17.14, ordem natural.

Núcleo: fft8c (entrada complexa, parametrizado, sem truncamento entre
estágios) com a parte imaginária de entrada = 0. O único arredondamento
(floor) é o >>> 14 dos twiddles W1/W3, que agora descarta bits abaixo de
2^-14 em vez da unidade inteira.

Faixa válida: |X| <= 1024 (x de 8 bits) -> |X_q14| <= 2^24, cabe em 32 bits.
**/

module dft8_core_q #(parameter IW = 32)
	(clk, rst_n, start, x_bus,
	 ready, done, valid, Xr_bus, Xi_bus);

	localparam FW = IW + 4;                  // largura de saída do fft8c

	input                clk, rst_n, start;
	input  [8*IW-1:0]    x_bus;
	output               ready;
	output reg           done, valid;
	output [8*IW-1:0]    Xr_bus, Xi_bus;

	reg                  busy;
	reg  [8*IW-1:0]      x_reg;              // entrada capturada
	reg  [8*IW-1:0]      xr_q, xi_q;         // saída registrada

	wire [8*FW-1:0]      Fr_bus, Fi_bus;
	wire [8*IW-1:0]      xr_c, xi_c;

	fft8c #(.IW(IW)) core(.xr_bus(x_reg), .xi_bus({8*IW{1'b0}}),
	                      .Xr_bus(Fr_bus), .Xi_bus(Fi_bus));

	// FW = IW+4 bits nunca estoura; pela faixa válida os 4 bits de cima são só sinal
	genvar n;
	generate
		for (n = 0; n < 8; n = n + 1) begin : g_cut
			assign xr_c[n*IW +: IW] = Fr_bus[n*FW +: IW];
			assign xi_c[n*IW +: IW] = Fi_bus[n*FW +: IW];
		end
	endgenerate

	assign ready  = ~busy;
	assign Xr_bus = xr_q;
	assign Xi_bus = xi_q;

	always @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			busy <= 1'b0; done <= 1'b0; valid <= 1'b0;
			x_reg <= {8*IW{1'b0}}; xr_q <= {8*IW{1'b0}}; xi_q <= {8*IW{1'b0}};
		end else begin
			done <= 1'b0;
			if (!busy) begin
				if (start) begin
					x_reg <= x_bus;
					busy  <= 1'b1;
					valid <= 1'b0;
				end
			end else begin
				xr_q  <= xr_c;
				xi_q  <= xi_c;
				busy  <= 1'b0;
				done  <= 1'b1;
				valid <= 1'b1;
			end
		end
	end

endmodule
