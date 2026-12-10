vlib work

vlog ~/Faculdade/ArquiteturaNC/Projeto-2va/DFT_IDFT/*.v
vlog complex_multiplier_q14.v
vlog convolucao_fft_top.v
vlog tb_convolucao_fft_top.v

vsim -voptargs=+acc tb_convolucao_fft_top
run -all
