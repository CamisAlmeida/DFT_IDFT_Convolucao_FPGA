"""Referencia da Etapa 4.

Gera H[k] em Q3.14 e reproduz, em inteiros, o comportamento dos modulos
fft8.v + multiplicador complexo Q14 + idft8.v com IW=32.
Tambem compara a saida com numpy.convolve.

Dependencia: numpy (pip install numpy).
"""
import numpy as np

N = 8
FRAC = 14
SCALE = 1 << FRAC
H = np.fft.fft(np.array([1, 2, 2, 1, 0, 0, 0, 0], dtype=float))
H_Q14 = [(int(round(v.real * SCALE)), int(round(v.imag * SCALE))) for v in H]
K = 11585  # twiddles Q1.14 usados pelos modulos originais


def rot(br, bi, w):
    if w == 1:
        return (K * (br + bi)) >> 14, (K * (bi - br)) >> 14
    if w == 3:
        return (K * (bi - br)) >> 14, (-K * (br + bi)) >> 14
    raise ValueError("rotacao nao implementada")


def butterfly(a, b, w):
    ar, ai = a
    br, bi = b
    if w == 0:
        tr, ti = br, bi
    elif w == 2:
        tr, ti = bi, -br
    else:
        tr, ti = rot(br, bi, w)
    return (ar + tr, ai + ti), (ar - tr, ai - ti)


def fft8_real_hw(x):
    """Modelo da topologia de fft8.v; entrada real e saida complexa."""
    s = [(int(v), 0) for v in (x[0], x[4], x[2], x[6],
                                x[1], x[5], x[3], x[7])]
    p = []
    for i in (0, 2, 4, 6):
        a, b = butterfly(s[i], s[i + 1], 0)
        p += [a, b]
    e0, e2 = butterfly(p[0], p[2], 0)
    e1, e3 = butterfly(p[1], p[3], 2)
    o0, o2 = butterfly(p[4], p[6], 0)
    o1, o3 = butterfly(p[5], p[7], 2)
    X0, X4 = butterfly(e0, o0, 0)
    X1, X5 = butterfly(e1, o1, 1)
    X2, X6 = butterfly(e2, o2, 2)
    X3, X7 = butterfly(e3, o3, 3)
    return [X0, X1, X2, X3, X4, X5, X6, X7]


def fft8_complex_hw(xr, xi):
    """Modelo da fft8c.v/bfly_c.v, com crescimento de largura."""
    s = [(int(xr[i]), int(xi[i])) for i in (0, 4, 2, 6, 1, 5, 3, 7)]
    p = []
    for i in (0, 2, 4, 6):
        a, b = butterfly(s[i], s[i + 1], 0)
        p += [a, b]
    e0, e2 = butterfly(p[0], p[2], 0)
    e1, e3 = butterfly(p[1], p[3], 2)
    o0, o2 = butterfly(p[4], p[6], 0)
    o1, o3 = butterfly(p[5], p[7], 2)
    X0, X4 = butterfly(e0, o0, 0)
    X1, X5 = butterfly(e1, o1, 1)
    X2, X6 = butterfly(e2, o2, 2)
    X3, X7 = butterfly(e3, o3, 3)
    return [X0, X1, X2, X3, X4, X5, X6, X7]


def q14_to_int(value):
    """Mesmo arredondamento do top-level: (value + 8192) >>> 14."""
    return (int(value) + (1 << 13)) >> 14


def process_hw_model(x):
    if len(x) != 4:
        raise ValueError("x deve conter exatamente quatro amostras")
    xp = [int(v) for v in x] + [0] * 4
    X = fft8_real_hw(xp)

    # Saida do multiplicador permanece em Q14; nao ha >>>14 aqui.
    Y_re = []
    Y_im = []
    for (a, b), (c, d) in zip(X, H_Q14):
        Y_re.append(a * c - b * d)
        Y_im.append(a * d + b * c)

    # idft8 recebe as partes trocadas e normaliza por 8 internamente.
    F = fft8_complex_hw(Y_im, Y_re)
    z_q14 = [f[1] >> 3 for f in F]
    residual_q14 = [f[0] >> 3 for f in F]
    z = [q14_to_int(v) for v in z_q14]
    return X, list(zip(Y_re, Y_im)), z, residual_q14


def main():
    print("H[k] quantizado em Q3.14 (18 bits):")
    for k, (re, im) in enumerate(H_Q14):
        print(f"H[{k}] = ({re:7d}, {im:7d})")

    casos = [
        ("nulo", [0, 0, 0, 0]),
        ("impulso", [1, 0, 0, 0]),
        ("positivo_limite", [127, 127, 127, 127]),
        ("negativo_limite", [-128, -128, -128, -128]),
        ("misto", [1, 2, 3, 4]),
        ("alternado", [127, -128, 127, -128]),
    ]

    print("\nComparacao do modelo bit-exato com numpy.convolve:")
    for name, x in casos:
        _, _, z, residual = process_hw_model(x)
        ref = np.convolve(x, [1, 2, 2, 1]).astype(int).tolist()
        err = max(abs(z[i] - ref[i]) for i in range(7))
        print(f"{name:18s} obtido={z[:7]} referencia={ref} erro_max={err} y7={z[7]}")

    rng = np.random.default_rng(2026)
    max_error = 0
    max_tail = 0
    max_residual = 0
    for _ in range(10000):
        x = rng.integers(-128, 128, size=4).tolist()
        _, _, z, residual = process_hw_model(x)
        ref = np.convolve(x, [1, 2, 2, 1]).astype(int).tolist()
        max_error = max(max_error, max(abs(z[i] - ref[i]) for i in range(7)))
        max_tail = max(max_tail, abs(z[7]))
        max_residual = max(max_residual, max(abs(v) for v in residual))

    print("\nTeste aleatorio (10000 vetores):")
    print("Erro absoluto maximo nas sete amostras:", max_error)
    print("Modulo maximo da oitava amostra:", max_tail)
    print("Residuo imaginario maximo (unidades inteiras):", max_residual / SCALE)


if __name__ == "__main__":
    main()
