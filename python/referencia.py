#!/usr/bin/env python3
"""referencia.py -- a terceira implementacao, escrita do DETERMINISMO.md.

    python3 python/referencia.py              as 11 linhas de amostra
    python3 python/referencia.py --completo   o estado por entidade

## Por que Python, e nao uma terceira linguagem qualquer

Porque o `//` do Python e PISO, nao truncamento.

C++ e GDScript truncam em direcao a zero por conta propria, e uma terceira
implementacao numa linguagem que fizesse o mesmo herdaria o atalho junto --
nao seria uma terceira opiniao, seria a mesma opiniao num terceiro sotaque.

Em Python a divisao truncada tem de ser ESCRITA. Se o spec estiver ambiguo
quanto ao arredondamento, e aqui que a ambiguidade aparece, porque nao ha
padrao da linguagem para me salvar.

    -7 // 2  ==  -4      (piso, o que o Python faz)
    -7  / 2  ==  -3,5    (float, proibido neste projeto)
    o spec manda          -3      (truncamento em direcao a zero)
"""
import sys

UM          = 65536
DT          = 1092
G           = -9 * UM
MUNDO       = 64 * UM
RESTITUICAO = 58982
N           = 12
TICKS       = 600
AMOSTRA     = 60


def tdiv(a: int, b: int) -> int:
    """Divisao inteira truncada em direcao a zero, como C++ e GDScript.

    Nao e `a // b`: para sinais opostos o piso do Python fica uma unidade
    abaixo. Nao e `int(a / b)` tampouco -- isso passaria por float, que e
    justamente o que este projeto nao faz, e perderia bits em valores grandes.
    """
    q = abs(a) // abs(b)
    return q if (a >= 0) == (b >= 0) else -q


def mul(a: int, b: int) -> int:
    return tdiv(a * b, UM)


def inicia():
    px, py, vx, vy = [], [], [], []
    for i in range(N):
        px.append(tdiv((i * 37 + 11) * UM, 16))
        py.append(tdiv((i * 53 + 7) * UM, 16))
        vx.append(tdiv(((i * 29) % 13 - 6) * UM, 8))
        vy.append(tdiv(((i * 41) % 11 - 5) * UM, 8))
    return px, py, vx, vy


def parede(p: int, v: int):
    if p < 0:
        return -p, mul(-v, RESTITUICAO)
    if p > MUNDO:
        return 2 * MUNDO - p, mul(-v, RESTITUICAO)
    return p, v


def tick(px, py, vx, vy):
    # 1. gravidade
    g = mul(G, DT)
    for i in range(N):
        vy[i] += g

    # 2. integracao, com o vy JA atualizado pelo passo 1
    for i in range(N):
        px[i] += mul(vx[i], DT)
        py[i] += mul(vy[i], DT)

    # 3. paredes
    for i in range(N):
        px[i], vx[i] = parede(px[i], vx[i])
        py[i], vy[i] = parede(py[i], vy[i])

    # 4. colisoes: pares (i,j) com i<j, em ordem lexicografica.
    #    A ordem e parte da especificacao -- iterar sobre um `set` daria um
    #    resultado plausivel e nao-deterministico.
    raio2 = mul(2 * UM, 2 * UM)
    for i in range(N):
        for j in range(i + 1, N):
            dx = px[i] - px[j]
            dy = py[i] - py[j]
            if mul(dx, dx) + mul(dy, dy) < raio2:
                vx[i], vx[j] = vx[j], vx[i]
                vy[i], vy[j] = vy[j], vy[i]


def main() -> int:
    completo = '--completo' in sys.argv
    # `--tick N`: o estado completo de UM tick. Existe para que a derivacao a
    # mao do esperado/LEIA.md seja verificavel em vez de so escrita.
    alvo = -1
    if '--tick' in sys.argv:
        alvo = int(sys.argv[sys.argv.index('--tick') + 1])
        completo = True
    px, py, vx, vy = inicia()
    saida = []
    for t in range(TICKS + 1):
        if t > 0:
            tick(px, py, vx, vy)
        imprime = (t == alvo) if alvo >= 0 else (t == 0 or t % AMOSTRA == 0)
        if imprime:
            if completo:
                for i in range(N):
                    saida.append('%d|%d|%d|%d|%d|%d' % (t, i, px[i], py[i], vx[i], vy[i]))
            else:
                saida.append('%d|%d|%d|%d|%d' % (t, sum(px), sum(py), sum(vx), sum(vy)))
    sys.stdout.write('\n'.join(saida) + '\n')
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
