// Nucleo da Etapa 4: convolucao linear pelo teorema da convolucao.
// Interface paralela para integracao com o parser/UART do projeto.
// load_x captura {x3,x2,x1,x0}; x0 ocupa os bits menos significativos.
// start deve ser um pulso. rst e assincrono, ativo em nivel alto.

module convolucao_fft_top (
    input  wire        clk,
    input  wire        rst,
    input  wire        load_x,
    input  wire [31:0] x_packed,
    input  wire        start,
    output wire        busy,
    output reg         done,
    output reg         valid,
    output reg         x_loaded,
    output reg         arith_overflow,
    output wire [111:0] y_full_bus,       // y[0..6], 16 bits por amostra
    output wire [55:0]  y_packed,         // y[0..6], 8 bits por amostra
    output wire signed [15:0] tail_sample, // y[7], idealmente zero
    output wire [255:0] idft_residual_bus // residuo imaginario bruto em Q14
);
    localparam ST_IDLE       = 2'd0;
    localparam ST_DFT_CAPTURE= 2'd1;
    localparam ST_MULTIPLY   = 2'd2;
    localparam ST_IDFT_CAPTURE=2'd3;

    reg [1:0] state;
    reg [2:0] bin_index;
    reg start_d;
    wire start_pulse = start & ~start_d;

    reg signed [15:0] x0_reg, x1_reg, x2_reg, x3_reg;

    wire signed [15:0] X0r, X0i, X1r, X1i, X2r, X2i, X3r, X3i;
    wire signed [15:0] X4r, X4i, X5r, X5i, X6r, X6i, X7r, X7i;
    wire [127:0] fft_re_bus;
    wire [127:0] fft_im_bus;

    reg signed [15:0] x_re_mem [0:7];
    reg signed [15:0] x_im_mem [0:7];
    reg signed [31:0] y_re_mem [0:7];
    reg signed [31:0] y_im_mem [0:7];
    reg signed [15:0] result_mem [0:7];

    wire signed [15:0] x_re_selected;
    wire signed [15:0] x_im_selected;
    wire signed [17:0] h_re_selected;
    wire signed [17:0] h_im_selected;
    wire signed [31:0] product_re_q14;
    wire signed [31:0] product_im_q14;
    wire mult_overflow;

    wire [255:0] idft_re_bus;
    wire [255:0] idft_im_bus;
    wire [255:0] idft_z_bus;
    wire [255:0] idft_im_bus_out;

    integer i;

    // Parte real de H[k] em Q14 (18 bits com sinal).
    function signed [17:0] filter_re_q14;
        input [2:0] k;
        begin
            case (k)
                3'd0: filter_re_q14 =  18'sd98304; //  6.00000000
                3'd1: filter_re_q14 =  18'sd27969; //  1.70710678
                3'd2: filter_re_q14 = -18'sd16384; // -1.00000000
                3'd3: filter_re_q14 =  18'sd4799;  //  0.29289322
                3'd4: filter_re_q14 =  18'sd0;
                3'd5: filter_re_q14 =  18'sd4799;  //  0.29289322
                3'd6: filter_re_q14 = -18'sd16384; // -1.00000000
                3'd7: filter_re_q14 =  18'sd27969; //  1.70710678
            endcase
        end
    endfunction

    // Parte imaginaria de H[k] em Q14.
    function signed [17:0] filter_im_q14;
        input [2:0] k;
        begin
            case (k)
                3'd0: filter_im_q14 =  18'sd0;
                3'd1: filter_im_q14 = -18'sd67524; // -4.12132034
                3'd2: filter_im_q14 = -18'sd16384; // -1.00000000
                3'd3: filter_im_q14 = -18'sd1988;  // -0.12132034
                3'd4: filter_im_q14 =  18'sd0;
                3'd5: filter_im_q14 =  18'sd1988;  //  0.12132034
                3'd6: filter_im_q14 =  18'sd16384; //  1.00000000
                3'd7: filter_im_q14 =  18'sd67524; //  4.12132034
            endcase
        end
    endfunction

    assign busy = (state != ST_IDLE);

    // DFT real de 8 pontos, sem normalizacao.
    fft8 dft (
        .x0(x0_reg), .x1(x1_reg), .x2(x2_reg), .x3(x3_reg),
        .x4(16'sd0), .x5(16'sd0), .x6(16'sd0), .x7(16'sd0),
        .X0r(X0r), .X0i(X0i), .X1r(X1r), .X1i(X1i),
        .X2r(X2r), .X2i(X2i), .X3r(X3r), .X3i(X3i),
        .X4r(X4r), .X4i(X4i), .X5r(X5r), .X5i(X5i),
        .X6r(X6r), .X6i(X6i), .X7r(X7r), .X7i(X7i)
    );

    assign fft_re_bus[ 15:  0] = X0r;
    assign fft_re_bus[ 31: 16] = X1r;
    assign fft_re_bus[ 47: 32] = X2r;
    assign fft_re_bus[ 63: 48] = X3r;
    assign fft_re_bus[ 79: 64] = X4r;
    assign fft_re_bus[ 95: 80] = X5r;
    assign fft_re_bus[111: 96] = X6r;
    assign fft_re_bus[127:112] = X7r;

    assign fft_im_bus[ 15:  0] = X0i;
    assign fft_im_bus[ 31: 16] = X1i;
    assign fft_im_bus[ 47: 32] = X2i;
    assign fft_im_bus[ 63: 48] = X3i;
    assign fft_im_bus[ 79: 64] = X4i;
    assign fft_im_bus[ 95: 80] = X5i;
    assign fft_im_bus[111: 96] = X6i;
    assign fft_im_bus[127:112] = X7i;

    // Um unico multiplicador complexo e uma tabela fixa de H[k].
    assign x_re_selected = x_re_mem[bin_index];
    assign x_im_selected = x_im_mem[bin_index];

    // Espectro fixo do filtro h = [1, 2, 2, 1], em Q14.
    // Os coeficientes foram calculados previamente e ficam locais ao top.
    assign h_re_selected = filter_re_q14(bin_index);
    assign h_im_selected = filter_im_q14(bin_index);

    complex_multiplier_q14 complex_mult (
        .a_re(x_re_selected), .a_im(x_im_selected),
        .h_re(h_re_selected), .h_im(h_im_selected),
        .y_re_q14(product_re_q14), .y_im_q14(product_im_q14),
        .overflow(mult_overflow)
    );

    // Barramentos achatados para a interface do idft8.
    genvar g;
    generate
        for (g = 0; g < 8; g = g + 1) begin : g_idft_bus
            assign idft_re_bus[g*32 +: 32] = y_re_mem[g];
            assign idft_im_bus[g*32 +: 32] = y_im_mem[g];
            if (g < 7) begin : g_output_sample
                assign y_full_bus[g*16 +: 16] = result_mem[g];
                assign y_packed[g*8 +: 8] = result_mem[g][7:0];
            end
        end
    endgenerate

    // IW=32: os dados de entrada estao em Q14. A IDFT mantem essa escala
    // ate a saida, onde o top-level arredonda e remove os 14 bits fracionarios.
    idft8 #(.IW(32)) idft (
        .Zr_bus(idft_re_bus), .Zi_bus(idft_im_bus),
        .z_bus(idft_z_bus), .res_bus(idft_im_bus_out)
    );

    assign idft_residual_bus = idft_im_bus_out;
    assign tail_sample = result_mem[7];


    // Converte Q14 para inteiro com arredondamento ao mais proximo.
    // Para negativos, 8191 evita assimetria no ponto medio.
    function signed [15:0] q14_to_int;
        input signed [31:0] value_q14;
        reg signed [32:0] temp;
        begin
            if (value_q14 < 0)
                temp = {value_q14[31], value_q14} + 33'sd8191;
            else
                temp = {value_q14[31], value_q14} + 33'sd8192;
            q14_to_int = temp >>> 14;
        end
    endfunction

    // Controle sequencial. Latencia: 10 ciclos de clock desde a aceitacao
    // de start ate done: 1 captura da DFT + 8 multiplicacoes + 1 captura IDFT.
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            state          <= ST_IDLE;
            bin_index      <= 3'd0;
            start_d        <= 1'b0;
            x0_reg         <= 16'sd0;
            x1_reg         <= 16'sd0;
            x2_reg         <= 16'sd0;
            x3_reg         <= 16'sd0;
            x_loaded       <= 1'b0;
            done           <= 1'b0;
            valid          <= 1'b0;
            arith_overflow <= 1'b0;
            for (i = 0; i < 8; i = i + 1) begin
                x_re_mem[i] <= 16'sd0;
                x_im_mem[i] <= 16'sd0;
                y_re_mem[i] <= 32'sd0;
                y_im_mem[i] <= 32'sd0;
                result_mem[i] <= 16'sd0;
            end
        end else begin
            start_d <= start;
            done <= 1'b0;

            case (state)
                ST_IDLE: begin
                    if (load_x) begin
                        // Empacotamento igual ao README do projeto:
                        // x0 = bits 7:0; x1 = 15:8; x2 = 23:16; x3 = 31:24.
                        x0_reg <= {{8{x_packed[7]}},  x_packed[7:0]};
                        x1_reg <= {{8{x_packed[15]}}, x_packed[15:8]};
                        x2_reg <= {{8{x_packed[23]}}, x_packed[23:16]};
                        x3_reg <= {{8{x_packed[31]}}, x_packed[31:24]};
                        x_loaded <= 1'b1;
                        valid <= 1'b0;
                    end else if (start_pulse && x_loaded) begin
                        state <= ST_DFT_CAPTURE;
                        bin_index <= 3'd0;
                        done <= 1'b0;
                        valid <= 1'b0;
                        arith_overflow <= 1'b0;
                    end
                end

                ST_DFT_CAPTURE: begin
                    for (i = 0; i < 8; i = i + 1) begin
                        x_re_mem[i] <= $signed(fft_re_bus[i*16 +: 16]);
                        x_im_mem[i] <= $signed(fft_im_bus[i*16 +: 16]);
                    end
                    bin_index <= 3'd0;
                    state <= ST_MULTIPLY;
                end

                ST_MULTIPLY: begin
                    y_re_mem[bin_index] <= product_re_q14;
                    y_im_mem[bin_index] <= product_im_q14;
                    if (mult_overflow)
                        arith_overflow <= 1'b1;

                    if (bin_index == 3'd7) begin
                        state <= ST_IDFT_CAPTURE;
                    end else begin
                        bin_index <= bin_index + 3'd1;
                    end
                end

                ST_IDFT_CAPTURE: begin
                    for (i = 0; i < 8; i = i + 1) begin
                        // Arredondamento ao inteiro mais proximo antes de
                        // remover a escala Q14. O mesmo bias e aplicado a
                        // valores positivos e negativos.
                        result_mem[i] <= q14_to_int($signed(idft_z_bus[i*32 +: 32]));
                    end
                    done <= 1'b1;
                    valid <= 1'b1;
                    state <= ST_IDLE;
                end

                default: state <= ST_IDLE;
            endcase
        end
    end
endmodule