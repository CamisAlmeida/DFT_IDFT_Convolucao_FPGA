`timescale 1ns/1ps
// Testbench: convolução pelo teorema (DFT -> Y=X*H -> IDFT), h = [1,2,2,1]
// Compara, contra a convolução exata:
//   (A) caminho original: dft8_core/idft8_core, 16 bits, Y arredondado p/ inteiro
//   (B) caminho Q17.14:   dft8_core_q/idft8_core_q, 32 bits, arredondamento só no final
// O produto Y[k]=X[k]*H[k] faz o papel do Projeto 1 (H quantizado em Q.14,
// simetria hermitiana preservada: Y[5..7] = conj(Y[3..1], Y[0],Y[4] reais).

module tb_conv_q14;

	reg clk = 0, rst_n = 0;
	always #5 clk = ~clk;

	// ---------- (A) 16 bits ----------
	reg          sAd = 0, sAi = 0;
	reg  [127:0] xA, zrA, ziA;
	wire         rAd, dAd, vAd, rAi, dAi, vAi;
	wire [127:0] XrA, XiA, zA, resA;
	dft8_core  dA(.clk(clk), .rst_n(rst_n), .start(sAd), .x_bus(xA),
	              .ready(rAd), .done(dAd), .valid(vAd), .Xr_bus(XrA), .Xi_bus(XiA));
	idft8_core iA(.clk(clk), .rst_n(rst_n), .start(sAi), .Zr_bus(zrA), .Zi_bus(ziA),
	              .ready(rAi), .done(dAi), .valid(vAi), .z_bus(zA), .res_bus(resA));

	// ---------- (B) Q17.14, 32 bits ----------
	reg          sBd = 0, sBi = 0;
	reg  [255:0] xB, zrB, ziB;
	wire         rBd, dBd, vBd, rBi, dBi, vBi;
	wire [255:0] XrB, XiB, zB, resB;
	dft8_core_q  #(32) dB(.clk(clk), .rst_n(rst_n), .start(sBd), .x_bus(xB),
	              .ready(rBd), .done(dBd), .valid(vBd), .Xr_bus(XrB), .Xi_bus(XiB));
	idft8_core_q #(32) iB(.clk(clk), .rst_n(rst_n), .start(sBi), .Zr_bus(zrB), .Zi_bus(ziB),
	              .ready(rBi), .done(dBi), .valid(vBi), .z_bus(zB), .res_bus(resB));

	// ---------- H[k] quantizado em Q.14 ----------
	real Hr [0:7];
	real Hi [0:7];
	real PI;
	integer k, n;

	task init_H;
		real ar, tr, ti;
		integer kk, nn;
		real hh [0:3];
		begin
			PI = 3.14159265358979323846;
			hh[0] = 1.0; hh[1] = 2.0; hh[2] = 2.0; hh[3] = 1.0;
			for (kk = 0; kk <= 4; kk = kk + 1) begin
				tr = 0.0; ti = 0.0;
				for (nn = 0; nn < 4; nn = nn + 1) begin
					ar = 2.0*PI*kk*nn/8.0;
					tr = tr + hh[nn]*$cos(ar);
					ti = ti - hh[nn]*$sin(ar);
				end
				Hr[kk] = $floor(tr*16384.0 + 0.5)/16384.0;
				Hi[kk] = $floor(ti*16384.0 + 0.5)/16384.0;
			end
			Hi[0] = 0.0; Hi[4] = 0.0;
			for (kk = 5; kk < 8; kk = kk + 1) begin
				Hr[kk] =  Hr[8-kk];
				Hi[kk] = -Hi[8-kk];
			end
		end
	endtask

	// ---------- Y[k] = X[k]*H[k], quantizado em 1/scale, hermitiano ----------
	integer Yr [0:7];
	integer Yi [0:7];
	real    Xre [0:7];
	real    Xim [0:7];

	task make_Y(input real scale);
		integer kk;
		real vr, vi;
		begin
			for (kk = 0; kk <= 4; kk = kk + 1) begin
				vr = Xre[kk]*Hr[kk] - Xim[kk]*Hi[kk];
				vi = Xre[kk]*Hi[kk] + Xim[kk]*Hr[kk];
				Yr[kk] = $rtoi($floor(vr*scale + 0.5));
				Yi[kk] = $rtoi($floor(vi*scale + 0.5));
			end
			Yi[0] = 0; Yi[4] = 0;
			for (kk = 5; kk < 8; kk = kk + 1) begin
				Yr[kk] =  Yr[8-kk];
				Yi[kk] = -Yi[8-kk];
			end
		end
	endtask

	// ---------- estatísticas ----------
	integer nvec = 0;
	integer maxA = 0, maxB = 0, maxResA = 0, maxResB = 0;
	integer nwrongA = 0, nwrongB = 0;
	real    maxFracB = 0.0;
	integer xs [0:3];
	integer yref [0:7];
	integer h [0:3];

	task run_vector;
		integer i, j, e, zi;
		integer xa;
		real    zr, fe;
		integer vecA_bad, vecB_bad;
		begin
			nvec = nvec + 1;
			// convolução exata
			for (i = 0; i < 8; i = i + 1) begin
				yref[i] = 0;
				for (j = 0; j < 4; j = j + 1)
					if (i-j >= 0 && i-j < 4) yref[i] = yref[i] + xs[j]*h[i-j];
			end

			// monta entradas
			xA = 128'd0; xB = 256'd0;
			for (i = 0; i < 4; i = i + 1) begin
				xA[i*16 +: 16] = xs[i];
				xB[i*32 +: 32] = xs[i] * 16384;
			end

			// ---------- caminho A ----------
			@(negedge clk); sAd = 1; @(negedge clk); sAd = 0;
			@(posedge clk); while (!vAd) @(posedge clk); #1;
			for (i = 0; i < 8; i = i + 1) begin
				Xre[i] = $itor($signed(XrA[i*16 +: 16]));
				Xim[i] = $itor($signed(XiA[i*16 +: 16]));
			end
			make_Y(1.0);
			for (i = 0; i < 8; i = i + 1) begin
				zrA[i*16 +: 16] = Yr[i];
				ziA[i*16 +: 16] = Yi[i];
			end
			@(negedge clk); sAi = 1; @(negedge clk); sAi = 0;
			@(posedge clk); while (!vAi) @(posedge clk); #1;
			vecA_bad = 0;
			for (i = 0; i < 7; i = i + 1) begin
				zi = $signed(zA[i*16 +: 16]);
				e = zi - yref[i]; if (e < 0) e = -e;
				if (e > maxA) maxA = e;
				if (e != 0) vecA_bad = 1;
			end
			zi = $signed(zA[7*16 +: 16]); if (zi < 0) zi = -zi;
			if (zi > maxResA) maxResA = zi;
			nwrongA = nwrongA + vecA_bad;

			// ---------- caminho B ----------
			@(negedge clk); sBd = 1; @(negedge clk); sBd = 0;
			@(posedge clk); while (!vBd) @(posedge clk); #1;
			for (i = 0; i < 8; i = i + 1) begin
				Xre[i] = $itor($signed(XrB[i*32 +: 32])) / 16384.0;
				Xim[i] = $itor($signed(XiB[i*32 +: 32])) / 16384.0;
			end
			make_Y(16384.0);
			for (i = 0; i < 8; i = i + 1) begin
				zrB[i*32 +: 32] = Yr[i];
				ziB[i*32 +: 32] = Yi[i];
			end
			@(negedge clk); sBi = 1; @(negedge clk); sBi = 0;
			@(posedge clk); while (!vBi) @(posedge clk); #1;
			vecB_bad = 0;
			for (i = 0; i < 8; i = i + 1) begin
				zi = $signed(zB[i*32 +: 32]);
				zr = $itor(zi) / 16384.0;
				if (i < 7) begin
					fe = zr - $itor(yref[i]); if (fe < 0.0) fe = -fe;
					if (fe > maxFracB) maxFracB = fe;
					zi = (zi + 8192) >>> 14;  // arredonda para o mais proximo
					e = zi - yref[i]; if (e < 0) e = -e;
					if (e > maxB) maxB = e;
					if (e != 0) vecB_bad = 1;
				end else begin
					zi = (zi + 8192) >>> 14; if (zi < 0) zi = -zi;
					if (zi > maxResB) maxResB = zi;
				end
			end
			nwrongB = nwrongB + vecB_bad;
		end
	endtask

	task set4(input integer a, input integer b, input integer c, input integer d);
		begin xs[0] = a; xs[1] = b; xs[2] = c; xs[3] = d; end
	endtask

	integer r, seed;

	initial begin
		h[0] = 1; h[1] = 2; h[2] = 2; h[3] = 1;
		init_H;
		repeat (4) @(posedge clk);
		rst_n = 1;
		repeat (4) @(posedge clk);

		// diretos
		set4(0,0,0,0);          run_vector;
		set4(1,0,0,0);          run_vector;
		set4(0,1,0,0);          run_vector;
		set4(0,0,0,1);          run_vector;
		set4(1,2,3,4);          run_vector;
		set4(-128,-128,-128,-128); run_vector;
		set4(127,127,127,127);  run_vector;
		set4(-128,127,-128,127); run_vector;
		set4(127,-128,127,-128); run_vector;
		set4(-1,-1,-1,-1);      run_vector;
		set4(-128,0,0,127);     run_vector;
		// aleatórios na faixa completa
		seed = 12345;
		for (r = 0; r < 500; r = r + 1) begin
			xs[0] = $random(seed); xs[0] = $signed(xs[0][7:0]);
			xs[1] = $random(seed); xs[1] = $signed(xs[1][7:0]);
			xs[2] = $random(seed); xs[2] = $signed(xs[2][7:0]);
			xs[3] = $random(seed); xs[3] = $signed(xs[3][7:0]);
			run_vector;
		end

		$display("--------------------------------------------------");
		$display("vetores testados                : %0d", nvec);
		$display("(A) 16 bits  : erro max |z-y|    : %0d LSB ; vetores com erro: %0d ; residuo y[7] max: %0d", maxA, nwrongA, maxResA);
		$display("(B) Q17.14   : erro max |z-y|    : %0d LSB ; vetores com erro: %0d ; residuo y[7] max: %0d", maxB, nwrongB, maxResB);
		$display("(B) Q17.14   : erro max antes de arredondar: %f LSB", maxFracB);
		if (maxB == 0 && maxFracB < 0.25) $display("PASSOU (Q17.14 coincide com a convolucao exata)");
		else                              $display("FALHOU");
		$finish;
	end

	initial begin
		#50_000_000;
		$display("TIMEOUT");
		$finish;
	end

endmodule
