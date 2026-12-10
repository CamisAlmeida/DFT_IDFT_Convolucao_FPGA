#!/bin/sh
set -eu

# Teste independente do multiplicador da Parte 4.
iverilog -g2012 -s tb_complex_multiplier_q14 -o tb_mult \
  complex_multiplier_q14.v tb_complex_multiplier_q14.v
vvp tb_mult

# FFT/IDFT não são fornecidas neste pacote. Estes nomes são os esperados
# pelo top-level; substitua/complete a lista conforme os arquivos do projeto.
FFT_IDFT_SOURCES="${FFT_IDFT_SOURCES:-fft8.v idft8.v}"
for source in $FFT_IDFT_SOURCES; do
  if [ ! -f "$source" ]; then
    echo "Dependência externa não encontrada: $source" >&2
    echo "Defina FFT_IDFT_SOURCES com os arquivos reais de FFT/IDFT e auxiliares." >&2
    exit 1
  fi
done

# A lista abaixo deve incluir também os auxiliares requeridos pelas
# implementações de FFT/IDFT importadas pelo grupo.
# Exemplo: FFT_IDFT_SOURCES="fft8.v butterfly.v idft8.v" ./simular_iverilog.sh
iverilog -g2012 -s tb_convolucao_fft_top -o tb_top \
  $FFT_IDFT_SOURCES \
  complex_multiplier_q14.v filter_spectrum_q14.v \
  convolucao_fft_top.v tb_convolucao_fft_top.v
vvp tb_top
