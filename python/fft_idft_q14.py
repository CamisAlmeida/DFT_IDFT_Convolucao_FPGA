#!/usr/bin/env python3
"""
Modelo bit-accurate dos nucleos DFT-8 / IDFT-8 e comparacao com numpy.

Substitui fft.py e idft.py (que mediam a versao antiga de 16 bits inteiros).
Modela as DUAS versoes para comparar:
  - v1: inteiros de 16 bits           (dft8_core / idft8_core)
  - v2: Q17.14, 32 bits (14 fracionarios)  (dft8_core_q / idft8_core_q)

Mesma aritmetica do Verilog: fatores de rotacao Q1.14 (K = 11585),
>>> 14 com floor (o >> do Python em inteiros e floor), IDFT = FFT com
real/imaginario trocados + >>> 3.

Uso:  python3 fft_idft_q14.py
"""
import numpy as np

K = 11585                      # 0.7071 em Q1.14 (round(0.70710678 * 16384))
FRAC = 14
ONE = 1 << FRAC


def wrap(v, bits):
    """Trunca para 'bits' bits com sinal (como cortar o barramento no Verilog)."""
    m = 1 << bits
    v &= m - 1
    return v - m if v >> (bits - 1) else v


def bfly(a, b, tw, wb=None):
    """Borboleta DIT: X = A + W*B, Y = A - W*B. a, b = (re, im). Igual ao bfly_c."""
    ar, ai = a
    br, bi = b
    if tw == 0:
        tr, ti = br, bi
    elif tw == 2:
        tr, ti = bi, -br
    elif tw == 1:
        tr, ti = (K * (br + bi)) >> FRAC, (K * (bi - br)) >> FRAC
    else:  # tw == 3
        tr, ti = (K * (bi - br)) >> FRAC, (-(K * (br + bi))) >> FRAC
    x = (ar + tr, ai + ti)
    y = (ar - tr, ai - ti)
    if wb:
        x = (wrap(x[0], wb), wrap(x[1], wb))
        y = (wrap(y[0], wb), wrap(y[1], wb))
    return x, y


def fft8(xr, xi, stage_bits=None):
    """FFT 8 pontos DIT, mesma topologia do fft8c.v. Entradas/saidas em ordem natural.
    stage_bits: se dado, trunca cada estagio (o fft8.v antigo cortava em 16 bits)."""
    x = [(xr[k], xi[k]) for k in range(8)]
    # estagio 1 (entrada bit-reversa)
    p = [None] * 8
    p[0], p[1] = bfly(x[0], x[4], 0, stage_bits)
    p[2], p[3] = bfly(x[2], x[6], 0, stage_bits)
    p[4], p[5] = bfly(x[1], x[5], 0, stage_bits)
    p[6], p[7] = bfly(x[3], x[7], 0, stage_bits)
    # estagio 2
    e = [None] * 4
    o = [None] * 4
    e[0], e[2] = bfly(p[0], p[2], 0, stage_bits)
    e[1], e[3] = bfly(p[1], p[3], 2, stage_bits)
    o[0], o[2] = bfly(p[4], p[6], 0, stage_bits)
    o[1], o[3] = bfly(p[5], p[7], 2, stage_bits)
    # estagio 3
    X = [None] * 8
    X[0], X[4] = bfly(e[0], o[0], 0, stage_bits)
    X[1], X[5] = bfly(e[1], o[1], 1, stage_bits)
    X[2], X[6] = bfly(e[2], o[2], 2, stage_bits)
    X[3], X[7] = bfly(e[3], o[3], 3, stage_bits)
    return [c[0] for c in X], [c[1] for c in X]


class Core:
    """Um 'nucleo': v1 (16 bits inteiro) ou v2 (32 bits Q17.14)."""

    def __init__(self, name, bits, scale_shift, stage_bits):
        self.name, self.bits, self.ss, self.sb = name, bits, scale_shift, stage_bits

    def dft(self, x):
        """x: 8 inteiros (amostras). Retorna (Xr, Xi) nas unidades da porta."""
        xr = [wrap(v << self.ss, self.bits) for v in x]
        Fr, Fi = fft8(xr, [0] * 8, self.sb)
        return [wrap(v, self.bits) for v in Fr], [wrap(v, self.bits) for v in Fi]

    def idft(self, Zr, Zi):
        """Zr, Zi: 8 valores nas unidades da porta. Retorna (z, res)."""
        Fr, Fi = fft8(Zi, Zr, self.sb)          # troca re/im na entrada
        z = [wrap(v >> 3, self.bits) for v in Fi]   # troca de volta + /8
        res = [wrap(v >> 3, self.bits) for v in Fr]
        return z, res

    def to_real(self, v):
        return v / float(1 << self.ss)

    def to_int(self, v):
        """Conversao final para inteiro: v1 ja e inteiro; v2 arredonda (z+8192)>>14."""
        return (v + (1 << (self.ss - 1))) >> self.ss if self.ss else v


V1 = Core("v1 16 bits", 16, 0, 16)
V2 = Core("v2 Q17.14 ", 32, FRAC, None)

H_TAPS = [1, 2, 2, 1]


def H_quant():
    """H[k] = DFT8([1,2,2,1,0,0,0,0]) quantizado em Q.14, hermitiano."""
    H = np.fft.fft(H_TAPS + [0] * 4)
    Hr = [int(np.floor(H[k].real * ONE + 0.5)) for k in range(5)]
    Hi = [int(np.floor(H[k].imag * ONE + 0.5)) for k in range(5)]
    Hi[0] = Hi[4] = 0
    for k in range(5, 8):
        Hr.append(Hr[8 - k])
        Hi.append(-Hi[8 - k])
    return Hr, Hi


def make_Y(core, Xr, Xi):
    """Y[k] = X[k]*H[k], na escala da porta, com simetria hermitiana preservada."""
    Hr, Hi = H_quant()
    Yr, Yi = [0] * 8, [0] * 8
    for k in range(5):
        # X na escala da porta; H em Q.14 -> produto em escala*2^14, volta com round
        vr = Xr[k] * Hr[k] - Xi[k] * Hi[k]
        vi = Xr[k] * Hi[k] + Xi[k] * Hr[k]
        Yr[k] = (vr + (ONE >> 1)) >> FRAC
        Yi[k] = (vi + (ONE >> 1)) >> FRAC
    Yi[0] = Yi[4] = 0
    for k in range(5, 8):
        Yr[k], Yi[k] = Yr[8 - k], -Yi[8 - k]
    return Yr, Yi


# ---------------------------------------------------------------- vetores
def vetores_dft(rng, n_rand=2000):
    v = []
    v.append(("nula", [0] * 8))
    for p in range(8):
        v.append((f"impulso[{p}]=127", [127 if i == p else 0 for i in range(8)]))
        v.append((f"impulso[{p}]=-128", [-128 if i == p else 0 for i in range(8)]))
    for c in (1, 127, -128):
        v.append((f"constante {c}", [c] * 8))
    v.append(("alternada +-", [127, -128] * 4))
    v.append(("4 amostras + 4 zeros", [1, 2, 3, 4, 0, 0, 0, 0]))
    for _ in range(n_rand):
        v.append(("aleatorio 8", list(rng.integers(-128, 128, 8))))
    for _ in range(n_rand // 4):
        v.append(("aleatorio 4+zeros", list(rng.integers(-128, 128, 4)) + [0] * 4))
    return [(n, [int(a) for a in x]) for n, x in v]


def teste_dft(rng):
    print("=" * 66)
    print("DFT x numpy.fft.fft  (erro em LSB, real e imaginario separados)")
    print("=" * 66)
    vecs = vetores_dft(rng)
    for core in (V1, V2):
        er = ei = 0.0
        er_int = ei_int = 0
        for _, x in vecs:
            Xr, Xi = core.dft(x)
            ref = np.fft.fft(x)
            for k in range(8):
                er = max(er, abs(core.to_real(Xr[k]) - ref[k].real))
                ei = max(ei, abs(core.to_real(Xi[k]) - ref[k].imag))
                # apos a conversao final para inteiro
                er_int = max(er_int, abs(core.to_int(Xr[k]) - np.floor(ref[k].real + 0.5)))
                ei_int = max(ei_int, abs(core.to_int(Xi[k]) - np.floor(ref[k].imag + 0.5)))
        print(f"{core.name}: casos={len(vecs)}  erro max real={er:.4f}  imag={ei:.4f}"
              f"   | apos arredondar p/ inteiro: real={er_int:.0f} imag={ei_int:.0f}")
    # Xi[0] e Xi[4] devem ser exatamente 0 para entrada real
    ok = all(V2.dft(x)[1][0] == 0 and V2.dft(x)[1][4] == 0 for _, x in vecs)
    print("Xi[0] = Xi[4] = 0 exato (v2):", ok)


def teste_idft(rng):
    print("=" * 66)
    print("IDFT x numpy.fft.ifft  (entradas com simetria hermitiana)")
    print("=" * 66)
    casos = []
    casos.append(("espectro nulo", [0] * 8, [0] * 8))
    casos.append(("so Z[0]", [800] + [0] * 7, [0] * 8))
    for k in range(1, 4):
        zr = [0] * 8; zi = [0] * 8
        zr[k], zi[k] = 300, -200
        zr[8 - k], zi[8 - k] = 300, 200
        casos.append((f"par conjugado k={k}", zr, zi))
    for _ in range(2000):                       # DFT de sequencia real (hardware v2)
        x = [int(a) for a in rng.integers(-128, 128, 8)]
        Xr, Xi = V2.dft(x)
        # quantiza para inteiro com arredondamento e preserva a simetria hermitiana
        zr = [(v + (ONE >> 1)) >> FRAC for v in Xr[:5]]
        zi = [(v + (ONE >> 1)) >> FRAC for v in Xi[:5]]
        zi[0] = zi[4] = 0
        zr += [zr[3], zr[2], zr[1]]
        zi += [-zi[3], -zi[2], -zi[1]]
        casos.append(("espectro de DFT", zr, zi))
    for core in (V1, V2):
        er = res = 0.0
        for nome, zr, zi in casos:
            # entradas em inteiros; v2 recebe <<14
            Zr = [v << core.ss for v in zr]
            Zi = [v << core.ss for v in zi]
            z, r = core.idft(Zr, Zi)
            ref = np.fft.ifft(np.array(zr) + 1j * np.array(zi))
            for n in range(8):
                er = max(er, abs(core.to_real(z[n]) - ref[n].real))
                res = max(res, abs(core.to_real(r[n])))
        print(f"{core.name}: casos={len(casos)}  erro max |z - ifft|={er:.4f}"
              f"  residuo imaginario max={res:.4f}")


def teste_reconstrucao(rng):
    print("=" * 66)
    print("Reconstrucao IDFT(DFT(x)) ~ x  (apos arredondar p/ inteiro)")
    print("=" * 66)
    vecs = vetores_dft(rng, 1000)
    for core in (V1, V2):
        e = 0
        for _, x in vecs:
            Xr, Xi = core.dft(x)
            if core is V1:
                Zr, Zi = Xr, Xi
            else:                                   # v2 passa Q.14 direto, sem arredondar
                Zr, Zi = Xr, Xi
            z, _ = core.idft(Zr, Zi)
            e = max(e, max(abs(core.to_int(z[n]) - x[n]) for n in range(8)))
        print(f"{core.name}: erro max = {e} LSB   ({len(vecs)} vetores)")


def teste_convolucao(rng):
    print("=" * 66)
    print("Convolucao pelo teorema (DFT -> Y=X*H -> IDFT) x convolucao exata, h=[1,2,2,1]")
    print("=" * 66)
    vecs = [("zero", [0] * 4), ("impulso", [1, 0, 0, 0]), ("-128 x4", [-128] * 4),
            ("127 x4", [127] * 4), ("+-", [-128, 127, -128, 127])]
    vecs += [("aleatorio", [int(a) for a in rng.integers(-128, 128, 4)]) for _ in range(500)]
    for core in (V1, V2):
        emax = res = nerr = 0
        for _, x4 in vecs:
            x = x4 + [0] * 4
            Xr, Xi = core.dft(x)
            Yr, Yi = make_Y(core, Xr, Xi)
            z, _ = core.idft(Yr, Yi)
            zi = [core.to_int(v) for v in z]
            ref = np.convolve(x4, H_TAPS)           # 7 amostras
            e = max(abs(zi[n] - int(ref[n])) for n in range(7))
            emax = max(emax, e)
            nerr += e != 0
            res = max(res, abs(zi[7]))
        print(f"{core.name}: vetores={len(vecs)}  erro max={emax} LSB  "
              f"vetores com erro={nerr}  residuo y[7] max={res}")
    print("(produto Y = X*H modelado em ponto fixo com H em Q.14; o erro final do"
          " Projeto 1 depende de como eles fazem esse produto)")


if __name__ == "__main__":
    rng = np.random.default_rng(2026)
    teste_dft(rng)
    teste_idft(rng)
    teste_reconstrucao(rng)
    teste_convolucao(rng)
