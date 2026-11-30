# DFT e IDFT de 8 pontos em FPGA (DE10-Lite)

Projeto 2: DFT e IDFT de 8 pontos em Verilog, com o algoritmo Cooley–Tukey radix-2 (borboletas), para a placa DE10-Lite (MAX 10, `10M50DAF484C7G`). Os módulos serão usados pela outra dupla na etapa 4 do Projeto 1 (convolução pelo teorema da convolução, filtro `h = [1, 2, 2, 1]`).

## Status

| Item | Situação |
|---|---|
| DFT (`fft8`), borboletas e multiplicadores | Pronto, validado em simulação |
| IDFT (`idft8`) | Código pronto, modelo Python validado, **falta simular no Questa** |
| UART RX/TX, parser, buffers | Código pronto, **falta simular no Questa** |
| Formatador de resultados, FSM, módulo principal | A fazer |
| Compilação no Quartus, pinos, teste na placa | A fazer |

## Estrutura

```
DFT_IDFT/
  fft8.v             DFT de 8 pontos (entrada real), combinacional, DIT
  fft8c.v            FFT de 8 pontos com entrada complexa (base da IDFT)
  idft8.v            IDFT de 8 pontos, normalização por 8
  bfly_c.v           borboleta genérica (parâmetros: larguras e twiddle)
  butterflyW0..W3.v  borboletas da DFT, uma por twiddle
  cmulW1.v, cmulW3.v multiplicação complexa por W1 e W3 (Gauss, constantes)
  uart_rx.v          UART receptora (8N1)
  uart_tx.v          UART transmissora (8N1)
  cmd_parser.v       interpreta as linhas de texto do terminal
  input_buffer.v     guarda o vetor de entrada e o entrega em paralelo
  tb_*.v             testbenches
  arquitetura/       diagramas (visão geral, DFT, IDFT, borboleta, pipeline e controle)
python/
  fft.py             modelo bit-exato da DFT e comparação com numpy
  twiddles.py        twiddles em ponto fixo (Q1.14)
  idft.py            modelo bit-exato da IDFT e gerador de vetores de teste
vetores_fft8.hex     vetores de teste da DFT
idft_vetores.hex     vetores de teste da IDFT
```

## Como funciona

### DFT (`fft8`)
- Entrada: 8 amostras reais (16 bits com sinal; o enunciado usa 8 bits). Saída: 8 coeficientes complexos de 16 bits, em ordem natural.
- Decimação no tempo, 3 estágios de 4 borboletas. A ordem bit-reversa é feita só pelas ligações.
- Twiddles: W0 e W2 (−j) não usam multiplicador. W1 e W3 usam Gauss com as constantes em Q1.14 (`K = 11585`, aproximadamente 0,7071) e deslocamento `>>> 14`, com truncamento.
- Sem normalização.

### IDFT (`idft8`)
- Usa a troca de partes real e imaginária: `IDFT(Z) = swap(FFT(swap(Z))) / 8`, com `swap(a + jb) = b + ja`. Assim reaproveita os mesmos twiddles da FFT.
- Entrada: 8 coeficientes complexos de 16 bits. Saída: 8 amostras reais de 16 bits, já divididas por 8 (`>>> 3`, truncamento). A saída `res_bus` traz o resíduo imaginário, que deve ficar perto de zero.
- As larguras crescem por estágio, então nenhum estágio interno estoura. A saída de 16 bits é garantida para entrada hermitiana com `|Zr|` e `|Zi|` até 16384.

### Barramentos
Os módulos novos usam barramentos "achatados": o elemento `k` ocupa os bits `[k*W +: W]`, em ordem natural (índices 0 a 7).

## Comunicação com o terminal

Uma linha de texto por vetor, com palavras de 32 bits escritas como 8 dígitos hexadecimais:

```
F w0 w1<ENTER>                      DFT:  2 palavras
I w0 w1 w2 w3 w4 w5 w6 w7<ENTER>    IDFT: 8 palavras
```

- `F`/`f` e `I`/`i` escolhem a operação. Espaço, TAB e `,` são aceitos entre palavras.
- Linha incompleta, caractere inválido ou dado em excesso geram `frame_err` e o vetor parcial é descartado.

Empacotamento (menor índice nos bits menos significativos):

| Operação | Palavras |
|---|---|
| DFT | `w0 = {x3,x2,x1,x0}`, `w1 = {x7,x6,x5,x4}` (cada `x` com 8 bits) |
| IDFT, parte real | `w0 = {Zr1,Zr0}`, `w1 = {Zr3,Zr2}`, `w2 = {Zr5,Zr4}`, `w3 = {Zr7,Zr6}` |
| IDFT, parte imaginária | `w4 = {Zi1,Zi0}`, `w5 = {Zi3,Zi2}`, `w6 = {Zi5,Zi4}`, `w7 = {Zi7,Zi6}` |

Exemplo (DFT de `[1, 2, 3, 4, 5, 6, 7, 8]`):

```
F 04030201 08070605
```

A UART usa 8N1 e `CLK_HZ`/`BAUD` como parâmetros (padrão 50 MHz e 115200). O reset é ativo em nível baixo.

> **Atenção:** até onde sabemos, a DE10-Lite não tem uma UART ligada diretamente à FPGA. O enunciado fala em "USB-debug". Falta confirmar se será JTAG UART ou uma UART externa ligada aos pinos GPIO.

## Como simular (Questa)

1. Copie `vetores_fft8.hex` e `idft_vetores.hex` para a pasta de simulação (`simulation/questa`).
2. Compile os módulos e rode os testbenches:
   - `tb_fft8`: DFT completa contra o modelo Python (217 casos)
   - `tb_idft8`: IDFT contra o modelo Python (306 casos)
   - `tb_uart_parser`: loopback `uart_tx → uart_rx → cmd_parser → input_buffer`
   - `tb_butterflyW*`, `tb_cmulW*`: blocos aritméticos
3. Cada testbench imprime `PASSOU` ou `FALHOU`.

Para regenerar os vetores:

```
cd python
python fft.py       # confere a DFT contra numpy
python idft.py      # gera idft_vetores.hex e imprime os erros
```

Se mudar o número de casos, ajuste o parâmetro `N` do testbench.

## Precisão (modelo Python)

| Teste | Erro máximo |
|---|---|
| DFT contra `numpy.fft.fft` | 1,41 (módulo complexo) |
| IDFT contra `numpy.fft.ifft` | 1,1 LSB |
| Resíduo imaginário da IDFT | 1 LSB |
| Convolução (x → DFT → ×H → IDFT) contra a exata | 2 unidades inteiras |

## Pendências

- Simular `fft8`, `idft8` e os módulos de UART no Questa.
- Corrigir o `tb_butterflyW1`, que falha em 2 casos com ±16384 (fora da faixa válida).
- Formatador de resultados (texto hex) para a UART TX.
- FSM de controle (IDLE → LOAD → RUN → DONE) e módulo principal.
- Compilar no Quartus (o fitter falhou por excesso de pinos quando o topo é `fft8`), medir recursos e Fmax, atribuir clock e pinos.
- Combinar com a outra dupla o formato numérico, as interfaces e a latência.
- Atualizar o diagrama (hoje mostra pipeline e FSM, mas a `fft8` é combinacional).
- Remover do versionamento `db/`, `output_files/`, `simulation/` e arquivos `.bak`.
- Relatório com diagramas, resultados de validação, análise de latência, recursos e timing, e uma arquitetura alternativa.
