`timescale 1ns/1ps
// Testbench da butterflyW3  (W3 = e^(-j*2*pi*3/8) = -0,7071 - 0,7071j)
// X = A + W3*B ,  Y = A - W3*B
// Conferencias:
//  (1) modelo inteiro identico ao hardware (Q1.14, K = 11585, >>> 14 com floor): igualdade EXATA
//  (2) bfly_c generica (TW=3), usada na IDFT: saidas identicas
//  (3) erro maximo em relacao a multiplicacao exata em ponto flutuante (esperado < 1,1 LSB)
// Faixa: |valores| <= 2048 (premissa documentada da FFT; extremos de 8 bits incluidos).

module tb_butterflyW3;

	reg  signed [15:0] ar, ai, br, bi;
	wire signed [16:0] xr, xi, yr, yi;
	wire signed [16:0] gxr, gxi, gyr, gyi;

	butterflyW3 dut(.ar(ar), .ai(ai), .br(br), .bi(bi),
	                .xr(xr), .xi(xi), .yr(yr), .yi(yi));
	bfly_c #(16, 17, 3) gen(.ar(ar), .ai(ai), .br(br), .bi(bi),
	                .xr(gxr), .xi(gxi), .yr(gyr), .yi(gyi));

	integer erros = 0, ncasos = 0, ngen = 0;
	real    maxerr = 0.0;
	real    PI;

	task apply(input integer a_r, input integer a_i, input integer b_r, input integer b_i,
	           input integer verbose);
		integer s, d, tr, ti, exr, exi, eyr, eyi, ok;
		real wr, wi, trf, tif, e;
		begin
			ar = a_r; ai = a_i; br = b_r; bi = b_i;
			#1;
			ncasos = ncasos + 1;
			s = b_r + b_i;  d = b_i - b_r;
			tr = (11585*d) >>> 14;
			ti = (-11585*s) >>> 14;
			exr = a_r + tr;  exi = a_i + ti;
			eyr = a_r - tr;  eyi = a_i - ti;
			ok = (xr == exr) && (xi == exi) && (yr == eyr) && (yi == eyi);
			if (!ok) erros = erros + 1;
			if (!(gxr == xr && gxi == xi && gyr == yr && gyi == yi)) ngen = ngen + 1;
			// erro contra o valor exato (ponto flutuante)
			wr =  $cos(6.0*PI/8.0);
			wi = -$sin(6.0*PI/8.0);
			trf = b_r*wr - b_i*wi;
			tif = b_r*wi + b_i*wr;
			e = xr - (a_r + trf); if (e < 0) e = -e; if (e > maxerr) maxerr = e;
			e = xi - (a_i + tif); if (e < 0) e = -e; if (e > maxerr) maxerr = e;
			e = yr - (a_r - trf); if (e < 0) e = -e; if (e > maxerr) maxerr = e;
			e = yi - (a_i - tif); if (e < 0) e = -e; if (e > maxerr) maxerr = e;
			if (verbose)
				$display("A=(%5d,%5d) B=(%5d,%5d) | X=(%5d,%5d) Y=(%5d,%5d) | %s",
				         a_r, a_i, b_r, b_i, xr, xi, yr, yi, ok ? "OK" : "ERRO");
		end
	endtask

	integer r, seed;
	initial begin
		PI = 3.14159265358979323846;
		$display("--- tb_butterflyW3: casos dirigidos ---");
		apply(   0,    0,    0,    0, 1);   // tudo zero
		apply( 100,  -50,    0,    0, 1);   // so A
		apply(   0,    0,  100,    0, 1);   // so B real
		apply(   0,    0,    0,  100, 1);   // so B imaginario
		apply(  10,   20,   30,   40, 1);   // positivos
		apply( -10,  -20,  -30,  -40, 1);   // negativos
		apply(  50,  -60,  -70,   80, 1);   // sinais mistos
		apply( 127,  127,  127,  127, 1);   // maximo 8 bits
		apply(-128, -128, -128, -128, 1);   // minimo 8 bits
		apply( 127, -128, -128,  127, 1);   // extremos cruzados
		apply(2000, 2000, 2000, 2000, 1);   // faixa da FFT
		apply(-2000,-2000,-2000,-2000, 1);
		apply(2000,-2000,-2000, 2000, 1);
		apply(   1,    1,    1,    1, 1);   // valores pequenos (floor)
		apply(  -1,   -1,   -1,   -1, 1);

		seed = 2026;
		for (r = 0; r < 5000; r = r + 1)
			apply(($random(seed) % 2049), ($random(seed) % 2049),
			      ($random(seed) % 2049), ($random(seed) % 2049), 0);

		$display("--------------------------------------------------");
		$display("casos testados                         : %0d", ncasos);
		$display("diferencas vs modelo inteiro do hardware: %0d", erros);
		$display("diferencas vs bfly_c generica (TW=3)    : %0d", ngen);
		$display("erro maximo vs multiplicacao exata      : %f LSB", maxerr);
		if (erros == 0 && ngen == 0 && maxerr < 1.1) $display("PASSOU");
		else                                         $display("FALHOU");
		$finish;
	end

endmodule