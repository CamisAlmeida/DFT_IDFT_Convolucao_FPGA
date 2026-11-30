/**
Núcleo DFT de 8 pontos com controle (wrapper registrado em volta do fft8)

Interface:
  clk, rst_n : clock e reset assíncrono ativo em nível baixo
  start      : pulso de 1 ciclo; só é aceito se ready = 1.
               x_bus é capturado NO CICLO do start (não precisa ficar estável depois).
  ready      : 1 = pode aceitar nova operação (0 enquanto processa)
  done       : pulso de 1 ciclo quando o resultado ficou pronto
  valid      : 1 de done até o próximo start aceito (saídas estáveis)
  x_bus      : 8 amostras, 16 bits com sinal, elemento k em [k*16 +: 16]
               (amostra de 8 bits estendida em sinal; mesmo formato do input_buffer)
  Xr_bus/Xi_bus : 8 coeficientes, 16 bits com sinal, ordem natural, mesmo empacotamento

Formato numérico: inteiro (0 bits fracionários), sem normalização (DFT).
Faixa válida: |X| <= 1024 para x de 8 bits.

Latência: 2 ciclos (start aceito na borda T0 -> saídas válidas após a borda T1;
done = 1 no ciclo seguinte a T1). Caminho crítico: x_reg -> fft8 -> saída registrada.

Nova operação: ready volta a 1 no mesmo ciclo em que done = 1.
**/

module dft8_core (clk, rst_n, start, x_bus,
                  ready, done, valid, Xr_bus, Xi_bus);

	input          clk, rst_n, start;
	input  [127:0] x_bus;
	output         ready;
	output reg     done, valid;
	output [127:0] Xr_bus, Xi_bus;

	reg         busy;
	reg [127:0] x_reg;       // entrada capturada
	reg [127:0] xr_q, xi_q;  // saída registrada

	// saídas combinacionais do fft8
	wire signed [15:0] X0r,X0i,X1r,X1i,X2r,X2i,X3r,X3i;
	wire signed [15:0] X4r,X4i,X5r,X5i,X6r,X6i,X7r,X7i;

	fft8 core(
		.x0(x_reg[  0 +: 16]), .x1(x_reg[ 16 +: 16]),
		.x2(x_reg[ 32 +: 16]), .x3(x_reg[ 48 +: 16]),
		.x4(x_reg[ 64 +: 16]), .x5(x_reg[ 80 +: 16]),
		.x6(x_reg[ 96 +: 16]), .x7(x_reg[112 +: 16]),
		.X0r(X0r),.X0i(X0i),.X1r(X1r),.X1i(X1i),.X2r(X2r),.X2i(X2i),.X3r(X3r),.X3i(X3i),
		.X4r(X4r),.X4i(X4i),.X5r(X5r),.X5i(X5i),.X6r(X6r),.X6i(X6i),.X7r(X7r),.X7i(X7i));

	wire [127:0] xr_c = {X7r,X6r,X5r,X4r,X3r,X2r,X1r,X0r};
	wire [127:0] xi_c = {X7i,X6i,X5i,X4i,X3i,X2i,X1i,X0i};

	assign ready  = ~busy;
	assign Xr_bus = xr_q;
	assign Xi_bus = xi_q;

	always @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			busy <= 1'b0; done <= 1'b0; valid <= 1'b0;
			x_reg <= 128'd0; xr_q <= 128'd0; xi_q <= 128'd0;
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
