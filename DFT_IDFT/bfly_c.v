/**
Borboleta radix-2 genérica, entrada complexa, decimação no tempo (DIT)
X = A + W*B
Y = A - W*B
**/

module bfly_c #(parameter IW = 16, parameter OW = 17, parameter TW = 0)
	(ar, ai, br, bi, xr, xi, yr, yi);

	input  signed [IW-1:0] ar, ai;   // A
	input  signed [IW-1:0] br, bi;   // B
	output signed [OW-1:0] xr, xi;   // X = A + W*B
	output signed [OW-1:0] yr, yi;   // Y = A - W*B

	localparam signed [15:0] K = 16'sd11585;

	wire signed [OW-1:0] a_r = ar;
	wire signed [OW-1:0] a_i = ai;
	wire signed [OW-1:0] tr, ti;     // T = W*B

	generate
		if (TW == 0) begin : g_w0
			assign tr = br;
			assign ti = bi;
		end
		else if (TW == 2) begin : g_w2
			wire signed [OW-1:0] b_r = br;
			assign tr = bi;
			assign ti = -b_r;
		end
		else begin : g_rot
			wire signed [IW:0]    sab  = br + bi;
			wire signed [IW:0]    sba  = bi - br;
			wire signed [IW+16:0] m_ab = sab * K;
			wire signed [IW+16:0] m_ba = sba * K;
			wire signed [IW+16:0] m_nb = -m_ab;
			if (TW == 1) begin : g_w1
				assign tr = m_ab >>> 14;
				assign ti = m_ba >>> 14;
			end
			else begin : g_w3
				assign tr = m_ba >>> 14;
				assign ti = m_nb >>> 14;
			end
		end
	endgenerate

	assign xr = a_r + tr;
	assign xi = a_i + ti;
	assign yr = a_r - tr;
	assign yi = a_i - ti;

endmodule
