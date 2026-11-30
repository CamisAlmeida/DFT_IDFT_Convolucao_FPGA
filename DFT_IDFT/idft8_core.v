/**
Núcleo IDFT de 8 pontos com controle (wrapper registrado em volta do idft8)

Interface (mesmo protocolo do dft8_core):
  clk, rst_n : clock e reset assíncrono ativo em nível baixo
  start      : pulso de 1 ciclo; só é aceito se ready = 1.
               Zr_bus/Zi_bus são capturados NO CICLO do start.
  ready      : 1 = pode aceitar nova operação
  done       : pulso de 1 ciclo quando o resultado ficou pronto
  valid      : 1 de done até o próximo start aceito
  Zr_bus/Zi_bus : 8 componentes real/imaginária, 16 bits com sinal,
                  elemento k em [k*16 +: 16], ordem natural
                  (esperada simetria hermitiana)
  z_bus      : 8 amostras reais, 16 bits com sinal, já divididas por 8
  res_bus    : resíduo da parte imaginária (deve ser ~0 com entrada hermitiana)

Formato numérico: inteiro (0 bits fracionários); divisão por 8 feita no idft8 (>>>3).

Latência: 2 ciclos (igual ao dft8_core).
Nova operação: ready volta a 1 no mesmo ciclo em que done = 1.
**/

module idft8_core (clk, rst_n, start, Zr_bus, Zi_bus,
                   ready, done, valid, z_bus, res_bus);

	input          clk, rst_n, start;
	input  [127:0] Zr_bus, Zi_bus;
	output         ready;
	output reg     done, valid;
	output [127:0] z_bus, res_bus;

	reg         busy;
	reg [127:0] zr_reg, zi_reg;   // entrada capturada
	reg [127:0] z_q, res_q;       // saída registrada

	wire [127:0] z_c, res_c;

	idft8 #(.IW(16)) core(.Zr_bus(zr_reg), .Zi_bus(zi_reg),
	                      .z_bus(z_c), .res_bus(res_c));

	assign ready   = ~busy;
	assign z_bus   = z_q;
	assign res_bus = res_q;

	always @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			busy <= 1'b0; done <= 1'b0; valid <= 1'b0;
			zr_reg <= 128'd0; zi_reg <= 128'd0;
			z_q <= 128'd0; res_q <= 128'd0;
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
