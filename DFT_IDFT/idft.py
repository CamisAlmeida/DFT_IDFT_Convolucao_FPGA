"""
Modelo bit-exato da IDFT de 8 pontos (idft8.v) e gerador de vetores de teste.

IDFT(Z) = swap( FFT( swap(Z) ) ) / 8,   swap(a + jb) = b + ja
Aritmética idêntica ao Verilog: truncamento (>>) nas rotações por W1/W3 e
na divisão por 8, sem saturação.

Saída: idft_vetores.hex  (32 palavras de 16 bits por caso:
       Zr[0..7], Zi[0..7], z[0..7] esperado, res[0..7] esperado)
"""
import numpy as np

K = 11585          # round(0.7071 * 2**14), Q1.14 (igual a twiddles.py)

def rot(br, bi, w):
    if w == 1: return (K*(br+bi)) >> 14, (K*(bi-br)) >> 14
    if w == 3: return (K*(bi-br)) >> 14, (-K*(br+bi)) >> 14

def bfly(a, b, w):
    (ar, ai), (br, bi) = a, b
    if   w == 0: tr, ti = br, bi
    elif w == 2: tr, ti = bi, -br
    else:        tr, ti = rot(br, bi, w)
    return (ar+tr, ai+ti), (ar-tr, ai-ti)

def fft8c(xr, xi):
    """FFT DIT radix-2, entrada complexa, mesma topologia do fft8c.v."""
    s = [(xr[i], xi[i]) for i in (0,4,2,6,1,5,3,7)]
    p = []
    for i in (0,2,4,6):
        a, b = bfly(s[i], s[i+1], 0); p += [a, b]
    e0,e2 = bfly(p[0],p[2],0); e1,e3 = bfly(p[1],p[3],2)
    o0,o2 = bfly(p[4],p[6],0); o1,o3 = bfly(p[5],p[7],2)
    X0,X4 = bfly(e0,o0,0); X1,X5 = bfly(e1,o1,1)
    X2,X6 = bfly(e2,o2,2); X3,X7 = bfly(e3,o3,3)
    return [X0,X1,X2,X3,X4,X5,X6,X7]

def to_s16(v):
    v &= 0xFFFF
    return v - 0x10000 if v & 0x8000 else v

def idft8_hw(Zr, Zi):
    F = fft8c(list(Zi), list(Zr))                 # entrada trocada (swap)
    z   = [to_s16(f[1] >> 3) for f in F]          # parte real de swap(F)/8
    res = [to_s16(f[0] >> 3) for f in F]          # resíduo imaginário
    return z, res

def fft8_real_hw(x):                              # DFT do projeto (fft8.v)
    F = fft8c(list(x), [0]*8)
    return [f[0] for f in F], [f[1] for f in F]

def hermitiano(rng, lim):
    zr = [0]*8; zi = [0]*8
    zr[0] = int(rng.integers(-lim, lim+1)); zr[4] = int(rng.integers(-lim, lim+1))
    for k in (1,2,3):
        zr[k] = int(rng.integers(-lim, lim+1)); zi[k] = int(rng.integers(-lim, lim+1))
        zr[8-k] = zr[k]; zi[8-k] = -zi[k]
    return zr, zi

if __name__ == "__main__":
    rng = np.random.default_rng(7)
    casos = []                                    # (Zr, Zi)
    casos.append(([0]*8, [0]*8))                  # espectro nulo
    casos.append(([1000]+[0]*7, [0]*8))           # só índice 0
    casos.append(([0,0,0,0,800,0,0,0], [0]*8))    # só índice 4 (real)
    for k in (1,2,3):                             # pares conjugados
        zr=[0]*8; zi=[0]*8
        zr[k]=300; zi[k]=-200; zr[8-k]=300; zi[8-k]=200
        casos.append((zr, zi))
    hp = np.array([1,2,2,1,0,0,0,0]); H = np.fft.fft(hp)
    ys = []                                       # convolução (referência exata)
    for _ in range(100):                          # DFT -> IDFT de sequências reais
        x = [int(v) for v in rng.integers(-128,128,8)]
        Xr, Xi = fft8_real_hw(x)
        casos.append((Xr, Xi))
    for _ in range(100):                          # Y = X*H (aplicação do Projeto 1)
        x = [int(v) for v in rng.integers(-128,128,4)] + [0]*4
        Xr, Xi = fft8_real_hw(x)
        Y = [complex(Xr[k], Xi[k]) * H[k] for k in range(8)]
        Yr = [0]*8; Yi = [0]*8
        for k in range(0,5):
            Yr[k] = int(round(Y[k].real)); Yi[k] = int(round(Y[k].imag))
        Yi[0] = 0; Yi[4] = 0
        for k in (1,2,3): Yr[8-k] = Yr[k]; Yi[8-k] = -Yi[k]
        casos.append((Yr, Yi)); ys.append(np.convolve(x[:4],[1,2,2,1]))
    for _ in range(100):                          # hermitianos aleatórios
        casos.append(hermitiano(rng, 16384))

    emax = 0.0; rmax = 0
    with open("idft_vetores.hex","w") as f:
        for Zr, Zi in casos:
            z, res = idft8_hw(Zr, Zi)
            ref = np.fft.ifft(np.array(Zr)+1j*np.array(Zi))
            emax = max(emax, np.max(np.abs(np.array(z)-ref.real)))
            rmax = max(rmax, max(abs(r) for r in res))
            w = [v & 0xFFFF for v in list(Zr)+list(Zi)+z+res]
            f.write(" ".join(f"{v:04x}" for v in w) + "\n")
    print("casos:", len(casos))
    print("erro max |z_hw - numpy.ifft| :", round(float(emax),3))
    print("residuo imaginario max (LSB)  :", rmax)

    # caminho completo do Projeto 1: x(4) -> DFT -> *H -> IDFT  vs convolução exata
    emax2 = 0
    for i, y in enumerate(ys):
        z, _ = idft8_hw(*casos[3+3+100+i])
        emax2 = max(emax2, max(abs(z[n]-y[n]) for n in range(7)))
    print("erro max na convolucao (inteiros):", emax2)

    # limite de faixa: pior caso de overflow na saida de 16 bits
    pior = 0
    for _ in range(20000):
        zr, zi = hermitiano(rng, 16384)
        z,_ = idft8_hw(zr, zi)
        ref = np.fft.ifft(np.array(zr)+1j*np.array(zi)).real
        pior = max(pior, np.max(np.abs(np.array(z)-ref)))
    print("erro max (|Z|<=16384, 20000 casos):", round(float(pior),3))
