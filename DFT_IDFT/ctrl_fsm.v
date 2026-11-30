/**
FSM de controle do sistema

  IDLE   : espera um vetor completo no buffer (loaded_dft / loaded_idft) e o núcleo livre
           -> pulsa start do núcleo e clear do buffer (no mesmo ciclo: o núcleo captura
              a entrada na mesma borda em que o buffer é zerado)
  WAITC  : espera done do núcleo escolhido
           -> pulsa fmt_start (a saída do núcleo fica estável até o próximo start)
  WAITF  : espera fmt_done (linha inteira enviada pela UART) -> volta a IDLE

Todas as saídas são registradas. sel_idft = operação em andamento (0 = DFT, 1 = IDFT).
Um vetor novo recebido durante WAITC/WAITF fica no buffer até a FSM voltar a IDLE.
**/

module ctrl_fsm (clk, rst_n,
                 loaded_dft, loaded_idft,
                 dft_ready, idft_ready, dft_done, idft_done, fmt_done,
                 dft_start, idft_start, buf_clear, fmt_start, sel_idft, busy);

	input  clk, rst_n;
	input  loaded_dft, loaded_idft;
	input  dft_ready, idft_ready, dft_done, idft_done, fmt_done;
	output reg dft_start, idft_start, buf_clear, fmt_start, sel_idft;
	output busy;

	localparam [1:0] S_IDLE = 2'd0, S_WAITC = 2'd1, S_WAITF = 2'd2;
	reg [1:0] st;

	assign busy = (st != S_IDLE);

	always @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			st <= S_IDLE; dft_start <= 1'b0; idft_start <= 1'b0;
			buf_clear <= 1'b0; fmt_start <= 1'b0; sel_idft <= 1'b0;
		end else begin
			dft_start  <= 1'b0;
			idft_start <= 1'b0;
			buf_clear  <= 1'b0;
			fmt_start  <= 1'b0;

			case (st)
				S_IDLE: begin
					if (loaded_dft && dft_ready) begin
						dft_start <= 1'b1; buf_clear <= 1'b1;
						sel_idft <= 1'b0;  st <= S_WAITC;
					end else if (loaded_idft && idft_ready) begin
						idft_start <= 1'b1; buf_clear <= 1'b1;
						sel_idft <= 1'b1;   st <= S_WAITC;
					end
				end

				S_WAITC: begin
					if (sel_idft ? idft_done : dft_done) begin
						fmt_start <= 1'b1; st <= S_WAITF;
					end
				end

				S_WAITF: begin
					if (fmt_done) st <= S_IDLE;
				end

				default: st <= S_IDLE;
			endcase
		end
	end

endmodule
