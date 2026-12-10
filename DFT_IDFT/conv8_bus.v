/**
Conversão final para 8 bits (8 amostras em paralelo)

Resolve a "regra de conversão final" que precisa ser igual nas duas etapas
(convolução direta e convolução pela DFT/IDFT).

Passos, para cada lane:
  1) arredonda do formato do núcleo para inteiro:  r = (v + 2^(FRAC-1)) >>> FRAC
     (mesmo arredondamento que o top.v / top_jtag.v já usam; FRAC = 0 -> sem arredondar)
  2) reduz o inteiro r para 8 bits conforme MODE:

  MODE 0  8 LSBs com wrap      out = r[7:0]
          É a regra que convolucao_direta.v já usa hoje (y <= acc[7:0]).
  MODE 1  saturação            out = clamp(r, -128, 127)
  MODE 2  restrição de faixa   out = r[7:0] (igual ao wrap), e ovf avisa se a entrada
          violou a faixa combinada. Em hardware é igual ao MODE 0 mais a flag; a
          "restrição" é uma regra sobre o que pode entrar (ex.: |x| <= 21 garante
          |y| <= 126 com h = [1,2,2,1]), não sobre o que sai.

Em todos os modos, ovf_lane[k] = 1 quando r da lane k não cabe em 8 bits com sinal
([-128, 127]) e ovf = OR das lanes. Use para LED / contagem de erro / depuração.

Parâmetros:
  IW    largura de cada elemento de entrada (32 para os núcleos Q17.14, 16 para os de 16 bits)
  FRAC  bits fracionários da entrada (14 para Q17.14, 0 para inteiro)
  MODE  0, 1 ou 2 (acima)

Portas:
  in_bus   : 8 elementos de IW bits, elemento k em [k*IW +: IW] (ex.: z_bus de idft8_core_q)
  out_bus  : 8 amostras de 8 bits, amostra k em [k*8 +: 8]  (sai como {y7,...,y0})
             para o console: w0 = out_bus[31:0] = {y3,y2,y1,y0}, w1 = out_bus[63:32] = {y7..y4}
  ovf_lane : bit k = lane k fora de [-128,127]
  ovf      : |ovf_lane

Uso (no lugar do adaptador r_z do top.v / top_jtag.v), exemplo:
  conv8_bus #(.IW(32), .FRAC(14), .MODE(0)) u_c8 (.in_bus(zq), .out_bus(y8), .ovf_lane(), .ovf(y_ovf));
**/

module conv8_bus #(parameter IW = 32, parameter FRAC = 14, parameter MODE = 0)
	(in_bus, out_bus, ovf_lane, ovf);

	input  [8*IW-1:0] in_bus;
	output [63:0]     out_bus;
	output [7:0]      ovf_lane;
	output            ovf;

	// metade do passo de quantização (0 quando FRAC = 0)
	localparam signed [IW:0] RND = (FRAC > 0) ? (1 << ((FRAC > 0) ? FRAC - 1 : 0)) : 0;

	genvar g;
	generate
		for (g = 0; g < 8; g = g + 1) begin : g_lane
			wire signed [IW-1:0] v   = in_bus[g*IW +: IW];
			wire signed [IW:0]   sum = {v[IW-1], v} + RND;       // 1 bit a mais: não estoura
			wire signed [IW:0]   r   = sum >>> FRAC;              // inteiro arredondado

			wire        in_range = (r >= -128) && (r <= 127);
			wire [7:0]  wrap8    = r[7:0];
			wire [7:0]  sat8     = in_range ? r[7:0] : (r[IW] ? 8'h80 : 8'h7F);

			assign out_bus[g*8 +: 8] = (MODE == 1) ? sat8 : wrap8;
			assign ovf_lane[g]       = ~in_range;
		end
	endgenerate

	assign ovf = |ovf_lane;

endmodule
