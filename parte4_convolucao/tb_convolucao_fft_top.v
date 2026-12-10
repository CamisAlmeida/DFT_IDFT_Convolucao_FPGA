
`timescale 1ns/1ps

module tb_convolucao_fft_top;

    reg clk;
    reg rst;
    reg load_x;
    reg [31:0] x_packed;
    reg start;

    wire done;
    wire [55:0] y_packed;

    reg [55:0] expected;
    integer i;
    integer timeout;
    integer errors;
    integer diff;

    // Instanciação do módulo.
    convolucao_fft_top dut (
        .clk(clk),
        .rst(rst),
        .load_x(load_x),
        .x_packed(x_packed),
        .start(start),
        .done(done),
        .y_packed(y_packed)
    );

    // Clock de 10 ns (100 MHz).
    always #5 clk = ~clk;

    initial begin
        clk = 0;
        rst = 1;
        load_x = 0;
        x_packed = 32'd0;
        start = 0;
        errors = 0;

        // Resultado esperado:
        // x = [3, -2, 5, 1]
        // h = [1, 2, 2, 1]
        // y = [3, 4, 7, 10, 10, 7, 1]

        expected = 56'h01070A0A070403;

        // Reset.
        #20;
        rst = 0;

        // Carrega a entrada.
        @(negedge clk);
        x_packed = 32'h0105FE03;
        load_x = 1;

        @(negedge clk);
        load_x = 0;

        // Inicia a convolução.
        start = 1;

        @(negedge clk);
        start = 0;

        // Aguarda a conclusão.
        timeout = 0;

        while (done !== 1'b1 && timeout < 100) begin
            @(posedge clk);
            timeout = timeout + 1;
        end

        #1;

        if (timeout >= 100) begin
            $display("ERRO: timeout aguardando done.");
            errors = errors + 1;
        end
        else begin
            $display("Convolucao finalizada.");
            $display("Resultado obtido:   %h", y_packed);
            $display("Resultado esperado: %h", expected);

            // Verifica cada amostra com tolerancia de 1 unidade.
            for (i = 0; i < 7; i = i + 1) begin
                diff = $signed(y_packed[i*8 +: 8])
                     - $signed(expected[i*8 +: 8]);

                if (diff < 0)
                    diff = -diff;

                if (diff > 1) begin
                    $display(
                        "ERRO em y[%0d]: obtido=%0d esperado=%0d",
                        i,
                        $signed(y_packed[i*8 +: 8]),
                        $signed(expected[i*8 +: 8])
                    );

                    errors = errors + 1;
                end
                else begin
                    $display(
                        "OK y[%0d]: obtido=%0d esperado=%0d",
                        i,
                        $signed(y_packed[i*8 +: 8]),
                        $signed(expected[i*8 +: 8])
                    );
                end
            end
        end

        // Resultado geral.
        $display("--------------------------------");

        if (errors == 0)
            $display("TESTE APROVADO!");
        else
            $display("TESTE REPROVADO: %0d erros.", errors);

        $display("--------------------------------");

        #20;
        $finish;
    end

endmodule
