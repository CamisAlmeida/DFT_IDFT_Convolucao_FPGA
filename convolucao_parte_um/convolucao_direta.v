module convolucao_direta (
    input  wire               clk,
    input  wire               rst_n,
    input  wire               load,
    input  wire        [31:0] data_in,
    input  wire               start,
    output wire               busy,
    output wire               done,
    output reg  signed [7:0]  y0, y1, y2, y3, y4, y5, y6
);

    // pegando as amostras da entrada 
    wire signed [7:0] x0, x1, x2, x3;
    reg_entrada u_reg (
        .clk(clk), .rst_n(rst_n), .load(load), .data_in(data_in),
        .x0(x0), .x1(x1), .x2(x2), .x3(x3)
    );

    //  Contadores 
    reg [2:0] n;   // de 0 a 6
    reg [1:0] k;   // de 0 a 3

    // d = n - k, com um bit extra para poder ser negativo
    wire signed [3:0] d = $signed({1'b0, n}) - $signed({2'b00, k});
    wire valido = (d >= 0) && (d <= 3);

    // mux de x[k] (trocar entre as amostras)
    reg signed [7:0] a_mac;
    always @(*) begin
        case (k)
            2'd0: a_mac = x0;
            2'd1: a_mac = x1;
            2'd2: a_mac = x2;
            default: a_mac = x3;
        endcase
    end

    // Tabela do filtro h = [1, 2, 2, 1]
    reg signed [7:0] b_mac;
    always @(*) begin
        case (d[1:0])
            2'd0: b_mac = 8'sd1;
            2'd1: b_mac = 8'sd2;
            2'd2: b_mac = 8'sd2;
            default: b_mac = 8'sd1;
        endcase
    end

    // FSM 
    localparam IDLE = 3'd0, INIT = 3'd1, CALC = 3'd2, SAVE = 3'd3, DONE = 3'd4;
    reg [2:0] estado;

    // sinais de controle do MAC (dependem só do estado)
    wire mac_clear = !rst_n ||
                 (estado == INIT) ||
                 (estado == SAVE);
    wire mac_en    = (estado == CALC) && valido;

    wire signed [11:0] acc;
    mac u_mac (
        .clk(clk), .clear(mac_clear), .en(mac_en),
        .a(a_mac), .b(b_mac), .acc(acc)
    );

    assign busy = (estado != IDLE) && (estado != DONE);
    assign done = (estado == DONE);

    always @(posedge clk) begin
        if (!rst_n) begin
            estado <= IDLE;
            n <= 3'd0;
            k <= 2'd0;
            y0 <= 8'sd0; y1 <= 8'sd0; y2 <= 8'sd0; y3 <= 8'sd0;
            y4 <= 8'sd0; y5 <= 8'sd0; y6 <= 8'sd0;
        end else begin
            case (estado)
                IDLE: if (start) estado <= INIT;

                INIT: begin
                    n <= 3'd0;
                    k <= 2'd0;
                    estado <= CALC;
                end

                CALC: begin
                    if (k == 2'd3) estado <= SAVE;
                    else           k <= k + 2'd1;
                end

                SAVE: begin
                    case (n)
                        3'd0: y0 <= acc[7:0];
                        3'd1: y1 <= acc[7:0];
                        3'd2: y2 <= acc[7:0];
                        3'd3: y3 <= acc[7:0];
                        3'd4: y4 <= acc[7:0];
                        3'd5: y5 <= acc[7:0];
                        default: y6 <= acc[7:0];
                    endcase
                    if (n == 3'd6) estado <= DONE;
                    else begin
                        n <= n + 3'd1;
                        k <= 2'd0;
                        estado <= CALC;
                    end
                end

                DONE: if (start) estado <= INIT;

                default: estado <= IDLE;
            endcase
        end
    end




endmodule