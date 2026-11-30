/**
IDFT de 8 pontos - Cooley-Tukey radix-2 (IFFT), normalização por 8
Versão combinacional (núcleo = 3 estágios de borboletas, via fft8c)
**/

module idft8 #(parameter IW = 16)
	(Zr_bus, Zi_bus, z_bus, res_bus);

	localparam FW = IW + 4;      // largura da saída do fft8c

	input  signed [8*IW-1:0] Zr_bus, Zi_bus;
	output signed [8*IW-1:0] z_bus, res_bus;

	wire signed [8*FW-1:0] Fr_bus, Fi_bus;

	// núcleo: FFT com as partes trocadas na entrada
	fft8c #(.IW(IW)) core(.xr_bus(Zi_bus), .xi_bus(Zr_bus),
	                      .Xr_bus(Fr_bus), .Xi_bus(Fi_bus));

	// normalização por 8 e troca de volta
	genvar n;
	generate
		for (n = 0; n < 8; n = n + 1) begin : g_norm
			wire signed [FW-1:0] fr = Fr_bus[n*FW +: FW];
			wire signed [FW-1:0] fi = Fi_bus[n*FW +: FW];
			wire signed [FW-1:0] fr_s = fr >>> 3;
			wire signed [FW-1:0] fi_s = fi >>> 3;
			assign z_bus  [n*IW +: IW] = fi_s[IW-1:0];
			assign res_bus[n*IW +: IW] = fr_s[IW-1:0];
		end
	endgenerate

endmodule
