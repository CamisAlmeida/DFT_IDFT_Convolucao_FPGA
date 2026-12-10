`timescale 1ns/1ps
// Testbench: conv8_bus (regra de conversão final para 8 bits)
// Confere os 3 modos (wrap, saturação, restrição de faixa) para entrada Q17.14 (32 bits)
// e o modo saturação para entrada inteira de 16 bits, contra um modelo em 'integer'.

module tb_conv8_bus;

	reg  [255:0] bq;          // 8 x 32 bits (Q17.14)
	reg  [127:0] bi;          // 8 x 16 bits (inteiro)

	wire [63:0] o0, o1, o2, o3;
	wire [7:0]  l0, l1, l2, l3;
	wire        f0, f1, f2, f3;

	conv8_bus #(.IW(32), .FRAC(14), .MODE(0)) d0(.in_bus(bq), .out_bus(o0), .ovf_lane(l0), .ovf(f0));
	conv8_bus #(.IW(32), .FRAC(14), .MODE(1)) d1(.in_bus(bq), .out_bus(o1), .ovf_lane(l1), .ovf(f1));
	conv8_bus #(.IW(32), .FRAC(14), .MODE(2)) d2(.in_bus(bq), .out_bus(o2), .ovf_lane(l2), .ovf(f2));
	conv8_bus #(.IW(16), .FRAC(0),  .MODE(1)) d3(.in_bus(bi), .out_bus(o3), .ovf_lane(l3), .ovf(f3));

	integer erros = 0, casos = 0, k, t, j;
	integer v, r, esp_wrap, esp_sat, esp_ovf;
	reg [7:0] ew, es;
	reg [7:0] ovf_ref;
	integer r16;

	// modelo de referência
	task modelo(input integer vv, input integer frac);
		integer rr;
		begin
			if (frac == 0) rr = vv;
			else           rr = (vv + (1 <<< (frac - 1))) >>> frac;
			r = rr;
			ew = rr[7:0];
			if (rr > 127)       es = 8'h7F;
			else if (rr < -128) es = 8'h80;
			else                es = rr[7:0];
			esp_ovf = (rr > 127 || rr < -128);
		end
	endtask

	task confere_lane(input integer lane, input integer vv);
		reg [7:0] a0, a1, a2;
		begin
			modelo(vv, 14);
			a0 = o0[lane*8 +: 8]; a1 = o1[lane*8 +: 8]; a2 = o2[lane*8 +: 8];
			casos = casos + 1;
			if (a0 !== ew) begin erros = erros + 1; $display("ERRO wrap  lane %0d v=%0d: %h esperado %h", lane, vv, a0, ew); end
			if (a1 !== es) begin erros = erros + 1; $display("ERRO sat   lane %0d v=%0d: %h esperado %h", lane, vv, a1, es); end
			if (a2 !== ew) begin erros = erros + 1; $display("ERRO faixa lane %0d v=%0d: %h esperado %h", lane, vv, a2, ew); end
			if (l0[lane] !== esp_ovf[0] || l1[lane] !== esp_ovf[0] || l2[lane] !== esp_ovf[0]) begin
				erros = erros + 1; $display("ERRO ovf lane %0d v=%0d", lane, vv);
			end
		end
	endtask

	task aplica_e_confere(input integer vv0);   // lane g recebe vv0 + g*deslocamento
		integer g, vv;
		begin
			for (g = 0; g < 8; g = g + 1) begin
				vv = vv0 + g * 16384;
				bq[g*32 +: 32] = vv;
			end
			#1;
			for (g = 0; g < 8; g = g + 1) confere_lane(g, vv0 + g * 16384);
			if (f0 !== (|l0) || f1 !== (|l1) || f2 !== (|l2)) begin
				erros = erros + 1; $display("ERRO ovf agregado");
			end
		end
	endtask

	initial begin
		bq = 0; bi = 0; #1;

		// 1) varredura de inteiros -300..300, com várias frações (inclui os empates de arredondamento)
		for (t = -300; t <= 300; t = t + 1) begin
			for (j = 0; j < 5; j = j + 1) begin
				case (j)
					0: v = t * 16384;
					1: v = t * 16384 + 8191;
					2: v = t * 16384 + 8192;        // exatamente 0,5: arredonda para cima
					3: v = t * 16384 - 8192;
					default: v = t * 16384 - 8193;
				endcase
				bq = {8{32'd0}};
				bq[0 +: 32] = v;
				#1;
				confere_lane(0, v);
			end
		end

		// 2) aleatórios (lanes diferentes), faixa +-2^30
		for (t = 0; t < 4000; t = t + 1) begin
			for (k = 0; k < 8; k = k + 1) begin
				v = $random; v = v >>> 2;
				bq[k*32 +: 32] = v;
			end
			#1;
			for (k = 0; k < 8; k = k + 1) confere_lane(k, bq[k*32 +: 32]);
		end

		// 3) um mesmo vetor atravessando as 8 lanes (padrão Q14 com passo de 1 inteiro por lane)
		for (t = -200; t <= 200; t = t + 7) aplica_e_confere(t * 16384);

		// 4) entrada inteira de 16 bits, saturação (FRAC = 0)
		for (j = -32768; j < 32768; j = j + 97) begin
			for (k = 0; k < 8; k = k + 1) bi[k*16 +: 16] = j + k;
			#1;
			for (k = 0; k < 8; k = k + 1) begin
				r16 = $signed(bi[k*16 +: 16]);
				modelo(r16, 0);
				casos = casos + 1;
				if (o3[k*8 +: 8] !== es || l3[k] !== esp_ovf[0]) begin
					erros = erros + 1; $display("ERRO int16 lane %0d v=%0d", k, r16);
				end
			end
		end

		// 5) exemplos que importam para o projeto (h = [1,2,2,1], x de 8 bits)
		//    y = 6*127 = 762 (cabe com wrap? não): wrap -> 0xFA (-6), sat -> 0x7F, ovf = 1
		bq = 0; bq[0 +: 32] = 762 * 16384; #1;
		if (o0[7:0] !== 8'hFA || o1[7:0] !== 8'h7F || !f0 || !f1 || !f2) begin
			erros = erros + 1; $display("ERRO exemplo y=762");
		end
		//    y = -768 -> wrap 0x00, sat 0x80
		bq = 0; bq[0 +: 32] = -768 * 16384; #1;
		if (o0[7:0] !== 8'h00 || o1[7:0] !== 8'h80 || !f0) begin
			erros = erros + 1; $display("ERRO exemplo y=-768");
		end
		//    y = 126 (dentro da faixa com |x| <= 21): nenhum modo altera nem sinaliza
		bq = 0; bq[0 +: 32] = 126 * 16384; #1;
		if (o0[7:0] !== 8'd126 || o1[7:0] !== 8'd126 || f0 || f1 || f2) begin
			erros = erros + 1; $display("ERRO exemplo y=126");
		end

		$display("tb_conv8_bus: %0d conferencias, %0d erros", casos, erros);
		if (erros == 0) $display("PASSOU");
		else            $display("FALHOU");
		$finish;
	end

endmodule
