
# Referência: convolução de x (4 amostras) com o filtro fixo h
h = [1, 2, 2, 1]
x = [1, 2, 3, 4]

y = []
for n in range(7):            # 7 saídas de y[0] até y[6] pra emissão de 7 valores
    soma = 0
    for k in range(4):        # percorre as amostras de x
        if 0 <= n - k <= 3:   # só é válido se h[n-k] existe
            soma += x[k] * h[n - k]
    y.append(soma)

print("y =", y, ": Valores da convolução. ")