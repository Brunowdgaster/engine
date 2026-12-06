# engine — motor próprio vs. Godot, comparados em algo que dá para medir

<!-- APRESENTACAO: gerado por p12-toolbelt/lua/apresenta.lua -->

## Sobre este repositório — **P07 de 14**

Este é o **projeto P07 — `engine`**, o sétimo de **catorze** repositórios de um
portfólio cuja finalidade é demonstrar domínio do **maior número possível
de linguagens de programação** — hoje **102 linguagens distintas**, e cada
uma **verificada por execução**, não por aparecer numa lista.

O que isso quer dizer, concretamente: nenhuma linguagem entra na contagem
por ter um arquivo no repositório. Ela entra quando existe uma suíte que a
**roda** e compara o resultado com uma referência independente — e quando
essa suíte passa na integração contínua, numa máquina limpa. São
**121 de 132** itens feitos no conjunto.

O índice — o plano dos catorze projetos, o ambiente completo e a contagem
auditável — está em
**[poliglota](https://github.com/Brunowdgaster/poliglota)**, onde este repositório
aparece como **P07**.

### As seis linguagens deste projeto

- **C#**
- **C++**
- **GDScript**
- **GLSL**
- **HLSL**
- **Lua**

### As ferramentas usadas, e por quê

Motor próprio contra Godot, comparados em **determinismo** — a única coisa
medível numa comparação de motores. `g++` compila o motor, `godot3-server`
roda a versão em GDScript **sem janela**, `lua5.4` é a quarta implementação e
o sistema de *mods*, o `.NET 10` (ação oficial) é a quinta, e
`glslang-tools` + `spirv-tools` compilam e validam os passos em GLSL e HLSL
para SPIR-V.

Cada ferramenta prova algo que as outras não: o `.NET` com
`CheckForOverflowUnderflow` faz a aritmética **levantar** no estouro — é a
única das cinco capaz de provar que *nenhuma multiplicação* estourou. O Lua
é a única onde um `float` vazado é possível **e** detectável (`math.type`),
porque `string.format("%d", 3.0)` imprime `3` e o vazamento seria invisível
na comparação byte a byte.

Toda ferramenta instalada para este portfólio está registrada no
**[AMBIENTE.md](https://github.com/Brunowdgaster/poliglota/blob/main/AMBIENTE.md)**
do índice — com versão, tamanho em disco, **o comando que a desinstala**
e o motivo de ela existir. **Nada foi pago**: a regra declarada do
portfólio é usar apenas o que é gratuito e sem cadastro.

### Como foi desenvolvido

Cinco implementações independentes, 600 *ticks*, e o mesmo estado **byte a
byte**. O placar não é escrito à mão: ele é **contado** em tempo de execução,
e vale `quatro` quando o Godot está ausente.

Os *shaders* fazem **3 dos 4 passos** da simulação, e o motivo é o conteúdo:
o passo 4 resolve colisões iterando pares em ordem lexicográfica, e troca de
velocidades **não comuta** — invocações de *compute shader* não têm ordem
definida, então é exatamente ali que paralelismo e determinismo se
contradizem. O `frontend` HLSL do glslang não tem `int64_t`, o que forçou
emular o produto em *limbs* de 16 bits — verificado contra `int64` nos
**7299** pares reais.

O método é o mesmo nos catorze repositórios: **a afirmação
vem sempre com o comando que a verifica**. Quando uma ferramenta falta, a
suíte diz `pulado` em vez de passar em silêncio — e a variável de
ambiente **`P07_EXIGE=1`** transforma pulo em falha, que é o modo que a
integração contínua usa. *Verde porque a ferramenta faltou* não é verde.

<!-- FIM APRESENTACAO -->

O plano deste projeto promete comparar **motor próprio vs. Godot vs. Unreal**.
A comparação só vale se for sobre algo medível: *"qual é mais produtivo"* sem
número é opinião, e *"qual renderiza mais bonito"* não é verificável num
repositório.

O que dá para medir — e o que decide se um motor serve para o gênero mais
exigente — é **determinismo**.

## As cinco implementações, e o que cada uma pode provar que as outras não

O eixo deste projeto é **determinismo**, e a prova é `cmp`. Cinco
implementações independentes produzem o mesmo estado byte a byte nos 600
ticks — mas elas não são cinco cópias da mesma afirmação. Cada uma responde
uma pergunta que as outras não alcançam:

| impl. | divisão truncada | estouro de inteiro | o que só ela prova |
|---|---|---|---|
| **C++** | `/` já trunca | **dá a volta**, em silêncio | é o motor, a base da comparação |
| **Python** | `//` é **piso** → escrita à mão | **nunca estoura** | que o spec não depende do padrão de nenhuma linguagem |
| **Lua 5.4** | `//` é **piso** → escrita à mão | **dá a volta**, medido | que **nenhum float vazou** — `math.type` |
| **C#** | `/` já trunca | **levanta** (`checked`) | que **nenhuma multiplicação estourou** nos 600 ticks |
| **GDScript** | `/` já trunca | dá a volta | que o Godot concorda com o motor próprio |

### Lua — o sistema de mods, e a guarda que só ele pode ter

O plano põe Lua como o sistema de **mods**, que é o uso canônico da linguagem.
Num motor determinístico isso carrega um requisito que ninguém enuncia: o
script do mod roda **dentro** do passo de simulação, então se ele introduzir um
`float`, o lockstep quebra — num cliente, num tick qualquer, dez minutos
depois.

E aqui está o achado. Medido:

```
string.format("%d", 3.0)   -->  "3"
```

**Um float de valor inteiro imprime igual a um inteiro.** Então a saída — que é
exatamente o que o `cmp` deste projeto compara — **não distingue os dois**. Um
mod que fizesse `v = v / 2` em vez de `v // 2` passaria no teste byte a byte em
todo tick cujo resultado fosse par, e divergiria nos outros.

Mas o Lua 5.4 tem `math.type`, que separa `integer` de `float` em execução. Das
cinco, é a **única** onde o vazamento é possível **e** detectável de dentro:
C++, C# e GDScript têm tipo estático, e o Python não tem subtipo de inteiro. A
guarda cobre toda saída de `tdiv`, e `lua lua/sim.lua --tipos` demonstra que
ela aborta (código 70) — porque guarda que não dispara não mede nada.

### C# — o que ele **não** traz, dito primeiro

O `/` do C# trunca em direção a zero, igual a C++ e GDScript. Então `Tdiv` aqui
é **uma barra** e mais nada, e este arquivo **concorda com o C++ por
construção** justamente na operação que mais interessaria confirmar. É o mesmo
registro do porte em Vala do `p01-metal-vm`, que acerta os casos de sinal
porque compila para C: **concordância que vem de graça não é evidência.**

O que ele traz é outra coisa. Esta simulação faz milhares de multiplicações de
ponto fixo, e a pergunta que nenhuma das outras responde é *e se uma delas
estourar?*

```
C++, Lua, GDScript   dão a volta, em silêncio
Python               nunca estoura — e por isso também nunca avisa
C# com checked       LEVANTA
```

Com `<CheckForOverflowUnderflow>true</CheckForOverflowUnderflow>`, este arquivo
bater byte a byte nos 600 ticks diz **mais** que "o mesmo resultado": diz que
**nenhuma multiplicação estourou no caminho**. E `--estouro` prova que a
verificação está ligada de verdade, em vez de confiar numa linha do `.csproj`.

### GLSL e HLSL — nível **compilado**, e a afirmação que sobra

Não há GPU nem driver Vulkan nesta máquina, e shader que "deve funcionar" não é
verificação. O nível declarado é o mesmo do `p06-gpu-arena`: **compilado e
validado**, execução **não** afirmada.

Mas sobra uma afirmação verificável sem GPU, e ela é exatamente o eixo do
projeto:

> O módulo SPIR-V não contém **uma** instrução de ponto flutuante.

Isso é uma **contagem no desmontado** (`spirv-dis | grep -c 'OpTypeFloat|OpF…'`),
não uma opinião sobre o fonte — e `shaders/confere.sh` falha se não for zero.
Falha também se o `spirv-dis` faltar, em vez de pular: afirmação não medida não
entra no verde.

#### O achado: o HLSL aqui **não tem** inteiro de 64 bits

```
RWStructuredBuffer<int64_t> v : register(u0);
error at column 26, HLSL parsing failed
```

O `int64_t` do HLSL existe no Shader Model 6 e quem o implementa é o **DXC**,
que não tem pacote livre nesta distribuição. O frontend de HLSL do
`glslangValidator` — o mesmo que o `p06` usa — não o conhece.

E 32 bits **não bastam**. A simulação foi instrumentada para colher todos os
pares que chegam a `mul()` nos 600 ticks:

| | |
|---|---|
| pares distintos | **7.299** |
| faixa de `a` | −1.692.064 a 1.692.064 |
| valores de `b` | 1092 ou 58982 |
| produto máximo | **99.801.318.848** |

Isso passa do `int32` (2,1e9) **e** do `uint32` (4,29e9). O *estado* cabe em 32
bits; só o produto intermediário não.

Então o HLSL **emula** o produto em limbs de 16 bits. O termo que decide é
`al*bl`: com dois limbs de 16 bits ele chega a 3,87e9 — **estoura `int32` e cabe
em `uint32`** —, e é por isso que a emulação é em `uint`. Uma versão em `int`
erraria exatamente nos valores grandes, que são os que importam.

**E a emulação é verificada, não "deve funcionar":** ela roda contra o inteiro
de 64 bits nos **7.299 pares reais**, na CPU, onde se *pode* executar —
**zero divergências**. O script também falha se o produto couber em `int32`,
porque aí a emulação seria complicação gratuita e este texto estaria mentindo.

#### E por que os shaders fazem só 3 dos 4 passos

O passo 4 é a colisão, sobre pares `(i,j)` com `i<j` **em ordem
lexicográfica** — e a ordem é parte da especificação, porque a troca de
velocidades **não comuta**. As invocações de um shader de computação não têm
ordem definida entre si.

Então o passo 4 não é "difícil de paralelizar": é **onde paralelismo e
determinismo se contradizem**. Fazê-lo no shader daria um resultado plausível e
não reproduzível — que é precisamente o que este projeto existe para recusar.

## O que este projeto NÃO afirma

Que há renderização, janela, textura, som ou GIF de gameplay. **Não há.**

O núcleo aqui é *headless* de propósito. Quando houver render, a linha do
roadmap muda; até lá ela está marcada como **não cumprida**, não como feita.

## Por que determinismo é a pergunta certa

Não é preciosismo acadêmico. É a condição de existência de:

- **lockstep multiplayer** (RTS, fighting games): a rede transmite só os
  *inputs*, e cada máquina simula o resto. Um bit de divergência e os
  jogadores passam a ver partidas diferentes;
- **replays que não são vídeo**: um arquivo de 2 KB de inputs reproduz uma
  partida de 40 minutos;
- **testes de regressão de gameplay**: sem determinismo, *"o boss ficou mais
  difícil?"* não tem resposta objetiva.

E é a coisa que mais se perde sem ninguém notar, porque um jogo
não-determinístico **parece funcionar perfeitamente** em sessão única.

A especificação completa está em
[`DETERMINISMO.md`](DETERMINISMO.md): Q16.16 em `int64`, 12 entidades, 600
ticks, e a ordem dos quatro passos como parte normativa.

## A prova que dá sentido a todo o resto

A simulação **não usa ponto flutuante**. Essa é a decisão de projeto central,
e é o que motores de lockstep de verdade fazem.

Em vez de *afirmar* que `float` quebraria, a suíte **mede**: a mesma fonte, o
mesmo algoritmo, a mesma ordem de operações, compilada com quatro conjuntos de
flags.

| | `-O0` | `-O2` | `-O3 -ffast-math` | `+ -march=native` |
|---|---|---|---|---|
| **ponto fixo** | `e3f83ca4` | `e3f83ca4` | `e3f83ca4` | `e3f83ca4` |
| **`double`** | `fa6ca249` | `fa6ca249` | `93c4af9b` | `438863b7` |

**Ponto fixo: 1 resultado. `double`: 3 resultados.** A divergência já aparece
no tick 60 — `174.19368749999998` contra `174.19368750000001`.

Nada no código mudou entre as colunas. O que mudou foi a liberdade que o
compilador tem de reassociar somas que, em ponto flutuante, não são
associativas.

> Sem a linha do `double`, a linha do ponto fixo seria compatível com um teste
> que aprova qualquer coisa. É a lição do `alu_defeituosa.v` do
> [`p09-silicon`](https://github.com/Brunowdgaster/silicon) e, de forma mais
> cara, de uma mutação que **não mutava** no
> [`p08-tri-mobile`](https://github.com/Brunowdgaster/tri-mobile).

## O detalhe que decide a portabilidade: `/` e nunca `>>`

`mul(a, b)` divide por 65536. **Não desloca.**

Deslocamento à direita de número negativo é **piso**; divisão inteira é
**truncamento**. Para `-3`:

```
-3 >> 16    ==  -1     (piso)
-3 / 65536  ==   0     (truncamento)
```

Medido nas duas linguagens **antes** de escrever uma linha de simulação: C++ e
GDScript truncam igual, e ambas pisam igual no `>>`. A regra do spec é divisão
porque é a que as duas garantem.

## Cinco níveis, que não se misturam

| nível | o que mostra |
|---|---|
| **a derivação à mão** | o tick 0 e o tick 1 conferem com a conta feita no papel |
| **a concordância** | C++, Python e GDScript, `cmp` byte a byte |
| **a reprodutibilidade** | 5 execuções, 1 resultado |
| **a imunidade** | ponto fixo não muda com flag de compilador |
| **a detecção** | `double` **tem de** mudar — senão o nível anterior não diz nada |

```
ok    tick 0 confere com a derivacao a mao do LEIA.md
ok    tick 1 da entidade 0 confere com o exemplo trabalhado
ok    C++ == Python, byte a byte
ok    C++ == GDScript, byte a byte
ok    5 execucoes, 1 resultado
ok    ponto fixo: 1 resultado para as 4 flags (imune)
ok    double: 3 resultados para as 4 flags -- NAO e imune
```

## Por que a referência é em **Python**

Porque o `//` do Python é **piso**, não truncamento.

C++ e GDScript truncam por conta própria. Uma terceira implementação numa
linguagem que fizesse o mesmo herdaria o atalho junto — não seria uma terceira
opinião, seria **a mesma opinião num terceiro sotaque**. Em Python a divisão
truncada tem de ser *escrita*, e se o spec estivesse ambíguo quanto ao
arredondamento, é ali que a ambiguidade apareceria.

## E a derivação à mão estava errada — a implementação me corrigiu

Derivei `px = 44238` para a entidade 0 no tick 1. As três implementações
deram **`44237`**.

A conta certa é `53673984 / 65536 = 819` **exato**: eu havia calculado
`65536 × 818 = 53608448`, visto um resto de `65536`, e lido isso como sobra
fracionária em vez de perceber que era **mais um múltiplo inteiro**.

Vale registrar a direção: aqui a implementação corrigiu a mão, e não o
contrário. O cruzamento só funcionou **por não haver lado privilegiado** — se
o esperado tivesse saído de uma implementação, o erro teria virado o valor de
referência e a suíte ficaria verde para sempre sobre ele.

Está registrado em [`esperado/LEIA.md`](esperado/LEIA.md), com a conta errada
ao lado da certa.

## GDScript, e dois tropeços que valeram o tempo

[`gdscript/sim.gd`](gdscript/sim.gd) roda a **mesma** simulação dentro do
Godot 3.6.2, headless. É o outro lado da comparação que o projeto promete.

**1. O ponto de entrada é `_initialize()`, não `main()`.** Um `main()` nunca é
chamado: o `SceneTree` entra no loop e roda para sempre. A primeira tentativa
travou por 10 minutos antes de eu perceber.

**2. A saída vai para arquivo, não para a tela.** O engine escreve a versão,
um aviso de root e a linha do renderizador em `stdout` **antes** do script
rodar. Comparar `stdout` exigiria filtrar esse banner — e um filtro é mais uma
coisa capaz de errar calada. Escrever num arquivo elimina o problema em vez de
contorná-lo.

**3. A build certa é `godot3-server`, não `godot3`.** O `godot3` comum
inicializa OpenGL mesmo com `--no-window`, e cai no llvmpipe quando não há
GPU — funciona, mas faz a verificação depender de o Mesa estar presente, o
que não tem nada a ver com o que se quer medir.

Isso não virou preferência estética: a CI respondeu
`Package 'godot3' has no installation candidate` no runner, enquanto a build
de servidor instalou normalmente. As duas produzem a **mesma saída byte a
byte** — verificado antes da troca, não depois.

## O Godot roda localmente, e a CI não consegue instalá-lo

A concordância **C++ == GDScript** é verificada localmente e está verde. A CI
**não** a verifica, e isso está dito na saída da própria suíte em vez de
escondido atrás de um check verde.

O motivo foi estabelecido com evidência, em três idas:

1. `apt-get install godot3` → `Package 'godot3' has no installation candidate`.
   *Palpite: nome errado do pacote.*
2. Troquei para `godot3-server` → `Unable to locate package`.
   *Palpite: `universe` desabilitado.*
3. `add-apt-repository -y universe` + `apt-get update` sem `-qq`, imprimindo o
   estado real. O log respondeu:

```
Components: main universe restricted multiverse
Total package names: 180113
(nenhum pacote comecando com godot)
```

O `universe` **está** habilitado e o índice está completo — 180 mil nomes. O
espelho usado pelo runner simplesmente não carrega Godot.

> Os dois primeiros foram palpites meus, e o segundo me fez mudar duas coisas
> de uma vez. A terceira ida não mudou comportamento nenhum — só diagnóstico —
> e foi a que respondeu.

Um trabalho de CI que não instalasse nada e passasse verde seria **pior que
nenhum**: um selo sem conteúdo. Reproduza em qualquer máquina com o pacote:

```bash
sudo apt-get install -y godot3-server && P07_EXIGE=1 ./verifica.sh
```

## Rodar

```bash
sudo apt-get install -y g++ godot3-server
./verifica.sh                 # pula o que faltar
P07_EXIGE=1 ./verifica.sh     # pular passa a FALHAR (é o que a CI usa)
```

## Estrutura

```
DETERMINISMO.md        a especificação normativa
cpp/engine.cpp         o motor (o papel de C++ no plano)
cpp/engine_float.cpp   a MESMA simulação com double — alvo da detecção
python/referencia.py   a terceira implementação, em Python de propósito
gdscript/sim.gd        a mesma simulação no Godot 3, headless de verdade
esperado/LEIA.md       a derivação à mão, e o erro dela
verifica.sh            roda tudo; P07_EXIGE torna "pulado" em "falhou"
```

## O que está bloqueado, e não esquecido

**Unreal Blueprints** exige conta Epic e um download de dezenas de GB. Fica
declarado como bloqueado.

Das linguagens que o plano lista para este projeto, **C++, C#, Lua, HLSL e
GLSL já constam** em outros projetos deste portfólio — então o `engine` vale
mais por fechar uma dimensão do plano do que por contagem.

## Licença

MIT — ver [LICENSE](LICENSE).
