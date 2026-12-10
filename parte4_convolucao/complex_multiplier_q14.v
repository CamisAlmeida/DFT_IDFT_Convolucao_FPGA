// Multiplicador complexo para X[k] * H[k].
// X: inteiro com sinal de 16 bits.
// H: Q3.14 com sinal de 18 bits.
// Saida: Q14 com sinal de 32 bits (NAO deslocar por 14 aqui).
// A saida permanece em Q14 para preservar precisao na entrada da IDFT.

module complex_multiplier_q14 (
    input  signed [15:0] a_re,
    input  signed [15:0] a_im,
    input  signed [17:0] h_re,
    input  signed [17:0] h_im,
    output signed [31:0] y_re_q14,
    output signed [31:0] y_im_q14,
    output               overflow
);
    // Cada produto 16 x 18 precisa de 34 bits.
    // A largura do destino preserva o produto completo.
    wire signed [33:0] ac = a_re * h_re;
    wire signed [33:0] bd = a_im * h_im;
    wire signed [33:0] ad = a_re * h_im;
    wire signed [33:0] bc = a_im * h_re;

    wire signed [34:0] ac_ext = {ac[33], ac};
    wire signed [34:0] bd_ext = {bd[33], bd};
    wire signed [34:0] ad_ext = {ad[33], ad};
    wire signed [34:0] bc_ext = {bc[33], bc};

    wire signed [34:0] re_full = ac_ext - bd_ext;
    wire signed [34:0] im_full = ad_ext + bc_ext;

    // A faixa prevista para x[n] de 8 bits cabe em 32 bits Q14.
    assign y_re_q14 = re_full[31:0];
    assign y_im_q14 = im_full[31:0];

    assign overflow =
        (re_full[34:32] != {3{re_full[31]}}) ||
        (im_full[34:32] != {3{im_full[31]}});
endmodule
