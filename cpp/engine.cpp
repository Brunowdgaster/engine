// engine.cpp -- o nucleo deterministico do DETERMINISMO.md, em C++.
//
//     g++ -std=c++17 -O2 -Wall -Wextra -Werror -o build/engine cpp/engine.cpp
//     ./build/engine            # as 11 linhas de amostra
//     ./build/engine --completo # o estado de cada entidade, por tick amostrado
//
// ## O papel de C++ no plano
//
// E o motor: o loop de simulacao e o armazenamento das entidades. O plano fala
// de ECS e render loop; aqui esta a metade que da para VERIFICAR sem placa de
// video nem janela -- e e a metade que custa caro quando esta errada.
//
// ## Por que nao ha um `float` neste arquivo
//
// Nao e preferencia de estilo. Em ponto flutuante a soma nao e associativa,
// e por isso:
//
//   - um compilador que reordene `(a+b)+c` para `a+(b+c)` muda o resultado;
//   - `-ffast-math`, FMA, SSE contra AVX, x87 de 80 bits: a MESMA expressao
//     pode dar bits diferentes em maquinas diferentes com o mesmo binario;
//   - `sin`/`cos` nao tem precisao garantida pelo IEEE 754 -- cada libm
//     escolhe a sua. O p06-gpu-arena deste portfolio mediu o caso analogo em
//     GPU, onde a especificacao WGSL permite erro de 2^-11.
//
// Inteiro de 64 bits em Q16.16 nao tem nenhum desses problemas. E e o que
// motores de lockstep de verdade fazem, pelo mesmo motivo.
//
// ## O detalhe que decide tudo: `/` e nao `>>`
//
// `mul` divide por 65536. NAO desloca.
//
// Deslocamento a direita de numero negativo e PISO (arredonda para -inf);
// divisao inteira e TRUNCAMENTO (arredonda para zero). Para `-3`:
//
//     -3 >> 16  ==  -1        (piso)
//     -3 / 65536 ==  0        (truncamento)
//
// Medido nas duas linguagens antes de escrever uma linha de simulacao: C++ e
// GDScript truncam igual, e `>>` difere nas duas igualmente. A regra do spec
// e divisao porque e a que ambas garantem.

#include <cstdint>
#include <cstdio>
#include <cstring>
#include <cstdlib>

namespace {

// ------------------------------------------------------------ ponto fixo

using fx = std::int64_t;

constexpr fx UM          = 65536;        // 1.0 em Q16.16
constexpr fx DT          = 1092;         // 1/60 truncado, exatamente
constexpr fx G           = -9 * UM;      // gravidade
constexpr fx MUNDO       = 64 * UM;      // o mundo e [0, MUNDO] nos dois eixos
constexpr fx RESTITUICAO = 58982;        // 0,9 truncado
constexpr int N          = 12;
constexpr int TICKS      = 600;
constexpr int AMOSTRA    = 60;

// `(a*b)/UM` com truncamento em direcao a zero.
//
// O produto intermediario cabe em 64 bits: o maior valor da simulacao e da
// ordem de 64*65536 ~ 4,2e6, e 4,2e6 * 4,2e6 ~ 1,8e13, muito abaixo de
// 9,2e18. O passo `--completo` da suite verifica esse limite em vez de
// confiar nesta conta.
inline fx mul(fx a, fx b) { return (a * b) / UM; }

// ---------------------------------------------------------------- o mundo

struct Mundo {
    fx px[N], py[N], vx[N], vy[N];

    void inicia() {
        for (int i = 0; i < N; i++) {
            px[i] = (i * 37 + 11) * UM / 16;
            py[i] = (i * 53 +  7) * UM / 16;
            vx[i] = ((i * 29) % 13 - 6) * UM / 8;
            vy[i] = ((i * 41) % 11 - 5) * UM / 8;
        }
    }

    // Um eixo de parede, para nao escrever a mesma regra quatro vezes.
    static void parede(fx &p, fx &v) {
        if (p < 0) {
            p = -p;
            v = mul(-v, RESTITUICAO);
        } else if (p > MUNDO) {
            p = 2 * MUNDO - p;
            v = mul(-v, RESTITUICAO);
        }
    }

    void tick() {
        // 1. gravidade
        for (int i = 0; i < N; i++) vy[i] += mul(G, DT);

        // 2. integracao -- com o vy JA atualizado pelo passo 1 (Euler
        //    semi-implicito). Ler o vy antigo daria uma simulacao plausivel e
        //    diferente, e nenhum teste de "parece um jogo" pegaria isso.
        for (int i = 0; i < N; i++) {
            px[i] += mul(vx[i], DT);
            py[i] += mul(vy[i], DT);
        }

        // 3. paredes
        for (int i = 0; i < N; i++) {
            parede(px[i], vx[i]);
            parede(py[i], vy[i]);
        }

        // 4. colisoes: pares (i,j) com i<j, em ordem lexicografica.
        //
        //    A ORDEM E PARTE DA ESPECIFICACAO. Trocar isto por "iterar sobre
        //    um conjunto hash" e o jeito classico de perder determinismo sem
        //    escrever nenhum bug aparente -- o resultado continua plausivel.
        const fx RAIO2 = mul(2 * UM, 2 * UM);
        for (int i = 0; i < N; i++) {
            for (int j = i + 1; j < N; j++) {
                fx dx = px[i] - px[j];
                fx dy = py[i] - py[j];
                if (mul(dx, dx) + mul(dy, dy) < RAIO2) {
                    fx t;
                    t = vx[i]; vx[i] = vx[j]; vx[j] = t;
                    t = vy[i]; vy[i] = vy[j]; vy[j] = t;
                }
            }
        }
    }

    void somas(fx &spx, fx &spy, fx &svx, fx &svy) const {
        spx = spy = svx = svy = 0;
        for (int i = 0; i < N; i++) {
            spx += px[i]; spy += py[i];
            svx += vx[i]; svy += vy[i];
        }
    }
};

} // namespace

int main(int argc, char **argv) {
    bool completo = false;
    // `--tick N` imprime o estado completo de UM tick, e existe para que a
    // derivacao a mao do esperado/LEIA.md seja VERIFICAVEL. Sem isso, o tick 1
    // trabalhado a mao la seria uma conta bonita que nada confere -- e esse e
    // o defeito que este portfolio persegue em toda parte.
    long alvo = -1;
    for (int k = 1; k < argc; k++) {
        if (std::strcmp(argv[k], "--completo") == 0) {
            completo = true;
        } else if (std::strcmp(argv[k], "--tick") == 0 && k + 1 < argc) {
            alvo = std::atol(argv[++k]);
            completo = true;
        } else {
            std::fprintf(stderr, "argumento desconhecido: %s\n", argv[k]);
            return 2;
        }
    }

    Mundo m;
    m.inicia();

    for (int t = 0; t <= TICKS; t++) {
        if (t > 0) m.tick();
        bool imprime = (alvo >= 0) ? (t == alvo)
                                   : (t == 0 || t % AMOSTRA == 0);
        if (imprime) {
            if (completo) {
                for (int i = 0; i < N; i++) {
                    std::printf("%d|%d|%lld|%lld|%lld|%lld\n", t, i,
                                (long long)m.px[i], (long long)m.py[i],
                                (long long)m.vx[i], (long long)m.vy[i]);
                }
            } else {
                fx a, b, c, d;
                m.somas(a, b, c, d);
                std::printf("%d|%lld|%lld|%lld|%lld\n", t,
                            (long long)a, (long long)b,
                            (long long)c, (long long)d);
            }
        }
    }
    return 0;
}
