module reg_entrada (
	 input  wire               clk,
    input  wire               rst_n,     // 0 = reinicia (ativo em zero)
    input  wire               load,      // 1 = guarda data_in neste clock
    input  wire        [31:0] data_in,   // palavra de 32 bits vinda do console, serao guardadas em 4 segmentos de 8 bits cada
    output wire signed [7:0]  x0,		  // segmento 1 (primeira amostra)
    output wire signed [7:0]  x1,		  // segmento 2 (segunda amostra)
    output wire signed [7:0]  x2,		  // segmento 3 (terceira amostra)
    output wire signed [7:0]  x3		     // segmento 4 (quarta amostra) 
);

	reg [31:0] palavra;
	
	// sequecia para guardar a palavra recebida.
	always @(posedge clk) begin
		if (!rst_n)
			palavra <= 32'd0; // se o reset e acionado, todos os bits do registrador recebem 0
		else if (load)
			palavra <= data_in; // se load = 1, recebe a palavra da entrada data_in na proxima borda de subida do clock
	end
	
	
	// separando os 4 campos ( a partir dos fios, sem a logica ainda)
	assign x0 = palavra[7:0];
	assign x1 = palavra[15:8];
	assign x2 = palavra[23:16];
	assign x3 = palavra[31:24];	


endmodule