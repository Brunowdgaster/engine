# De onde vem `esperado/`

Daqui, à mão, a partir do [`../DETERMINISMO.md`](../DETERMINISMO.md).

Rodar uma implementação e salvar a saída mediria a concordância do programa
**consigo mesmo**: um erro entraria no esperado junto com a saída, e a suíte
ficaria verde para sempre sobre a resposta errada. No `p08-tri-mobile` deste
portfólio esse exercício achou dois defeitos de uma vez.

## O que é possível derivar à mão, e o que não é

Seiscentos ticks com doze entidades e colisões entre pares **não** são
deriváveis à mão, e fingir que foram seria pior que não ter esperado nenhum.

O que dá, e está feito aqui:

1. **o tick 0 inteiro** — as doze entidades, os quatro valores, de ponta a
   ponta. É por isso que o tick 0 entra na saída da simulação: o âncora fica
   **dentro** do que a suíte compara;
2. **o tick 1 de uma entidade**, como exemplo trabalhado da aritmética, que é
   onde a ordem dos passos aparece;
3. os **600 ticks** vêm de uma terceira implementação independente, em
   Python, escrita a partir deste documento — e Python é uma escolha
   deliberada, explicada abaixo.

## 1. O tick 0, derivado

Para a entidade `i`, o spec manda:

    px = (i * 37 + 11) * 65536 / 16
    py = (i * 53 +  7) * 65536 / 16
    vx = ((i * 29) % 13 - 6) * 65536 / 8
    vy = ((i * 41) % 11 - 5) * 65536 / 8

`65536 / 16 = 4096` e `65536 / 8 = 8192`, ambos exatos, então não há
truncamento a decidir aqui.

| `i` | `i*37+11` | `px` | `i*53+7` | `py` | `(i*29)%13-6` | `vx` | `(i*41)%11-5` | `vy` |
|---|---|---|---|---|---|---|---|---|
| 0 | 11 | 45056 | 7 | 28672 | −6 | −49152 | −5 | −40960 |
| 1 | 48 | 196608 | 60 | 245760 | −3 | −24576 | 3 | 24576 |
| 2 | 85 | 348160 | 113 | 462848 | 0 | 0 | 0 | 0 |
| 3 | 122 | 499712 | 166 | 679936 | 3 | 24576 | −3 | −24576 |
| 4 | 159 | 651264 | 219 | 897024 | 6 | 49152 | 5 | 40960 |
| 5 | 196 | 802816 | 272 | 1114112 | −4 | −32768 | 2 | 16384 |
| 6 | 233 | 954368 | 325 | 1331200 | −1 | −8192 | −1 | −8192 |
| 7 | 270 | 1105920 | 378 | 1548288 | 2 | 16384 | −4 | −32768 |
| 8 | 307 | 1257472 | 431 | 1765376 | 5 | 40960 | 4 | 32768 |
| 9 | 344 | 1409024 | 484 | 1982464 | −5 | −40960 | 1 | 8192 |
| 10 | 381 | 1560576 | 537 | 2199552 | −2 | −16384 | −2 | −16384 |
| 11 | 418 | 1712128 | 590 | 2416640 | 1 | 8192 | −5 | −40960 |

As somas das colunas, que são o que a saída imprime no tick 0:

    soma dos (i*37+11)  =  2574   ->  px:  2574 * 4096  =  10543104
    soma dos (i*53+7)   =  3582   ->  py:  3582 * 4096  =  14671872
    soma dos vx em /8   =    -4   ->  vx:    -4 * 8192  =    -32768
    soma dos vy em /8   =    -5   ->  vy:    -5 * 8192  =    -40960

Portanto a primeira linha de `c00.txt` é:

    0|10543104|14671872|-32768|-40960

## 2. O tick 1 da entidade 0, como exemplo trabalhado

`G = -9 * 65536 = -589824`, `dt = 1092`.

**Passo 1, gravidade:**

    mul(G, dt) = (-589824 * 1092) / 65536
               = -644087808 / 65536
               = -9828            (exato, sem truncamento)

    vy = -40960 + (-9828) = -50788

**Passo 2, integração.** Aqui a ordem do spec importa: o `vy` usado é o
**novo**, `-50788`, não o `-40960` do começo do tick.

    mul(vx, dt) = (-49152 * 1092) / 65536 = -53673984 / 65536 = -819
                -> EXATO: 65536 * 819 = 53673984, sem resto
    px = 45056 - 819 = 44237

    mul(vy, dt) = (-50788 * 1092) / 65536 = -55460496 / 65536 = -846,26
                -> truncado em direcao a zero: -846
    py = 28672 - 846 = 27826

O `px` não exige arredondamento nenhum, e isso não é coincidência: `-49152` é
exatamente `-0,75` em Q16.16, e `0,75 × 1092 = 819` é inteiro. Só o `py` cai
num truncamento de verdade — e é nele que piso e truncamento divergiriam, com
`>> 16` dando `-847`.

**Passos 3 e 4** não mexem nesta entidade neste tick: `px` e `py` estão dentro
de `[0, 4194304]`, e nenhuma outra entidade está a menos de 2 unidades.

Então a entidade 0, depois do tick 1:

    px = 44237   py = 27826   vx = -49152   vy = -50788

Verificável com `--tick 1`, e a suíte verifica.

### E esta derivação estava errada na primeira vez

Eu escrevi `-818` e `px = 44238`. A conta certa é `53673984 / 65536 = 819`
exato — eu havia calculado `65536 × 818 = 53608448` e lido o resto de `65536`
como "0,75 de sobra" em vez de perceber que era **mais um múltiplo inteiro**.

As três implementações deram `44237` e me contradisseram. Vale registrar em
qual direção a correção foi: aqui a implementação corrigiu a derivação à mão,
e não o contrário. O cruzamento serve para os dois lados — foi exatamente por
não haver um lado privilegiado que o erro apareceu em vez de virar o valor
esperado.

## 3. Por que a terceira implementação é em Python

Porque o `//` do Python é **piso**, não truncamento.

Escolher Python força a escrever a divisão truncada explicitamente, em vez de
herdá-la da linguagem como em C++ e GDScript. Uma implementação de referência
que compartilha o mesmo atalho semântico das outras duas não é uma terceira
opinião — é a mesma opinião num terceiro sotaque.

Se as três concordam *e* a derivação à mão do tick 0 e do tick 1 confere, a
chance de um erro comum sobreviver cai de verdade.
