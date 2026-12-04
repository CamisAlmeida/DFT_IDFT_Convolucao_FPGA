/**
Top de teste via JTAG (In-System Sources and Probes) - DE10-Lite
Sem UART, sem adaptador: tudo pelo cabo USB-Blaster.

Mesmo formato de linha do console do relatorio (secao 6), DFT e IDFT separadas.

ENTRADA (source, 264 bits = 66 digitos hex), da esquerda para a direita:
  [2 dig.]  comando ASCII:  46 = 'F' (DFT)   49 = 'I' (IDFT)   00 = nada
  [64 dig.] w0 w1 w2 w3 w4 w5 w6 w7  (8 palavras de 8 digitos hex, w0 primeiro)

  F: usa w0 e w1.  w0 = {x3,x2,x1,x0}  w1 = {x7,x6,x5,x4}  (x: 8 bits, compl. de 2)
     Resto (w2..w7) ignorado, deixe 0.
     Ex.: "F 04030201 00000000"  ->
          4604030201 00000000 + 48 zeros
  I: usa w0..w7. w0..w3 = partes reais, w4..w7 = partes imaginarias
     (2 componentes de 16 bits por palavra, {Z[2k+1],Z[2k]}).
     Ex.: "I 0000000a 0002fffe 0002fffe 0000fffe fff90000 ffff0002 00010000 0007fffe"
          -> 49 0000000a 0002fffe 0002fffe 0000fffe fff90000 ffff0002 00010000 0007fffe

DISPARO: o comando e executado quando o source MUDA para um valor com comando
  F ou I. Para repetir a mesma linha, escreva 0 e depois a linha de novo.
  Comando diferente de 00/F/I (ou comando durante processamento) = erro.

SAIDA (probe, 280 bits = 70 digitos hex), da esquerda para a direita:
  [2 dig.]  fin       (01 = terminou)
  [2 dig.]  latencia do nucleo em ciclos
  [2 dig.]  ultimo comando executado (46 = F, 49 = I, 00 = nenhum)
  [64 dig.] w0 w1 ... w7 da resposta, mesmo empacotamento do console:
            DFT : w0..w3 = Xr (arredondado), w4..w7 = Xi (arredondado)
                  (pode colocar "I" na frente e mandar de volta)
            IDFT: w0..w3 = 8 amostras de 16 bits {z1,z0}..{z7,z6}, w4..w7 = 0

LEDs (como no relatorio; esticados ~170 ms para dar para ver, ja que o nucleo
  leva so 2 ciclos):
  LEDR0 = processando
  LEDR1 = erro de comando
  LEDR2 = vetor carregado (aceito e ainda nao processado)
KEY[0] = reset (ativo em nivel baixo).
**/
module top_jtag (MAX10_CLK1_50, KEY, LEDR);
	input        MAX10_CLK1_50;
	input  [1:0] KEY;
	output [9:0] LEDR;

	wire clk   = MAX10_CLK1_50;
	wire rst_n = KEY[0];

	// JTAG: source = comando+palavras (264 bits), probe = resultados (280 bits) 
	wire [263:0] src;
	wire [279:0] prb;

	altsource_probe #(
		.sld_auto_instance_index("YES"), .sld_instance_index(0),
		.instance_id("DFT0"), .probe_width(280), .source_width(264),
		.source_initial_value("0"), .enable_metastability("NO")
	) u_isp (.probe(prb), .source(src), .source_clk(clk), .source_ena(1'b1));

	wire [7:0]   cmd = src[263:256];
	// dados travados no momento do comando 
	reg  [255:0] data_c;

	// adaptadores
	wire [255:0] xq, Zrq, Ziq, Xrq, Xiq, zq, resq;
	wire [127:0] Xr16, Xi16, z16;
	wire [255:0] pk_dft, pk_idft;

	genvar g;
	generate
		for (g = 0; g < 8; g = g + 1) begin : g_ad
			// entrada da DFT: x[g] (8 bits) -> Q17.14
			wire [7:0] b = data_c[224 - 32*(g/4) + 8*(g%4) +: 8];
			assign xq[g*32 +: 32] = {{10{b[7]}}, b, 14'd0};

			// entrada da IDFT: Zr[g] = palavra g/2 (0..3), Zi[g] = palavra 4+g/2
			wire [15:0] zrb = data_c[224 - 32*(g/2)       + 16*(g%2) +: 16];
			wire [15:0] zib = data_c[224 - 32*(4 + g/2)   + 16*(g%2) +: 16];
			assign Zrq[g*32 +: 32] = {{2{zrb[15]}}, zrb, 14'd0};
			assign Ziq[g*32 +: 32] = {{2{zib[15]}}, zib, 14'd0};

			// saidas: Q17.14 -> inteiro arredondado de 16 bits
			wire signed [31:0] axr = Xrq[g*32 +: 32];
			wire signed [31:0] axi = Xiq[g*32 +: 32];
			wire signed [31:0] az  = zq [g*32 +: 32];
			wire signed [31:0] rxr = (axr + 32'sd8192) >>> 14;
			wire signed [31:0] rxi = (axi + 32'sd8192) >>> 14;
			wire signed [31:0] rz  = (az  + 32'sd8192) >>> 14;
			assign Xr16[g*16 +: 16] = rxr[15:0];
			assign Xi16[g*16 +: 16] = rxi[15:0];
			assign z16 [g*16 +: 16] = rz [15:0];
		end

		// empacotamento da resposta: palavra k em [255-32k -: 32], w0 mais a esquerda
		for (g = 0; g < 4; g = g + 1) begin : g_pk
			assign pk_dft [255 - 32*g       -: 32] = {Xr16[(2*g+1)*16 +: 16], Xr16[2*g*16 +: 16]};
			assign pk_dft [255 - 32*(4 + g) -: 32] = {Xi16[(2*g+1)*16 +: 16], Xi16[2*g*16 +: 16]};
			assign pk_idft[255 - 32*g       -: 32] = {z16 [(2*g+1)*16 +: 16], z16 [2*g*16 +: 16]};
			assign pk_idft[255 - 32*(4 + g) -: 32] = 32'd0;
		end
	endgenerate

	// nucleos 
	reg  dft_start, idft_start;
	wire dft_ready, dft_done, dft_valid, idft_ready, idft_done, idft_valid;

	dft8_core_q  #(32) u_dft (.clk(clk), .rst_n(rst_n), .start(dft_start), .x_bus(xq),
		.ready(dft_ready), .done(dft_done), .valid(dft_valid),
		.Xr_bus(Xrq), .Xi_bus(Xiq));

	idft8_core_q #(32) u_idft(.clk(clk), .rst_n(rst_n), .start(idft_start),
		.Zr_bus(Zrq), .Zi_bus(Ziq),
		.ready(idft_ready), .done(idft_done), .valid(idft_valid),
		.z_bus(zq), .res_bus(resq));

	// controle 
	// st: 0 = IDLE, 1 = espera DFT, 2 = espera IDFT
	reg [263:0] src_d;
	reg         armed;          // evita disparo logo apos o reset
	reg         pend, fin, kind; // kind: 0 = F, 1 = I
	reg [1:0]   st;
	reg [7:0]   cnt, lat, last_cmd;
	reg [255:0] res;
	reg [23:0]  err_cnt;        // ~170 ms

	wire busy       = (st != 2'd0);
	wire new_cmd    = armed && (src != src_d) && (cmd != 8'd0);
	wire cmd_is_f   = (cmd == 8'h46) || (cmd == 8'h66);   // 'F' ou 'f'
	wire cmd_is_i   = (cmd == 8'h49) || (cmd == 8'h69);   // 'I' ou 'i'
	wire cmd_ok     = (cmd_is_f || cmd_is_i) && !busy && !pend;

	always @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			src_d <= 264'd0; armed <= 1'b0;
			pend <= 1'b0; fin <= 1'b0; kind <= 1'b0; st <= 2'd0;
			cnt <= 8'd0; lat <= 8'd0; last_cmd <= 8'd0;
			dft_start <= 1'b0; idft_start <= 1'b0;
			res <= 256'd0; data_c <= 256'd0;
			err_cnt <= 24'd0;
		end else begin
			src_d      <= src;
			armed      <= 1'b1;
			dft_start  <= 1'b0;
			idft_start <= 1'b0;
			if (err_cnt != 24'd0) err_cnt <= err_cnt - 24'd1;

			case (st)
				2'd0: if (pend) begin
					if (!kind && dft_ready) begin
						dft_start <= 1'b1; pend <= 1'b0; fin <= 1'b0;
						cnt <= 8'd0; st <= 2'd1;
					end else if (kind && idft_ready) begin
						idft_start <= 1'b1; pend <= 1'b0; fin <= 1'b0;
						cnt <= 8'd0; st <= 2'd2;
					end
				end
				2'd1: begin
					cnt <= cnt + 8'd1;
					if (dft_done) begin
						lat <= cnt + 8'd1; res <= pk_dft;
						last_cmd <= 8'h46; fin <= 1'b1; st <= 2'd0;
					end
				end
				2'd2: begin
					cnt <= cnt + 8'd1;
					if (idft_done) begin
						lat <= cnt + 8'd1; res <= pk_idft;
						last_cmd <= 8'h49; fin <= 1'b1; st <= 2'd0;
					end
				end
				default: st <= 2'd0;
			endcase

			// novo comando (depois do case: nao se perde se coincidir com o fim)
			if (new_cmd) begin
				if (cmd_ok) begin
					data_c <= src[255:0];
					kind   <= cmd_is_i;
					pend   <= 1'b1;
				end else
					err_cnt <= 24'd8_500_000;
			end
		end
	end

	assign prb = {7'd0, fin, lat, last_cmd, res};   // 8+8+8+256 = 280 bits

	// LEDs esticados (~170 ms) para dar para enxergar 
	reg [23:0] busy_cnt, load_cnt;
	always @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			busy_cnt <= 24'd0; load_cnt <= 24'd0;
		end else begin
			if (busy)      busy_cnt <= 24'd8_500_000;
			else if (busy_cnt != 24'd0) busy_cnt <= busy_cnt - 24'd1;
			if (pend)      load_cnt <= 24'd8_500_000;
			else if (load_cnt != 24'd0) load_cnt <= load_cnt - 24'd1;
		end
	end

	// diagnostico
	// LEDR9 = reset solto (rst_n=1)   LEDR8 = design vivo (pisca ~1.5 Hz)
	// LEDR7 = source ja foi diferente de 0 alguma vez (JTAG chegou ao design)
	// LEDR6 = new_cmd ja ocorreu (preso ate o reset)
	reg [24:0] hb;
	reg        seen_src, seen_cmd;
	always @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			hb <= 25'd0; seen_src <= 1'b0; seen_cmd <= 1'b0;
		end else begin
			hb <= hb + 25'd1;
			if (src != 264'd0) seen_src <= 1'b1;
			if (new_cmd)       seen_cmd <= 1'b1;
		end
	end

	assign LEDR = {rst_n, hb[24], seen_src, seen_cmd, 3'd0,
	               (load_cnt != 24'd0), (err_cnt != 24'd0), (busy_cnt != 24'd0)};

endmodule
