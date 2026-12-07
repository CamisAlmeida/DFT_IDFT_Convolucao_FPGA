`timescale 1ns/1ps

module tb_convolucao;

    reg         clk = 0;
    reg         rst_n, load, start;
    reg  [31:0] data_in;
    wire        busy, done;
    wire signed [7:0] y0, y1, y2, y3, y4, y5, y6;
    integer     erros = 0;
    integer     ciclos;

    // Circuito sob teste
    convolucao_direta dut (
        .clk(clk), .rst_n(rst_n), .load(load), .data_in(data_in),
        .start(start), .busy(busy), .done(done),
        .y0(y0), .y1(y1), .y2(y2), .y3(y3), .y4(y4), .y5(y5), .y6(y6)
    );

    // Clock de 50 MHz
    always #10 clk = ~clk;

    // Envia a palavra de 32 bits (pulso de load de um clock)
    task carrega(input [31:0] palavra);
    begin
        @(negedge clk);
        data_in = palavra;
        load = 1;
        @(negedge clk);
        load = 0;
    end
    endtask

    // Dá o start, espera o done e mede a latencia
    task roda;
    begin
        @(negedge clk);
        start = 1;
        @(posedge clk);          // start aceito neste clock
        #1;
        start = 0;
        if (busy !== 1'b1) begin
            $display("ERRO: busy deveria ser 1 logo apos o start");
            erros = erros + 1;
        end
        ciclos = 0;
        while (!done && ciclos < 200) begin
            @(posedge clk);
            #1;
            ciclos = ciclos + 1;
        end
        if (!done) begin
            $display("ERRO: done nao apareceu (timeout)");
            erros = erros + 1;
        end
        if (ciclos != 36) begin
            $display("ERRO: latencia = %0d ciclos (esperado 36)", ciclos);
            erros = erros + 1;
        end
        if (busy !== 1'b0) begin
            $display("ERRO: busy deveria ser 0 com done=1");
            erros = erros + 1;
        end
    end
    endtask

    // Compara y0..y6 com os valores esperados
    task confere(
        input [8*28-1:0]   nome,
        input signed [7:0] e0, e1, e2, e3, e4, e5, e6
    );
    begin
        if (y0 === e0 && y1 === e1 && y2 === e2 && y3 === e3 &&
            y4 === e4 && y5 === e5 && y6 === e6)
            $display("ok    %0s: y = [%0d, %0d, %0d, %0d, %0d, %0d, %0d]",
                     nome, y0, y1, y2, y3, y4, y5, y6);
        else begin
            $display("ERRO  %0s", nome);
            $display("      obtido  = [%0d, %0d, %0d, %0d, %0d, %0d, %0d]",
                     y0, y1, y2, y3, y4, y5, y6);
            $display("      esperado= [%0d, %0d, %0d, %0d, %0d, %0d, %0d]",
                     e0, e1, e2, e3, e4, e5, e6);
            erros = erros + 1;
        end
    end
    endtask

    initial begin
        $dumpfile("tb_convolucao.vcd");
        $dumpvars(0, tb_convolucao);

        rst_n = 0; load = 0; start = 0; data_in = 0;
        repeat (3) @(negedge clk);
        rst_n = 1;
        @(negedge clk);

        $display("--- 0. Estado apos o reset ---");
        if (done !== 1'b0 || busy !== 1'b0) begin
            $display("ERRO: busy e done deveriam ser 0 apos o reset");
            erros = erros + 1;
        end
        confere("saidas zeradas", 0, 0, 0, 0, 0, 0, 0);

        $display("--- 1. x = [1,2,3,4] ---");
        carrega(32'h04030201);
        roda;
        confere("x=[1,2,3,4]", 1, 4, 9, 15, 16, 11, 4);

        $display("--- 2. Entrada nula (segunda conta seguida, sem reset) ---");
        carrega(32'h00000000);
        roda;
        confere("x=[0,0,0,0]", 0, 0, 0, 0, 0, 0, 0);

        $display("--- 3. Impulso em x[0]: devolve o filtro ---");
        carrega(32'h00000001);
        roda;
        confere("impulso em x0", 1, 2, 2, 1, 0, 0, 0);

        $display("--- 4. Impulso em x[3]: filtro deslocado ---");
        carrega(32'h01000000);
        roda;
        confere("impulso em x3", 0, 0, 0, 1, 2, 2, 1);

        $display("--- 5. Valores positivos e negativos ---");
        carrega(32'h04FD02FF);      // x = [-1, 2, -3, 4]
        roda;
        confere("x=[-1,2,-3,4]", -1, 0, -1, 1, 4, 5, 4);

        $display("--- 6. Todos negativos ---");
        carrega(32'hFBFBFBFB);      // x = [-5,-5,-5,-5]
        roda;
        confere("x=[-5,-5,-5,-5]", -5, -15, -25, -30, -25, -15, -5);

        $display("--- 7. Sinais alternados ---");
        carrega(32'hEC14EC14);      // x = [20,-20,20,-20]
        roda;
        confere("x=[20,-20,20,-20]", 20, 20, 20, 0, -20, -20, -20);

        $display("--- 8. Reset no meio do calculo ---");
        carrega(32'h04030201);
        @(negedge clk);
        start = 1;
        @(posedge clk);
        #1;
        start = 0;
        repeat (10) @(posedge clk);
        #1;
        if (busy !== 1'b1) begin
            $display("ERRO: deveria estar ocupado 10 ciclos apos o start");
            erros = erros + 1;
        end
        @(negedge clk);
        rst_n = 0;
        @(posedge clk);
        #1;
        if (busy !== 1'b0 || done !== 1'b0) begin
            $display("ERRO: busy e done deveriam ser 0 apos o reset");
            erros = erros + 1;
        end
        confere("saidas apos reset", 0, 0, 0, 0, 0, 0, 0);
        @(negedge clk);
        rst_n = 1;

        $display("--- 9. Conta normal logo depois do reset ---");
        carrega(32'h04030201);
        roda;
        confere("x=[1,2,3,4] pos-reset", 1, 4, 9, 15, 16, 11, 4);

        $display("=================================");
        $display("Latencia medida: %0d ciclos (%0d ns a 50 MHz)", ciclos, ciclos * 20);
        if (erros == 0) $display("TODOS OS TESTES PASSARAM");
        else            $display("FALHAS: %0d", erros);
        $display("=================================");
        $finish;
    end

endmodule