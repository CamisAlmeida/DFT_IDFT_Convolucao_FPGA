`timescale 1ns/1ps

module tb_convolucao_fft_top;

    reg clk;
    reg rst;
    reg load_x;
    reg [31:0] x_packed;
    reg start;

    wire busy;
    wire done;
    wire valid;
    wire x_loaded;
    wire arith_overflow;
    wire [111:0] y_full_bus;
    wire [55:0] y_packed;
    wire signed [15:0] tail_sample;
    wire [255:0] idft_residual_bus;

    integer errors;
    integer tests;

    // DUT
    convolucao_fft_top dut (
        .clk(clk),
        .rst(rst),
        .load_x(load_x),
        .x_packed(x_packed),
        .start(start),
        .busy(busy),
        .done(done),
        .valid(valid),
        .x_loaded(x_loaded),
        .arith_overflow(arith_overflow),
        .y_full_bus(y_full_bus),
        .y_packed(y_packed),
        .tail_sample(tail_sample),
        .idft_residual_bus(idft_residual_bus)
    );

    // Clock de 50 MHz
    initial clk = 1'b0;
    always #10 clk = ~clk;

    // Carrega quatro amostras signed de 8 bits.
    // x0 ocupa os bits menos significativos.
    task load_samples;
        input integer x0;
        input integer x1;
        input integer x2;
        input integer x3;
        begin
            @(negedge clk);
            x_packed = {x3[7:0], x2[7:0], x1[7:0], x0[7:0]};
            load_x = 1'b1;

            @(negedge clk);
            load_x = 1'b0;

            @(posedge clk);
            #1;
            if (!x_loaded) begin
                $display("ERRO: x_loaded nao foi ativado.");
                errors = errors + 1;
            end
        end
    endtask

    // Aplica um pulso de start e aguarda a conclusao.
    task start_processing;
        integer timeout;
        begin
            @(negedge clk);
            start = 1'b1;

            @(negedge clk);
            start = 1'b0;

            timeout = 0;
            while (!done && timeout < 30) begin
                @(posedge clk);
                #1;
                timeout = timeout + 1;
            end

            if (!done) begin
                $display("ERRO: timeout aguardando done.");
                errors = errors + 1;
            end
            if (timeout >= 30)
                $display("  Timeout apos %0d ciclos.", timeout);
        end
    endtask

    // Compara uma amostra de 16 bits com a referencia.
    task check_sample;
        input integer index;
        input integer expected;
        integer actual;
        integer difference;
        begin
            actual = $signed(y_full_bus[index*16 +: 16]);
            difference = actual - expected;
            if (difference < 0)
                difference = -difference;

            if (difference > 2) begin
                $display("  ERRO y[%0d]: obtido=%0d esperado=%0d (erro=%0d)",
                         index, actual, expected, difference);
                errors = errors + 1;
            end else begin
                $display("  OK   y[%0d]: obtido=%0d esperado=%0d",
                         index, actual, expected);
            end
        end
    endtask

    // Executa um vetor completo e verifica as sete amostras da convolucao.
    task run_test;
        input [8*20-1:0] test_name;
        input integer x0;
        input integer x1;
        input integer x2;
        input integer x3;
        input integer e0;
        input integer e1;
        input integer e2;
        input integer e3;
        input integer e4;
        input integer e5;
        input integer e6;
        begin
            tests = tests + 1;
            $display("");
            $display("========================================");
            $display("Teste %0d: %0s", tests, test_name);
            $display("Entrada: [%0d, %0d, %0d, %0d]", x0, x1, x2, x3);

            load_samples(x0, x1, x2, x3);
            start_processing();

            if (done && valid) begin
                $display("Saida da convolucao:");
                check_sample(0, e0);
                check_sample(1, e1);
                check_sample(2, e2);
                check_sample(3, e3);
                check_sample(4, e4);
                check_sample(5, e5);
                check_sample(6, e6);

                if ((tail_sample > 2) || (tail_sample < -2)) begin
                    $display("  ERRO y[7]: residuo=%0d; esperado aproximadamente zero.",
                             tail_sample);
                    errors = errors + 1;
                end else begin
                    $display("  OK   y[7]: residuo=%0d", tail_sample);
                end

                if (arith_overflow) begin
                    $display("  ERRO: arith_overflow foi ativado.");
                    errors = errors + 1;
                end
            end else begin
                $display("ERRO: done/valid nao foram ativados corretamente.");
                errors = errors + 1;
            end

            if (busy) begin
                $display("ERRO: busy continua ativo apos done.");
                errors = errors + 1;
            end
        end
    endtask

    initial begin
        rst = 1'b1;
        load_x = 1'b0;
        x_packed = 32'd0;
        start = 1'b0;
        errors = 0;
        tests = 0;

        // Reset
        repeat (3) @(negedge clk);
        rst = 1'b0;
        repeat (2) @(negedge clk);

        // h[n] = [1, 2, 2, 1]
        run_test("Entrada nula",
                 0, 0, 0, 0,
                 0, 0, 0, 0, 0, 0, 0);

        run_test("Impulso unitario",
                 1, 0, 0, 0,
                 1, 2, 2, 1, 0, 0, 0);

        run_test("Entrada constante",
                 1, 1, 1, 1,
                 1, 3, 5, 6, 5, 3, 1);

        run_test("Entrada com negativos",
                 -1, 2, -3, 4,
                 -1, 0, -1, 1, 4, 5, 4);
		
			
        // Vetor calculado pela referencia Python
        // x = [3, -2, 5, 1]
        // h = [1, 2, 2, 1]
        // y = [3, 4, 7, 10, 10, 7, 1]

        run_test("Vetor adicional Python",
                 3, -2, 5, 1,
                 3, 4, 7, 10, 10, 7, 1);


        $display("");
        $display("========================================");
        $display("RESUMO: %0d testes executados; %0d erros.",
                 tests, errors);

        if (errors == 0)
            $display("RESULTADO: TODOS OS TESTES PASSARAM.");
        else
            $display("RESULTADO: EXISTEM FALHAS.");

        $finish;
    end

endmodule