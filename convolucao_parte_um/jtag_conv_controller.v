
module jtag_conv_controller (
    input wire clk,
    input wire rst_n,

    // Interface Avalon-MM da JTAG UART
    output reg         jtag_chipselect,
    output reg         jtag_address,
    output reg         jtag_read_n,
    input wire [31:0]  jtag_readdata,
    output reg         jtag_write_n,
    output reg [31:0]  jtag_writedata,
    input wire         jtag_waitrequest,

    // Estado da operação completa
    output wire busy,
    output reg transaction_done,
	 
	 output wire [3:0] debug_state,
	 output wire [1:0] debug_rx_count,
	 output wire debug_conv_busy,
	 output wire debug_conv_done
);

    // ----------------------------------------
    // Estados da FSM
    // ----------------------------------------

    localparam IDLE         = 4'd0;
    localparam RX_REQ       = 4'd1;
    localparam RX_CHECK     = 4'd2;
    localparam LOAD_DATA    = 4'd3;
    localparam START_CONV   = 4'd4;
    localparam WAIT_DONE    = 4'd5;
    localparam TX_CTRL_REQ  = 4'd6;
    localparam TX_CTRL_CHECK= 4'd7;
    localparam TX_WRITE     = 4'd8;

    reg [3:0] state;

    // ----------------------------------------
    // Registradores de recepção
    // ----------------------------------------

    reg [31:0] rx_shift;
    reg [31:0] data_in;

    reg [1:0] rx_count;
    reg [31:0] read_data_reg;

    // ----------------------------------------
    // Sinais do convolutor
    // ----------------------------------------

    reg load;
    reg start;

    wire conv_busy;
    wire conv_done;

    wire signed [7:0] y0, y1, y2, y3;
    wire signed [7:0] y4, y5, y6;
	 
	 assign debug_state = state;
	 assign debug_rx_count = rx_count;
	 assign debug_conv_busy = conv_busy;
	 assign debug_conv_done = conv_done;

    convolucao_direta u_conv (
        .clk     (clk),
        .rst_n   (rst_n),
        .load    (load),
        .data_in (data_in),
        .start   (start),
        .busy    (conv_busy),
        .done    (conv_done),

        .y0(y0),
        .y1(y1),
        .y2(y2),
        .y3(y3),
        .y4(y4),
        .y5(y5),
        .y6(y6)
    );

    // Empacotamento dos resultados:
    // byte 0 = y0
    // byte 1 = y1
    // ...
    // byte 6 = y6

    wire [55:0] y_packed = {
        y6, y5, y4, y3, y2, y1, y0
    };

    reg [2:0] tx_index;

    // ----------------------------------------
    // Interface Avalon-MM
    // ----------------------------------------

    always @(*) begin

        jtag_chipselect = 1'b0;
        jtag_address    = 1'b0;
        jtag_read_n     = 1'b1;
        jtag_write_n    = 1'b1;
        jtag_writedata  = 32'd0;

        case (state)

            // Leitura do registrador de dados
            RX_REQ: begin
                jtag_chipselect = 1'b1;
                jtag_address    = 1'b0;
                jtag_read_n     = 1'b0;
            end

            // Leitura do registrador de controle
            TX_CTRL_REQ: begin
                jtag_chipselect = 1'b1;
                jtag_address    = 1'b1;
                jtag_read_n     = 1'b0;
            end

            // Escrita de um byte no registrador de dados
            TX_WRITE: begin
                jtag_chipselect = 1'b1;
                jtag_address    = 1'b0;
                jtag_write_n    = 1'b0;

                jtag_writedata = {
                    24'd0,
                    y_packed[tx_index * 8 +: 8]
                };
            end

        endcase
    end

    // ----------------------------------------
    // Máquina de estados principal
    // ----------------------------------------

    always @(posedge clk) begin

        if (!rst_n) begin

            state <= IDLE;

            rx_shift <= 32'd0;
            data_in <= 32'd0;
            rx_count <= 2'd0;

            read_data_reg <= 32'd0;

            tx_index <= 3'd0;

            load <= 1'b0;
            start <= 1'b0;

            transaction_done <= 1'b0;

        end else begin

            // Pulsos de um ciclo
            load <= 1'b0;
            start <= 1'b0;
            transaction_done <= 1'b0;

            case (state)

                // --------------------------------
                // Aguarda início da recepção
                // --------------------------------

                IDLE: begin
                    rx_count <= 2'd0;
                    tx_index <= 3'd0;
                    state <= RX_REQ;
                end

                // --------------------------------
                // Solicita leitura de um byte
                // --------------------------------

                RX_REQ: begin

                    if (!jtag_waitrequest) begin
                        read_data_reg <= jtag_readdata;
                        state <= RX_CHECK;
                    end

                end

                // --------------------------------
                // Verifica se existe byte disponível
                // --------------------------------

                RX_CHECK: begin

                    // RVALID = bit 15
                    if (read_data_reg[15]) begin

                        rx_shift <= {
                            rx_shift[23:0],
                            read_data_reg[7:0]
                        };

                        if (rx_count == 2'd3) begin

                            data_in <= {
                                rx_shift[23:0],
                                read_data_reg[7:0]
                            };

                            rx_count <= 2'd0;
                            state <= LOAD_DATA;

                        end else begin

                            rx_count <= rx_count + 1'b1;
                            state <= RX_REQ;

                        end

                    end else begin

                        // Nenhum byte disponível:
                        // tenta novamente.
                        state <= RX_REQ;

                    end

                end

                // --------------------------------
                // Carrega os dados no convolutor
                // --------------------------------

                LOAD_DATA: begin
                    load <= 1'b1;
                    state <= START_CONV;
                end

                // --------------------------------
                // Inicia a convolução
                // --------------------------------

                START_CONV: begin
                    start <= 1'b1;
                    state <= WAIT_DONE;
                end

                // --------------------------------
                // Aguarda o término da convolução
                // --------------------------------

                WAIT_DONE: begin

                    if (conv_done) begin
                        tx_index <= 3'd0;
                        state <= TX_CTRL_REQ;
                    end

                end

                // --------------------------------
                // Consulta espaço da FIFO de TX
                // --------------------------------

                TX_CTRL_REQ: begin

                    if (!jtag_waitrequest) begin
                        read_data_reg <= jtag_readdata;
                        state <= TX_CTRL_CHECK;
                    end

                end

                TX_CTRL_CHECK: begin

                    // WSPACE = bits [31:16]
                    if (|read_data_reg[31:16]) begin
                        state <= TX_WRITE;
                    end else begin
                        state <= TX_CTRL_REQ;
                    end

                end

                // --------------------------------
                // Envia um byte
                // --------------------------------

                TX_WRITE: begin

                    if (!jtag_waitrequest) begin

                        if (tx_index == 3'd6) begin

                            tx_index <= 3'd0;
                            rx_shift <= 32'd0;

                            transaction_done <= 1'b1;
                            state <= RX_REQ;

                        end else begin

                            tx_index <= tx_index + 1'b1;
                            state <= TX_CTRL_REQ;

                        end

                    end

                end

                default: begin
                    state <= IDLE;
                end

            endcase
        end
    end

    assign busy = (state != IDLE);

endmodule
