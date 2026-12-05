#!/usr/bin/env python3
"""emulacao.py -- a emulacao do hlsl/passo.hlsl, conferida contra int64.

    python3 -I shaders/emulacao.py

## Por que este arquivo existe

O `hlsl/passo.hlsl` nao pode usar inteiro de 64 bits: o frontend de HLSL do
`glslangValidator` nao conhece `int64_t` (quem o implementa e o DXC, sem
pacote livre aqui). Entao ele EMULA a multiplicacao de ponto fixo em limbs de
16 bits, com aritmetica `uint`.

Uma emulacao nao verificada e pior que nenhuma: ela parece certa e erra nos
extremos, que e justamente onde ela foi escrita para atuar. E nao ha GPU nesta
maquina para executar o shader.

Entao a emulacao e verificada ONDE SE PODE EXECUTAR -- aqui, na CPU -- contra
o inteiro de 64 bits, nos pares que a simulacao REALMENTE produz nos 600
ticks, e nao numa faixa inventada.

## A limitacao honesta

Isto verifica o ALGORITMO, nao o shader. O shader implementa o mesmo
algoritmo, e o que se verifica dele e o que se pode sem GPU: compila para
SPIR-V valido e nao contem instrucao de ponto flutuante.
"""
import sys

UM = 65536
DT = 1092
G = -9 * UM
MUNDO = 64 * UM
REST = 58982
N = 12
TICKS = 600

pares = []


def tdiv(a, b):
    q = abs(a) // abs(b)
    return q if (a >= 0) == (b >= 0) else -q


def mul(a, b):
    pares.append((a, b))
    return tdiv(a * b, UM)


def mul_emul(a, b):
    """A MESMA conta do mulfix() do hlsl/passo.hlsl, limbo por limbo.

    Os quatro valores intermediarios sao conferidos contra o teto do uint32,
    porque e isso que o shader tem: se algum passar de 2^32, o shader daria
    numero errado em silencio e esta funcao tem de dizer.
    """
    neg = (a < 0) != (b < 0)
    ua, ub = abs(a), abs(b)
    ah, al = ua >> 16, ua & 0xFFFF
    bh, bl = ub >> 16, ub & 0xFFFF
    alto = ah * bh
    meio = ah * bl + al * bh
    baixo = (al * bl) >> 16
    mag = (alto << 16) + meio + baixo
    for nome, v in (("alto", alto), ("meio", meio),
                    ("baixo", baixo), ("mag", mag)):
        if v >= 2 ** 32:
            return None, "%s estourou uint32: %d" % (nome, v)
    if mag >= 2 ** 31:
        return None, "mag nao cabe no int de saida: %d" % mag
    return (-mag if neg else mag), None


def colhe():
    """Roda os passos 1 a 3 dos 600 ticks, colhendo todo par dado a mul()."""
    px = [tdiv((i * 37 + 11) * UM, 16) for i in range(N)]
    py = [tdiv((i * 53 + 7) * UM, 16) for i in range(N)]
    vx = [tdiv(((i * 29) % 13 - 6) * UM, 8) for i in range(N)]
    vy = [tdiv(((i * 41) % 11 - 5) * UM, 8) for i in range(N)]
    for _ in range(TICKS):
        g = mul(G, DT)
        for i in range(N):
            vy[i] += g
        for i in range(N):
            px[i] += mul(vx[i], DT)
            py[i] += mul(vy[i], DT)
        for i in range(N):
            if px[i] < 0:
                px[i], vx[i] = -px[i], mul(-vx[i], REST)
            elif px[i] > MUNDO:
                px[i], vx[i] = 2 * MUNDO - px[i], mul(-vx[i], REST)
            if py[i] < 0:
                py[i], vy[i] = -py[i], mul(-vy[i], REST)
            elif py[i] > MUNDO:
                py[i], vy[i] = 2 * MUNDO - py[i], mul(-vy[i], REST)


def main():
    colhe()
    distintos = sorted(set(pares))
    a_min = min(a for a, _ in distintos)
    a_max = max(a for a, _ in distintos)
    bs = sorted(set(b for _, b in distintos))

    print("  pares distintos dados a mul() nos %d ticks: %d"
          % (TICKS, len(distintos)))
    print("  faixa de a: %d .. %d" % (a_min, a_max))
    print("  valores de b: %s" % bs)
    print("  produto maximo: %d  (int32 = %d, uint32 = %d)"
          % (max(abs(a) * b for a, b in distintos), 2 ** 31 - 1, 2 ** 32 - 1))

    # A afirmacao do shader depende disto: se 32 bits bastassem, a emulacao
    # seria complicacao gratuita e o comentario do .hlsl estaria mentindo.
    if max(abs(a) * b for a, b in distintos) <= 2 ** 31 - 1:
        print("  FALHA: o produto CABE em int32 -- a emulacao e injustificada")
        return 1

    ruins = 0
    for a, b in distintos:
        e, err = mul_emul(a, b)
        v = tdiv(a * b, UM)
        if err is not None:
            print("  FALHA em (%d, %d): %s" % (a, b, err))
            ruins += 1
        elif e != v:
            print("  DIVERGIU em (%d, %d): emulado=%d int64=%d"
                  % (a, b, e, v))
            ruins += 1
        if ruins > 4:
            print("  ... (interrompido)")
            break

    if ruins == 0:
        print("  ok      a emulacao bate com int64 em todos os %d pares"
              % len(distintos))
        return 0
    print("  %d divergencia(s)" % ruins)
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
