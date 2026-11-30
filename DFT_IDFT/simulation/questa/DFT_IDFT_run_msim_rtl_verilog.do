transcript on
if {[file exists rtl_work]} {
	vdel -lib rtl_work -all
}
vlib rtl_work
vmap work rtl_work

vlog  -work work +incdir+C:/camis/DFT_IDFT_Convolucao_FPGA/DFT_IDFT {C:/camis/DFT_IDFT_Convolucao_FPGA/DFT_IDFT/top.v}
vlog  -work work +incdir+C:/camis/DFT_IDFT_Convolucao_FPGA/DFT_IDFT {C:/camis/DFT_IDFT_Convolucao_FPGA/DFT_IDFT/result_formatter.v}
vlog  -work work +incdir+C:/camis/DFT_IDFT_Convolucao_FPGA/DFT_IDFT {C:/camis/DFT_IDFT_Convolucao_FPGA/DFT_IDFT/ctrl_fsm.v}
vlog  -work work +incdir+C:/camis/DFT_IDFT_Convolucao_FPGA/DFT_IDFT {C:/camis/DFT_IDFT_Convolucao_FPGA/DFT_IDFT/uart_tx.v}
vlog  -work work +incdir+C:/camis/DFT_IDFT_Convolucao_FPGA/DFT_IDFT {C:/camis/DFT_IDFT_Convolucao_FPGA/DFT_IDFT/uart_rx.v}
vlog  -work work +incdir+C:/camis/DFT_IDFT_Convolucao_FPGA/DFT_IDFT {C:/camis/DFT_IDFT_Convolucao_FPGA/DFT_IDFT/input_buffer.v}
vlog  -work work +incdir+C:/camis/DFT_IDFT_Convolucao_FPGA/DFT_IDFT {C:/camis/DFT_IDFT_Convolucao_FPGA/DFT_IDFT/idft8_core.v}
vlog  -work work +incdir+C:/camis/DFT_IDFT_Convolucao_FPGA/DFT_IDFT {C:/camis/DFT_IDFT_Convolucao_FPGA/DFT_IDFT/idft8.v}
vlog  -work work +incdir+C:/camis/DFT_IDFT_Convolucao_FPGA/DFT_IDFT {C:/camis/DFT_IDFT_Convolucao_FPGA/DFT_IDFT/fft8c.v}
vlog  -work work +incdir+C:/camis/DFT_IDFT_Convolucao_FPGA/DFT_IDFT {C:/camis/DFT_IDFT_Convolucao_FPGA/DFT_IDFT/dft8_core.v}
vlog  -work work +incdir+C:/camis/DFT_IDFT_Convolucao_FPGA/DFT_IDFT {C:/camis/DFT_IDFT_Convolucao_FPGA/DFT_IDFT/cmd_parser.v}
vlog  -work work +incdir+C:/camis/DFT_IDFT_Convolucao_FPGA/DFT_IDFT {C:/camis/DFT_IDFT_Convolucao_FPGA/DFT_IDFT/bfly_c.v}
vlog  -work work +incdir+C:/camis/DFT_IDFT_Convolucao_FPGA/DFT_IDFT {C:/camis/DFT_IDFT_Convolucao_FPGA/DFT_IDFT/cmulW1.v}
vlog  -work work +incdir+C:/camis/DFT_IDFT_Convolucao_FPGA/DFT_IDFT {C:/camis/DFT_IDFT_Convolucao_FPGA/DFT_IDFT/cmulW3.v}
vlog  -work work +incdir+C:/camis/DFT_IDFT_Convolucao_FPGA/DFT_IDFT {C:/camis/DFT_IDFT_Convolucao_FPGA/DFT_IDFT/butterflyW2.v}
vlog  -work work +incdir+C:/camis/DFT_IDFT_Convolucao_FPGA/DFT_IDFT {C:/camis/DFT_IDFT_Convolucao_FPGA/DFT_IDFT/butterflyW0.v}
vlog  -work work +incdir+C:/camis/DFT_IDFT_Convolucao_FPGA/DFT_IDFT {C:/camis/DFT_IDFT_Convolucao_FPGA/DFT_IDFT/butterflyW3.v}
vlog  -work work +incdir+C:/camis/DFT_IDFT_Convolucao_FPGA/DFT_IDFT {C:/camis/DFT_IDFT_Convolucao_FPGA/DFT_IDFT/butterflyW1.v}
vlog  -work work +incdir+C:/camis/DFT_IDFT_Convolucao_FPGA/DFT_IDFT {C:/camis/DFT_IDFT_Convolucao_FPGA/DFT_IDFT/fft8.v}

vlog  -work work +incdir+C:/camis/DFT_IDFT_Convolucao_FPGA/DFT_IDFT {C:/camis/DFT_IDFT_Convolucao_FPGA/DFT_IDFT/tb_top.v}

vsim -t 1ps -L altera_ver -L lpm_ver -L sgate_ver -L altera_mf_ver -L altera_lnsim_ver -L fiftyfivenm_ver -L rtl_work -L work -voptargs="+acc"  tb_top

add wave *
view structure
view signals
run -all
