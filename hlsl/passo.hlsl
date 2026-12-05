// passo.hlsl -- os passos 1 a 3 de um tick, em HLSL, no mesmo ponto fixo.
//
//     glslangValidator -V -D -S comp --target-env vulkan1.0 -e main \
//         -o passo.spv hlsl/passo.hlsl
//
// ## O ACHADO deste arquivo: o HLSL aqui NAO TEM inteiro de 64 bits
//
// O par deste shader, `glsl/passo.comp`, faz a multiplicacao de ponto fixo em
// `int64_t`, atras da extensao GL_ARB_gpu_shader_int64. A tentativa de
// escrever o mesmo em HLSL:
//
//     RWStructuredBuffer<int64_t> v : register(u0);
//     error at column 26, HLSL parsing failed
//
// O `int64_t` do HLSL existe no Shader Model 6, e quem o implementa e o DXC
// (`dxc`), que nao tem pacote livre nesta distribuicao. O frontend de HLSL do
// `glslangValidator` -- que e o que ha aqui, e o mesmo que o p06-gpu-arena usa
// -- nao o conhece.
//
// Entao a escolha nao foi "qual tipo usar". Foi: emular, ou nao ter o item.
//
// ## Por que 32 bits nao bastam, medido
//
// A simulacao foi instrumentada para colher TODOS os pares que chegam a
// `mul()` nos 600 ticks: 7.299 pares distintos.
//
//     a  entre  -1.692.064  e  1.692.064
//     b  sempre  1092  ou  58982
//
// O produto chega a 9,98e10 -- acima do int32 (2,1e9) E acima do uint32
// (4,29e9). O ESTADO cabe em 32 bits (o maior valor e 2*MUNDO = 8.388.608);
// so o produto intermediario nao cabe.
//
// ## A emulacao, e o detalhe que a faz caber
//
// Produto de 32x32 em limbs de 16 bits, com o deslocamento de 16 ja embutido:
//
//     (ua * ub) >> 16  ==  (ah*bh << 16)  +  (ah*bl + al*bh)  +  (al*bl >> 16)
//
// O termo que decide e `al*bl`: com `al` e `bl` de 16 bits, ele chega a
// 65535 * 58982 = 3,87e9. Isso ESTOURA int32 e CABE em uint32 (4,29e9) -- por
// isso a emulacao e em `uint`, e nao em `int`. Uma versao com `int` daria
// numero errado exatamente nos valores grandes, que sao os que importam.
//
// Como `b` e sempre menor que 65536, `bh` e zero e o termo `ah*bh` tambem --
// mas ele esta escrito, porque a emulacao nao deve depender de uma
// propriedade do caso de teste.
//
// ## Verificado, e nao "deve funcionar"
//
// A emulacao foi conferida contra o inteiro de 64 bits nos 7.299 pares que a
// simulacao realmente produz: ZERO divergencias. Essa conferencia roda na CPU
// (`shaders/confere.sh`), porque e la que se pode EXECUTAR.
//
// Do shader, o que se afirma e o que se pode verificar sem GPU: ele compila
// para SPIR-V valido e o modulo nao contem UMA instrucao de ponto flutuante.
// Execucao nao e afirmada -- nao ha GPU nem driver Vulkan nesta maquina.
//
// ## E o passo 4 nao esta aqui, pela mesma razao do GLSL
//
// A colisao percorre pares (i,j) com i<j em ordem lexicografica, e a ordem e
// parte da especificacao porque a troca de velocidades nao comuta. Invocacoes
// de um shader de computacao nao tem ordem definida entre si: o passo 4 e
// onde paralelismo e determinismo se contradizem.

RWStructuredBuffer<int> estado : register(u0);

static const int UM          = 65536;
static const int DT          = 1092;
static const int G           = -9 * 65536;
static const int MUNDO       = 64 * 65536;
static const int RESTITUICAO = 58982;

// (a * b) / 65536, truncado em direcao a zero, sem inteiro de 64 bits.
//
// O sinal e tratado a parte e a magnitude e calculada em `uint`, porque
// `al*bl` nao cabe em `int`. Truncar a magnitude e aplicar o sinal depois da
// truncamento EM DIRECAO A ZERO, que e o que o spec manda -- um `>>` sobre o
// valor assinado daria PISO, e divergiria nos negativos.
int mulfix(int a, int b) {
    bool neg = (a < 0) != (b < 0);
    uint ua = uint(a < 0 ? -a : a);
    uint ub = uint(b < 0 ? -b : b);

    uint ah = ua >> 16;
    uint al = ua & 0xFFFFu;
    uint bh = ub >> 16;
    uint bl = ub & 0xFFFFu;

    uint alto  = ah * bh;             // contribui << 16
    uint meio  = ah * bl + al * bh;   // contribui << 0
    uint baixo = (al * bl) >> 16;     // contribui << 0

    uint mag = (alto << 16) + meio + baixo;
    int r = int(mag);
    return neg ? -r : r;
}

[numthreads(12, 1, 1)]
void main(uint3 id : SV_DispatchThreadID) {
    uint i = id.x;
    if (i >= 12u) return;

    // O layout do buffer: px[0..11], py[12..23], vx[24..35], vy[36..47].
    uint ipx = i;
    uint ipy = 12u + i;
    uint ivx = 24u + i;
    uint ivy = 36u + i;

    // 1. gravidade
    estado[ivy] = estado[ivy] + mulfix(G, DT);

    // 2. integracao, com o vy JA atualizado pelo passo 1
    estado[ipx] = estado[ipx] + mulfix(estado[ivx], DT);
    estado[ipy] = estado[ipy] + mulfix(estado[ivy], DT);

    // 3. paredes
    if (estado[ipx] < 0) {
        estado[ipx] = -estado[ipx];
        estado[ivx] = mulfix(-estado[ivx], RESTITUICAO);
    } else if (estado[ipx] > MUNDO) {
        estado[ipx] = 2 * MUNDO - estado[ipx];
        estado[ivx] = mulfix(-estado[ivx], RESTITUICAO);
    }
    if (estado[ipy] < 0) {
        estado[ipy] = -estado[ipy];
        estado[ivy] = mulfix(-estado[ivy], RESTITUICAO);
    } else if (estado[ipy] > MUNDO) {
        estado[ipy] = 2 * MUNDO - estado[ipy];
        estado[ivy] = mulfix(-estado[ivy], RESTITUICAO);
    }
}
