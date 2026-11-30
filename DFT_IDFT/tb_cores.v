// Testbench: DFT -> IDFT encadeados, latência e protocolo start/ready/done
`timescale 1ns/1ps
module tb_cores;
	reg clk = 0, rst_n = 0;
	always #10 clk = ~clk;   // 50 MHz

	reg  start_d = 0, start_i = 0;
	reg  [127:0] x_bus;
	wire [127:0] Xr, Xi, z, res;
	wire rdy_d, done_d, val_d, rdy_i, done_i, val_i;

	dft8_core  dft (.clk(clk), .rst_n(rst_n), .start(start_d), .x_bus(x_bus),
	                .ready(rdy_d), .done(done_d), .valid(val_d), .Xr_bus(Xr), .Xi_bus(Xi));
	idft8_core idft(.clk(clk), .rst_n(rst_n), .start(start_i), .Zr_bus(Xr), .Zi_bus(Xi),
	                .ready(rdy_i), .done(done_i), .valid(val_i), .z_bus(z), .res_bus(res));

	integer n, errs = 0, maxerr = 0, cyc, t;
	reg signed [7:0]  xs [0:7];
	reg signed [15:0] zs, rs;
	integer e;

	task run(input integer id);
		begin
			for (n = 0; n < 8; n = n + 1) x_bus[n*16 +: 16] = {{8{xs[n][7]}}, xs[n]};
			@(negedge clk); start_d = 1; @(negedge clk); start_d = 0;
			cyc = 1; while (!done_d) begin @(negedge clk); cyc = cyc + 1; end
			if (id == 0) $display("latencia DFT = %0d ciclos", cyc);
			@(negedge clk);
			start_i = 1; @(negedge clk); start_i = 0;
			cyc = 1; while (!done_i) begin @(negedge clk); cyc = cyc + 1; end
			if (id == 0) $display("latencia IDFT = %0d ciclos", cyc);
			for (n = 0; n < 8; n = n + 1) begin
				zs = z[n*16 +: 16]; rs = res[n*16 +: 16];
				e = zs - xs[n]; if (e < 0) e = -e;
				if (e > maxerr) maxerr = e;
				if (e > 2) begin errs = errs + 1; $display("ERRO vet %0d n=%0d x=%0d z=%0d", id, n, xs[n], zs); end
			end
		end
	endtask

	initial begin
		x_bus = 0;
		#55 rst_n = 1;
		// vetor 0: conv-like [1,2,3,4,0,0,0,0]
		xs[0]=1; xs[1]=2; xs[2]=3; xs[3]=4; xs[4]=0; xs[5]=0; xs[6]=0; xs[7]=0; run(0);
		// vetor 1: extremos
		xs[0]=127; xs[1]=-128; xs[2]=127; xs[3]=-128; xs[4]=0; xs[5]=0; xs[6]=0; xs[7]=0; run(1);
		// vetor 2: nulo
		for (t=0;t<8;t=t+1) xs[t]=0; run(2);
		// vetor 3: impulso
		xs[3]=1; run(3);
		// vetores aleatorios
		for (t = 4; t < 24; t = t + 1) begin
			for (n = 0; n < 8; n = n + 1) xs[n] = $random;
			run(t);
		end
		$display("FIM: erros(>2)=%0d  erro_max=%0d", errs, maxerr);
		$finish;
	end
endmodule
