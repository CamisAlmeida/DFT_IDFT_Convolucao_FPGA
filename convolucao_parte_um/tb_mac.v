`timescale 1ns/1ps

module tb_mac;

    reg               clk = 0;
    reg               clear, en;
    reg signed [7:0]  a, b;
    wire signed [11:0] acc;
    integer           erros = 0;

    // O circuito de teste 
    mac dut (.clk(clk), .clear(clear), .en(en), .a(a), .b(b), .acc(acc));

    // Clock de 50 MHz (período de 20 ns)
    always #10 clk = ~clk;

    // Aplica as entradas, espera um clock e confere o acumulador
    task passo(
        input               c,
        input               e,
        input signed [7:0]  ia,
        input signed [7:0]  ib,
        input signed [11:0] esperado
    );
    begin
        @(negedge clk);
        clear = c; en = e; a = ia; b = ib;
        @(posedge clk);
        #1;
        if (acc !== esperado) begin
            $display("ERRO  t=%0t: clear=%b en=%b a=%0d b=%0d -> acc=%0d (esperado %0d)",
                     $time, c, e, ia, ib, acc, esperado);
            erros = erros + 1;
        end else
            $display("ok    t=%0t: clear=%b en=%b a=%0d b=%0d -> acc=%0d",
                     $time, c, e, ia, ib, acc);
    end
    endtask

    initial begin
		  $dumpfile("tb_mac.vcd");
        $dumpvars(0, tb_mac);
		  
        clear = 0; en = 0; a = 0; b = 0;

        $display("1 - Inicializacao");
        passo(1, 0, 0, 0, 0);

        $display("2 - y[3] de x=[1,2,3,4]: 1*1 + 2*2 + 3*2 + 4*1 ");
        passo(0, 1, 1, 1,  1);
        passo(0, 1, 2, 2,  5);
        passo(0, 1, 3, 2, 11);
        passo(0, 1, 4, 1, 15);

        $display("3 - Com en=0 o acumulador mantem o valor");
        passo(0, 0, 100, 100, 15);

        $display("4 - Clear zera ");
        passo(1, 0, 5, 5, 0);

        $display("5 - Clear tem prioridade sobre en ");
        passo(1, 1, 5, 5, 0);

        $display("6 - Numeros negativos e valores grandes ");
        passo(0, 1,   -3,  2,   -6);
        passo(0, 1,   -4, -5,   14);
        passo(0, 1,  127,  6,  776);
        passo(0, 1, -128,  6,    8);

        $display(" 7 - Extremo negativo");
        passo(1, 0, 0, 0, 0);
        passo(0, 1, -128, 6, -768);

        $display("=================================");
        if (erros == 0) $display("TODOS OS TESTES PASSARAM");
        else            $display("FALHAS: %0d", erros);
        $display("=================================");
        $finish;
    end

endmodule