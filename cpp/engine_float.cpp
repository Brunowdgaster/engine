// engine_float.cpp -- a MESMA simulacao com `double` no lugar do ponto fixo.
//
// NAO e uma implementacao alternativa: e o alvo do passo de deteccao da
// suite, como o `SincronizaDefeituosa.java` do p08 e o `alu_defeituosa.v` do
// p09.
//
// A unica diferenca para o engine.cpp e o tipo: `double` em vez de
// `int64_t`, com as constantes como fracoes reais em vez de Q16.16. A ordem
// das operacoes, a ordem das entidades e a ordem dos pares de colisao sao
// IDENTICAS -- de proposito, para que a unica variavel sob teste seja a
// aritmetica.
//
// O que a suite exige dela: que a saida MUDE com a flag de compilador.
// Se ela nao mudar, a afirmacao do DETERMINISMO.md sobre ponto flutuante nao
// se sustenta nesta maquina, e o documento tem de ser corrigido em vez de
// mantido por fe.
//
// A saida sai em `%.17g`: dezessete digitos significativos distinguem
// quaisquer dois doubles diferentes. Imprimir menos esconderia justamente a
// divergencia que se procura.

#include <cstdio>
#include <cstring>
#include <cstdlib>

namespace {

constexpr double DT          = 1.0 / 60.0;
constexpr double G           = -9.0;
constexpr double MUNDO       = 64.0;
constexpr double RESTITUICAO = 0.9;
constexpr int N              = 12;
constexpr int TICKS          = 600;
constexpr int AMOSTRA        = 60;

struct Mundo {
    double px[N], py[N], vx[N], vy[N];

    void inicia() {
        for (int i = 0; i < N; i++) {
            px[i] = (i * 37 + 11) / 16.0;
            py[i] = (i * 53 +  7) / 16.0;
            vx[i] = ((i * 29) % 13 - 6) / 8.0;
            vy[i] = ((i * 41) % 11 - 5) / 8.0;
        }
    }

    static void parede(double &p, double &v) {
        if (p < 0.0)          { p = -p;             v = -v * RESTITUICAO; }
        else if (p > MUNDO)   { p = 2.0 * MUNDO - p; v = -v * RESTITUICAO; }
    }

    void tick() {
        for (int i = 0; i < N; i++) vy[i] += G * DT;
        for (int i = 0; i < N; i++) { px[i] += vx[i] * DT; py[i] += vy[i] * DT; }
        for (int i = 0; i < N; i++) { parede(px[i], vx[i]); parede(py[i], vy[i]); }

        const double RAIO2 = 2.0 * 2.0;
        for (int i = 0; i < N; i++) {
            for (int j = i + 1; j < N; j++) {
                double dx = px[i] - px[j];
                double dy = py[i] - py[j];
                if (dx * dx + dy * dy < RAIO2) {
                    double t;
                    t = vx[i]; vx[i] = vx[j]; vx[j] = t;
                    t = vy[i]; vy[i] = vy[j]; vy[j] = t;
                }
            }
        }
    }
};

} // namespace

int main(void) {
    Mundo m;
    m.inicia();
    for (int t = 0; t <= TICKS; t++) {
        if (t > 0) m.tick();
        if (t == 0 || t % AMOSTRA == 0) {
            double a = 0, b = 0, c = 0, d = 0;
            for (int i = 0; i < N; i++) { a += m.px[i]; b += m.py[i]; c += m.vx[i]; d += m.vy[i]; }
            std::printf("%d|%.17g|%.17g|%.17g|%.17g\n", t, a, b, c, d);
        }
    }
    return 0;
}
