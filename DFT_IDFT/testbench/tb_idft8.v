`timescale 1ns/1ps
// Testbench da IDFT de 8 pontos contra o modelo bit-exato em Python
// (python/idft.py gera idft_vetores.hex: 32 palavras de 16 bits por caso =
//  Zr[0..7], Zi[0..7], z esperado[0..7], res esperado[0..7])
// Copie idft_vetores.hex para o diretório de simulação (simulation/questa).

module tb_idft8;

	parameter N = 306;               // casos impressos pelo Python

	reg  [127:0] Zr_bus, Zi_bus;
	wire [127:0] z_bus, res_bus;

	reg [15:0] mem [0:N*32-1];
	integer erros, c, n, base;
	reg [15:0] e_z, e_r;

	idft8 #(.IW(16)) dut(.Zr_bus(Zr_bus), .Zi_bus(Zi_bus),
	                     .z_bus(z_bus), .res_bus(res_bus));

	initial begin
		$readmemh("idft_vetores.hex", mem);
		erros = 0;

		for (c = 0; c < N; c = c + 1) begin
			base = c*32;
			for (n = 0; n < 8; n = n + 1) begin
				Zr_bus[n*16 +: 16] = mem[base + n];
				Zi_bus[n*16 +: 16] = mem[base + 8 + n];
			end
			#1;
			for (n = 0; n < 8; n = n + 1) begin
				e_z = mem[base + 16 + n];
				e_r = mem[base + 24 + n];
				if (z_bus[n*16 +: 16] !== e_z || res_bus[n*16 +: 16] !== e_r) begin
					erros = erros + 1;
					$display("ERRO caso %0d n=%0d: z hw=%0d esp=%0d | res hw=%0d esp=%0d",
					         c, n, $signed(z_bus[n*16 +: 16]), $signed(e_z),
					         $signed(res_bus[n*16 +: 16]), $signed(e_r));
				end
			end
		end

		$display("tb_idft8: %0d casos, %0d erros", N, erros);
		if (erros == 0) $display("PASSOU");
		else            $display("FALHOU");
		$finish;
	end

endmodule
