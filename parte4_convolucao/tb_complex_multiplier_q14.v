`timescale 1ns/1ps
module tb_complex_multiplier_q14;
    reg signed [15:0] a_re, a_im;
    reg signed [17:0] h_re, h_im;
    wire signed [31:0] y_re_q14, y_im_q14;
    wire overflow;

    complex_multiplier_q14 dut (
        .a_re(a_re), .a_im(a_im), .h_re(h_re), .h_im(h_im),
        .y_re_q14(y_re_q14), .y_im_q14(y_im_q14), .overflow(overflow)
    );

    initial begin
        a_re = 16'sd2; a_im = 16'sd3;
        h_re = 18'sd16384; h_im = 18'sd32768; // 1 + j2 em Q14
        #1;
        if (y_re_q14 !== -32'sd65536 || y_im_q14 !== 32'sd114688 || overflow)
            $fatal(1, "Falha no multiplicador: re=%0d im=%0d ov=%b", y_re_q14, y_im_q14, overflow);

        a_re = -16'sd4; a_im = 16'sd5;
        h_re = 18'sd98304; h_im = 18'sd0; // 6 + j0 em Q14
        #1;
        if (y_re_q14 !== -32'sd393216 || y_im_q14 !== 32'sd491520 || overflow)
            $fatal(1, "Falha no segundo teste: re=%0d im=%0d ov=%b", y_re_q14, y_im_q14, overflow);

        $display("PASSOU: multiplicador complexo Q14");
        $finish;
    end
endmodule
