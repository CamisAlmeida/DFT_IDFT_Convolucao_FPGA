/**
Núcleo IDFT de 8 pontos em ponto fixo Q17.14 (32 bits) - wrapper registrado

Mesmo protocolo do dft8_core_q (start/ready/done/valid, latência 2 ciclos).

Entrada: Zr_bus / Zi_bus, 8 elementos de IW bits em Q17.14 (valor*2^14),
         elemento k em [k*IW +: IW], ordem natural, simetria hermitiana.
Saída:   z_bus   = 8 amostras reais em Q17.14, já divididas por 8 (>>> 3)
         res_bus = resíduo da parte imaginária (~0 com entrada hermitiana)

Para obter inteiro arredondado (fora do núcleo, feito UMA vez no final):
  z_int = (z + 14'sd8192) >>> 14        // arredonda para o mais próximo

Faixa: |Y| <= 3072 (h = [1,2,2,1]) -> |Y_q14| < 2^26; interno usa IW+4 bits.
O idft8 e o fft8c já são parametrizados em IW: não precisam de alteração.
**/

module idft8_core_q #(parameter IW = 32)
	(clk, rst_n, start, Zr_bus, Zi_bus,
	 ready, done, valid, z_bus, res_bus);

	input                clk, rst_n, start;
	input  [8*IW-1:0]    Zr_bus, Zi_bus;
	output               ready;
	output reg           done, valid;
	output [8*IW-1:0]    z_bus, res_bus;

	reg                  busy;
	reg  [8*IW-1:0]      zr_reg, zi_reg;     // entrada capturada
	reg  [8*IW-1:0]      z_q, res_q;         // saída registrada

	wire [8*IW-1:0]      z_c, res_c;

	idft8 #(.IW(IW)) core(.Zr_bus(zr_reg), .Zi_bus(zi_reg),
	                      .z_bus(z_c), .res_bus(res_c));

	assign ready   = ~busy;
	assign z_bus   = z_q;
	assign res_bus = res_q;

	always @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			busy <= 1'b0; done <= 1'b0; valid <= 1'b0;
			zr_reg <= {8*IW{1'b0}}; zi_reg <= {8*IW{1'b0}};
			z_q <= {8*IW{1'b0}}; res_q <= {8*IW{1'b0}};
		end else begin
			done <= 1'b0;
			if (!busy) begin
				if (start) begin
					zr_reg <= Zr_bus;
					zi_reg <= Zi_bus;
					busy   <= 1'b1;
					valid  <= 1'b0;
				end
			end else begin
				z_q    <= z_c;
				res_q  <= res_c;
				busy   <= 1'b0;
				done   <= 1'b1;
				valid  <= 1'b1;
			end
		end
	end

endmodule
