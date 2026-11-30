/**
FFT de 8 pontos com ENTRADA COMPLEXA - Cooley-Tukey radix-2, DIT
Versão combinacional (3 estágios de borboletas), mesma topologia do fft8.v

Diferença para o fft8.v: o estágio 1 usa as partes imaginárias (o fft8.v
fixa ai = 0 por receber amostras reais). Usado pela IDFT.

Barramentos "achatados": amostra k ocupa os bits [k*W +: W], ordem natural.

Larguras (sem overflow para qualquer entrada de IW bits):
  entrada IW -> estágio 1: IW+1 -> estágio 2: IW+2 -> saída: IW+4
**/

module fft8c #(parameter IW = 16)
	(xr_bus, xi_bus, Xr_bus, Xi_bus);

	localparam W1 = IW + 1;
	localparam W2 = IW + 2;
	localparam W3 = IW + 4;      // largura da saída

	input  signed [8*IW-1:0] xr_bus, xi_bus;
	output signed [8*W3-1:0] Xr_bus, Xi_bus;

	// entradas separadas
	wire signed [IW-1:0] xr [0:7];
	wire signed [IW-1:0] xi [0:7];
	// saídas dos estágios
	wire signed [W1-1:0] pr [0:7];  wire signed [W1-1:0] pi [0:7];  // estágio 1
	wire signed [W2-1:0] er [0:3];  wire signed [W2-1:0] ei [0:3];  // estágio 2 (pares)
	wire signed [W2-1:0] or_[0:3];  wire signed [W2-1:0] oi [0:3];  // estágio 2 (ímpares)
	wire signed [W3-1:0] Xr [0:7];  wire signed [W3-1:0] Xi [0:7];  // estágio 3

	genvar g;
	generate
		for (g = 0; g < 8; g = g + 1) begin : g_io
			assign xr[g] = xr_bus[g*IW +: IW];
			assign xi[g] = xi_bus[g*IW +: IW];
			assign Xr_bus[g*W3 +: W3] = Xr[g];
			assign Xi_bus[g*W3 +: W3] = Xi[g];
		end
	endgenerate

	// Estágio 1: 4 borboletas W0, entrada em ordem bit-reversa
	bfly_c #(IW,W1,0) s1a(.ar(xr[0]),.ai(xi[0]),.br(xr[4]),.bi(xi[4]),
	                      .xr(pr[0]),.xi(pi[0]),.yr(pr[1]),.yi(pi[1]));
	bfly_c #(IW,W1,0) s1b(.ar(xr[2]),.ai(xi[2]),.br(xr[6]),.bi(xi[6]),
	                      .xr(pr[2]),.xi(pi[2]),.yr(pr[3]),.yi(pi[3]));
	bfly_c #(IW,W1,0) s1c(.ar(xr[1]),.ai(xi[1]),.br(xr[5]),.bi(xi[5]),
	                      .xr(pr[4]),.xi(pi[4]),.yr(pr[5]),.yi(pi[5]));
	bfly_c #(IW,W1,0) s1d(.ar(xr[3]),.ai(xi[3]),.br(xr[7]),.bi(xi[7]),
	                      .xr(pr[6]),.xi(pi[6]),.yr(pr[7]),.yi(pi[7]));

	// Estágio 2: W0 e W2
	bfly_c #(W1,W2,0) s2a(.ar(pr[0]),.ai(pi[0]),.br(pr[2]),.bi(pi[2]),
	                      .xr(er[0]),.xi(ei[0]),.yr(er[2]),.yi(ei[2]));
	bfly_c #(W1,W2,2) s2b(.ar(pr[1]),.ai(pi[1]),.br(pr[3]),.bi(pi[3]),
	                      .xr(er[1]),.xi(ei[1]),.yr(er[3]),.yi(ei[3]));
	bfly_c #(W1,W2,0) s2c(.ar(pr[4]),.ai(pi[4]),.br(pr[6]),.bi(pi[6]),
	                      .xr(or_[0]),.xi(oi[0]),.yr(or_[2]),.yi(oi[2]));
	bfly_c #(W1,W2,2) s2d(.ar(pr[5]),.ai(pi[5]),.br(pr[7]),.bi(pi[7]),
	                      .xr(or_[1]),.xi(oi[1]),.yr(or_[3]),.yi(oi[3]));

	// Estágio 3: W0, W1, W2, W3
	bfly_c #(W2,W3,0) s3a(.ar(er[0]),.ai(ei[0]),.br(or_[0]),.bi(oi[0]),
	                      .xr(Xr[0]),.xi(Xi[0]),.yr(Xr[4]),.yi(Xi[4]));
	bfly_c #(W2,W3,1) s3b(.ar(er[1]),.ai(ei[1]),.br(or_[1]),.bi(oi[1]),
	                      .xr(Xr[1]),.xi(Xi[1]),.yr(Xr[5]),.yi(Xi[5]));
	bfly_c #(W2,W3,2) s3c(.ar(er[2]),.ai(ei[2]),.br(or_[2]),.bi(oi[2]),
	                      .xr(Xr[2]),.xi(Xi[2]),.yr(Xr[6]),.yi(Xi[6]));
	bfly_c #(W2,W3,3) s3d(.ar(er[3]),.ai(ei[3]),.br(or_[3]),.bi(oi[3]),
	                      .xr(Xr[3]),.xi(Xi[3]),.yr(Xr[7]),.yi(Xi[7]));

endmodule
