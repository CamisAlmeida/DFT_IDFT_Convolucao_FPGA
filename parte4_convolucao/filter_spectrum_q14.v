// H[k] = DFT8([1, 2, 2, 1, 0, 0, 0, 0])
// Coeficientes quantizados em Q3.14: inteiro = round(H[k] * 2^14).
// A tabela preserva exatamente a simetria hermitiana.

module filter_spectrum_q14 (
    input  [2:0] k,
    output reg signed [17:0] h_re,
    output reg signed [17:0] h_im
);
    always @* begin
        case (k)
            3'd0: begin h_re =  18'sd98304; h_im =  18'sd0;     end
            3'd1: begin h_re =  18'sd27969; h_im = -18'sd67524; end
            3'd2: begin h_re = -18'sd16384; h_im = -18'sd16384; end
            3'd3: begin h_re =  18'sd4799;  h_im = -18'sd1988;  end
            3'd4: begin h_re =  18'sd0;     h_im =  18'sd0;     end
            3'd5: begin h_re =  18'sd4799;  h_im =  18'sd1988;  end
            3'd6: begin h_re = -18'sd16384; h_im =  18'sd16384; end
            3'd7: begin h_re =  18'sd27969; h_im =  18'sd67524; end
            default: begin h_re = 18'sd0; h_im = 18'sd0; end
        endcase
    end
endmodule
