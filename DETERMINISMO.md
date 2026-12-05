# A simulação determinística — a especificação

Este é o documento normativo do `p07-engine`. Se uma implementação discorda
dele, a implementação está errada.

## Por que determinismo, e não gráficos

O plano deste projeto promete comparar *motor próprio vs. Godot vs. Unreal*. A
comparação só vale se for sobre algo **medível**. "Qual é mais produtivo" sem
número é opinião; "qual renderiza mais bonito" não é verificável num
repositório.

O que dá para medir, e o que decide se um motor serve para o gênero mais
exigente, é **determinismo**: dois processos que recebem a mesma entrada
produzem o **mesmo estado**, tick a tick, byte a byte.

Isso não é preciosismo acadêmico. É a condição de existência de:

- **lockstep multiplayer** (RTS, fighting games): a rede transmite só os
  *inputs*, e cada máquina simula o resto. Um bit de divergência e os jogadores
  passam a ver partidas diferentes;
- **replays** que não são vídeo: um arquivo de 2 KB de inputs reproduz uma
  partida de 40 minutos;
- **testes de regressão de gameplay**: sem determinismo, "o boss ficou mais
  difícil?" não tem resposta objetiva.

E é a coisa que mais se perde sem ninguém notar, porque um jogo
não-determinístico **parece funcionar perfeitamente** em sessão única.

## O que este projeto NÃO afirma

Que há renderização, janela, textura, som ou GIF de gameplay. **Não há.**

O núcleo aqui é *headless* de propósito: é a parte que dá para verificar, e é a
parte que custa caro quando está errada. Quando houver render, a linha do
roadmap muda — até lá ela está marcada como **não cumprida**, não como feita.

## A regra que torna tudo isso possível: aritmética de ponto fixo

A simulação **não usa ponto flutuante**. Nenhum `float`, nenhum `double`.

Essa é a decisão de projeto mais importante do documento, e é o que motores
de lockstep de verdade fazem. O motivo:

- a ordem de operações em ponto flutuante **não é associativa**, então um
  compilador que reordena `(a+b)+c` para `a+(b+c)` muda o resultado;
- `-ffast-math`, FMA, SSE vs. AVX, x87 de 80 bits: a mesma expressão em C++
  pode dar bits diferentes em máquinas diferentes **com o mesmo binário**;
- `sin`/`cos` não têm precisão garantida pelo padrão IEEE 754 — cada libm
  escolhe a sua (o `p06-gpu-arena` deste portfólio mediu exatamente isso em
  GPU: a especificação WGSL permite erro de 2⁻¹¹).

Ponto fixo em inteiro de 64 bits não tem nenhum desses problemas. Soma e
subtração são exatas; só a multiplicação e a divisão precisam de regra, e a
regra está abaixo.

### O formato: Q16.16 em `int64`

Um número é um inteiro de 64 bits que representa o valor real
`n / 65536`.

| real | representação |
|---|---|
| `1.0` | `65536` |
| `0.5` | `32768` |
| `-1.0` | `-65536` |
| `1/60` | `1092` (**truncado**, não arredondado) |

O `dt` da simulação é exatamente `1092`, e não "o mais próximo de 1/60". A
diferença acumulada ao longo de 600 ticks é parte da simulação, idêntica em
toda implementação — e isso é melhor que um `dt` "mais correto" que cada
linguagem arredonda de um jeito.

### Multiplicação

    mul(a, b) = (a * b) / 65536

com **truncamento em direção a zero**, não piso. Dois detalhes que não são
negociáveis:

1. o produto intermediário `a * b` tem de caber em 64 bits — a simulação é
   dimensionada para que caiba, e o teste de limites verifica isso;
2. a divisão **não** é `>> 16`. Deslocamento à direita de número negativo é
   piso (arredonda para `-∞`), e isso difere de truncamento. `mul(-3, 1)`
   com `>>` dá `-1`; com divisão dá `0`.

A regra é divisão truncada porque é a que C++ e GDScript **ambos** garantem —
verificado por sonda, não suposto.

### Divisão

    div(a, b) = (a * 65536) / b

mesma regra de truncamento. `b = 0` é erro de programação: a simulação não o
produz, e a implementação deve abortar em vez de inventar um valor.

## O mundo

`N = 12` entidades, numeradas de `0` a `11`. Nenhuma é criada nem destruída: a
contagem fixa remove uma fonte de não-determinismo (ordem de alocação) e deixa
a atenção no que importa.

O estado de cada entidade: `px, py, vx, vy`, todos Q16.16.

### Estado inicial

Determinístico e **sem gerador aleatório**. Para a entidade `i`:

    px = (i * 37 + 11) * 65536 / 16
    py = (i * 53 +  7) * 65536 / 16
    vx = ((i * 29) % 13 - 6) * 65536 / 8
    vy = ((i * 41) % 11 - 5) * 65536 / 8

Os multiplicadores são primos para espalhar as posições sem aleatoriedade. Toda
divisão aqui é truncada, como em todo o resto.

## O tick

A simulação roda **600 ticks** com `dt = 1092`. Cada tick, **nesta ordem**:

1. **gravidade**: para cada entidade, em ordem de índice crescente,
   `vy = vy + mul(G, dt)`, com `G = -9 * 65536` (nove unidades por segundo ao
   quadrado, para baixo);
2. **integração**: para cada entidade, em ordem de índice crescente,
   `px = px + mul(vx, dt)` e `py = py + mul(vy, dt)`.

   O `vy` aqui é o **já atualizado pelo passo 1**, não o do começo do tick.
   Isso faz da integração um Euler semi-implícito, e é a escolha certa para
   estabilidade — mas o que importa para este documento é que ela seja
   **dita**: um porte que leia o `vy` antigo produz uma simulação plausível e
   diferente, e nenhum teste que compare só "parece um jogo" pegaria isso;
3. **paredes**: para cada entidade, em ordem de índice crescente. O mundo é
   `[0, MUNDO]` nos dois eixos, com `MUNDO = 64 * 65536`. Se `px < 0` então
   `px = -px` e `vx = mul(-vx, RESTITUICAO)`; se `px > MUNDO` então
   `px = 2*MUNDO - px` e `vx = mul(-vx, RESTITUICAO)`. O mesmo para `py`.
   `RESTITUICAO = 58982` (0,9 truncado);
4. **colisões**: todos os pares `(i, j)` com `i < j`, em ordem lexicográfica
   de `(i, j)`. Se a distância ao quadrado for menor que `RAIO2`, as
   velocidades são **trocadas** entre as duas (um choque elástico de massas
   iguais, simplificado de propósito). `RAIO2 = mul(2*65536, 2*65536)`.

A **ordem dos passos e a ordem dentro de cada passo são parte da
especificação**. Trocar a ordem das colisões por "iterar sobre um conjunto
hash" é o jeito clássico de perder determinismo sem escrever nenhum bug
aparente: o resultado continua plausível.

## A saída

Uma linha por tick amostrado: o tick **0** e os múltiplos de 60 — 11 linhas,
de 0 a 600. Formato:

    <tick>|<soma de px>|<soma de py>|<soma de vx>|<soma de vy>

Os valores são os inteiros Q16.16 **somados sobre as 12 entidades**, impressos
em decimal, com sinal quando negativo. Sem espaços, sem zeros à esquerda.

Somar antes de imprimir é deliberado: um erro numa única entidade muda a soma,
e a saída fica pequena o bastante para caber num `cmp` legível. O estado
completo por entidade está disponível com `--completo`, usado pelo teste de
limites.

O **tick 0 entra na saída** justamente porque é o único que dá para derivar à
mão inteiro, e assim o âncora da derivação fica dentro do que a suíte compara
— em vez de ser uma nota que nada confere. A derivação está em
[`esperado/LEIA.md`](esperado/LEIA.md).

### Nada de `float` nem na impressão

A soma é inteira e é impressa como inteiro. Converter para decimal "para ficar
legível" reintroduziria exatamente o problema que o ponto fixo existe para
eliminar.

## As propriedades que a suíte verifica

| propriedade | como |
|---|---|
| **reprodutibilidade** | a mesma implementação, 5 execuções, saída idêntica |
| **concordância entre linguagens** | C++ e GDScript, `cmp` byte a byte |
| **o esperado** | confere com `esperado/`, derivado **à mão** deste documento |
| **detecção** | uma variante com `float` em vez de ponto fixo **tem de divergir** |

A última não é zelo. Sem ela, as três primeiras são compatíveis com um
verificador que aprova qualquer coisa — e a lição já apareceu duas vezes neste
portfólio: no `alu_defeituosa.v` do `p09-silicon` e, de forma mais cara, numa
mutação que **não mutava** no `p08-tri-mobile`.
