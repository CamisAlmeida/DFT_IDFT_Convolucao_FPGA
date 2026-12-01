module mac (
    input wire clk,                  // Clock do sistema
    input wire clear,                // se 1, zera o acumulador
    input wire en,                   // se 1, habilita a acumulação

    input wire signed [7:0] a,       // amostra de entrada x[k]
    input wire signed [7:0] b,       // coeficiente do filtro h[n-k]

    output reg signed [11:0] acc     // acumulador de 12 bits
);

    always @(posedge clk) begin

        if (clear)
            acc <= 12'sd0;           // reinicia o acumulador

        else if (en)
            acc <= acc + a*b;        // multiplica e acumula o produto

    end

endmodule
