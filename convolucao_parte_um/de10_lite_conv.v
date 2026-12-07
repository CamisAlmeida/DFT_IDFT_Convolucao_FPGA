module de10_lite_conv (
    input  wire        MAX10_CLK1_50,
    input  wire [0:0]  KEY,
    output wire [9:0]  LEDR
);

    //reset sincronizado (KEY0 vale 0 quando pressionado)
    reg key_meta, key_sync;
    always @(posedge MAX10_CLK1_50) begin
        key_meta <= KEY[0];
        key_sync <= key_meta;
    end
    wire rst_n = key_sync;

    // sistema com JTAG e PIOs
    wire [31:0] data_word;     // palavra com as 4 amostras (vem do PC)
    wire [1:0]  ctrl;          // bit 0 = load, bit 1 = start (vem do PC)
    wire [31:0] res_a, res_b;  // resultados (vão para o PC)
    wire [1:0]  status;        // bit 0 = busy, bit 1 = done (vai para o PC)

    conv_io u_io (
        .clk_clk                               (MAX10_CLK1_50),
        .reset_reset_n                         (rst_n),
        .pio_data_external_connection_export   (data_word),
        .pio_ctrl_external_connection_export   (ctrl),
        .pio_resa_external_connection_export   (res_a),
        .pio_resb_external_connection_export   (res_b),
        .pio_status_external_connection_export (status)
    );

    // detecçao de borda: transforma o nível escrito pelo PC em pulso
    reg load_d, start_d;
    always @(posedge MAX10_CLK1_50) begin
        if (!rst_n) begin
            load_d  <= 1'b0;
            start_d <= 1'b0;
        end else begin
            load_d  <= ctrl[0];
            start_d <= ctrl[1];
        end
    end
    wire load_pulse  = ctrl[0] & ~load_d;
    wire start_pulse = ctrl[1] & ~start_d;

    // ---------- Convolutor ----------
    wire busy, done;
    wire signed [7:0] y0, y1, y2, y3, y4, y5, y6;

    convolucao_direta u_conv (
        .clk     (MAX10_CLK1_50),
        .rst_n   (rst_n),
        .load    (load_pulse),
        .data_in (data_word),
        .start   (start_pulse),
        .busy    (busy),
        .done    (done),
        .y0(y0), .y1(y1), .y2(y2), .y3(y3), .y4(y4), .y5(y5), .y6(y6)
    );

    //Resultados e status de volta ao PC
    assign res_a  = {y3, y2, y1, y0};
    assign res_b  = {8'd0, y6, y5, y4};
    assign status = {done, busy};

    // ---------- LEDs: 0 = busy, 1 = done 
    assign LEDR = {8'd0, done, busy};

endmodule