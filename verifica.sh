#!/usr/bin/env bash
# verifica.sh -- a suite do p07-engine.
#
#     ./verifica.sh                 pula o que nao estiver instalado
#     P07_EXIGE=1 ./verifica.sh     pular passa a FALHAR (e o que a CI usa)
#
# ## O que esta suite verifica, e o que ela NAO verifica
#
# Nao ha render, nao ha janela, nao ha GIF de gameplay. O DETERMINISMO.md diz
# por que: o que da para verificar num repositorio, e o que custa caro quando
# esta errado, e o NUCLEO DETERMINISTICO -- a condicao de existencia de
# lockstep multiplayer, de replays que nao sao video e de testes de regressao
# de gameplay.
#
# Cinco niveis, que nao se misturam:
#
#   1. a derivacao A MAO do tick 0 e do tick 1 confere;
#   2. tres implementacoes independentes concordam byte a byte;
#   3. a mesma implementacao repetida da a mesma saida;
#   4. o ponto fixo e IMUNE a flag de compilador;
#   5. a variante com `double` NAO e imune -- sem isso, o nivel 4 nao
#      significa nada, porque um teste que nunca viu o caso ruim nao
#      demonstrou que separa bom de ruim.
set -u -o pipefail
cd "$(dirname "$0")"

EXIGE="${P07_EXIGE:-}"
falhas=0
pulados=0
ADIADO=""   # verdadeiro quando esta execucao NAO verificou o Godot

verde()    { printf '\033[32m%s\033[0m' "$1"; }
vermelho() { printf '\033[31m%s\033[0m' "$1"; }
cinza()    { printf '\033[90m%s\033[0m' "$1"; }
cabecalho() { printf '\n\033[1m=== %s ===\033[0m\n' "$1"; }
passa()  { printf '  %s    %s\n' "$(verde ok)" "$1"; }
falha()  { printf '  %s %s\n' "$(vermelho FALHA)" "$1"; falhas=$((falhas + 1)); }
pula()   {
    if [ -n "$EXIGE" ]; then
        falha "$1 (P07_EXIGE=1 trata pulado como falha)"
    else
        printf '  %s  %s\n' "$(cinza pulado)" "$1"
        pulados=$((pulados + 1))
    fi
}
tem() { command -v "$1" >/dev/null 2>&1; }

mkdir -p build
export GODOT_SILENCE_ROOT_WARNING=1

# ---------------------------------------------------------------- o motor
cabecalho "cpp/ -- o motor, que e o papel de C++ no plano"
if ! tem g++; then
    pula "g++ ausente: sudo apt-get install g++"
else
    if g++ -std=c++17 -O2 -Wall -Wextra -Werror -o build/engine cpp/engine.cpp 2>build/gxx.err; then
        passa "o C++ compila com -Wall -Wextra -Werror"
    else
        falha "o C++ nao compila limpo"
        head -5 build/gxx.err | sed 's/^/        /'
    fi
fi

if [ -x build/engine ]; then
    n=$(./build/engine | wc -l)
    if [ "$n" = "11" ]; then
        passa "11 linhas de amostra (tick 0 e os multiplos de 60)"
    else
        falha "esperava 11 linhas de amostra, vieram $n"
    fi
fi

# --------------------------------------------- a derivacao a mao, conferida
cabecalho "esperado/ -- a derivacao A MAO, e nao a saida de um programa"
# Rodar uma implementacao e salvar a saida mediria a concordancia do programa
# consigo mesmo: um erro entraria no esperado junto com a saida.
#
# Seiscentos ticks nao sao deriváveis a mao, e fingir que foram seria pior que
# nada. O que da, e o que esta aqui, e o tick 0 inteiro e o tick 1 de uma
# entidade -- e e por isso que o tick 0 ENTRA na saida da simulacao: o ancora
# fica dentro do que se compara.
if [ ! -x build/engine ]; then
    pula "sem o motor nao da para conferir a derivacao"
else
    esperado_t0='0|10543104|14671872|-32768|-40960'
    obtido_t0=$(./build/engine | head -1)
    if [ "$obtido_t0" = "$esperado_t0" ]; then
        passa "tick 0 confere com a derivacao a mao do LEIA.md"
    else
        falha "tick 0 divergiu da derivacao a mao"
        printf '        esperado %s\n        obtido   %s\n' "$esperado_t0" "$obtido_t0"
    fi

    esperado_t1='1|0|44237|27826|-49152|-50788'
    obtido_t1=$(./build/engine --tick 1 | awk -F'|' '$2==0')
    if [ "$obtido_t1" = "$esperado_t1" ]; then
        passa "tick 1 da entidade 0 confere com o exemplo trabalhado"
    else
        falha "tick 1 divergiu do exemplo trabalhado"
        printf '        esperado %s\n        obtido   %s\n' "$esperado_t1" "$obtido_t1"
    fi
fi

# ------------------------------------------- a referencia independente
cabecalho "python/ -- a terceira implementacao, e por que ela e em Python"
# Porque o `//` do Python e PISO, nao truncamento. C++ e GDScript truncam por
# conta propria, e uma referencia numa linguagem que fizesse o mesmo herdaria
# o atalho junto: nao seria uma terceira opiniao, seria a mesma opiniao num
# terceiro sotaque. Em Python a divisao truncada tem de ser ESCRITA.
if ! tem python3 || [ ! -x build/engine ]; then
    pula "sem python3 ou sem o motor"
else
    ./build/engine > build/cpp.txt
    python3 python/referencia.py > build/py.txt
    if cmp -s build/cpp.txt build/py.txt; then
        passa "C++ == Python, byte a byte"
    else
        falha "C++ e Python divergem"
        diff build/cpp.txt build/py.txt | head -6 | sed 's/^/        /'
    fi

    ./build/engine --completo > build/cppc.txt
    python3 python/referencia.py --completo > build/pyc.txt
    if cmp -s build/cppc.txt build/pyc.txt; then
        passa "C++ == Python tambem no estado completo ($(wc -l < build/cppc.txt) linhas)"
    else
        falha "divergem no estado completo"
        diff build/cppc.txt build/pyc.txt | head -6 | sed 's/^/        /'
    fi
fi

# ---------------------------------------------------------------- o Godot
cabecalho "gdscript/ -- o outro lado da comparacao que o projeto promete"
# Prefere `godot3-server`: e a build HEADLESS de verdade, sem renderizador
# nenhum. O `godot3` comum inicializa OpenGL mesmo com `--no-window` e cai no
# llvmpipe quando nao ha GPU -- funciona, mas faz a verificacao depender de
# Mesa estar presente, o que nao tem nada a ver com o que se quer medir.
#
# E nao foi preferencia estetica: a CI respondeu
# `Package 'godot3' has no installation candidate` no runner, enquanto a build
# de servidor instalou. Verificado que as duas dao a MESMA saida, byte a byte.
GODOT=""
for cand in godot3-server godot3; do
    if tem "$cand"; then GODOT="$cand"; break; fi
done

# O ponto de entrada de um script `-s` e `_initialize()`. Um `main()` nunca e
# chamado: o SceneTree entra no loop e roda PARA SEMPRE -- a primeira
# tentativa travou 10 minutos por isso.
#
# E a saida vai para ARQUIVO, nao para a tela: o engine escreve versao, aviso
# de root e (no godot3 comum) a linha do renderizador em stdout antes do
# script rodar. Filtrar esse banner seria mais uma coisa capaz de errar calada.
if [ -n "${P07_PULA_GODOT:-}" ]; then
    ADIADO=1
    printf '  %s  Godot adiado para o trabalho dedicado da CI\n' "$(cinza nota)"
elif [ -z "$GODOT" ]; then
    pula "Godot ausente: sudo apt-get install godot3-server"
    pula "godot3 ausente: sudo apt-get install godot3"
elif [ ! -x build/engine ]; then
    pula "sem o motor nao ha com que comparar o Godot"
else
    alvo="$(pwd)/build/gd.txt"
    rm -f "$alvo"
    if GD_SAIDA="$alvo" timeout 300 "$GODOT" --path gdscript -s sim.gd \
            >build/godot.log 2>&1 && [ -f "$alvo" ]; then
        passa "o GDScript roda headless e grava a saida via $GODOT"
    else
        falha "o GDScript nao produziu saida"
        grep -iE 'error|SCRIPT|parse' build/godot.log | head -4 | sed 's/^/        /'
    fi

    if [ -f "$alvo" ]; then
        if cmp -s build/cpp.txt "$alvo"; then
            passa "C++ == GDScript, byte a byte"
        else
            falha "C++ e GDScript divergem"
            diff build/cpp.txt "$alvo" | head -6 | sed 's/^/        /'
        fi
    fi

    alvoc="$(pwd)/build/gdc.txt"
    rm -f "$alvoc"
    GD_SAIDA="$alvoc" GD_COMPLETO=1 timeout 300 "$GODOT" --path gdscript \
        -s sim.gd >/dev/null 2>&1
    if [ -f "$alvoc" ] && cmp -s build/cppc.txt "$alvoc"; then
        passa "C++ == GDScript tambem no estado completo"
    elif [ -f "$alvoc" ]; then
        falha "divergem no estado completo"
        diff build/cppc.txt "$alvoc" | head -4 | sed 's/^/        /'
    else
        falha "o GDScript nao produziu o estado completo"
    fi
fi

# ------------------------------------------------------ reprodutibilidade
cabecalho "a mesma implementacao, repetida"
# Trivial de passar e barato de rodar -- e se algum dia falhar, a causa esta
# em memoria nao inicializada ou em ordem de iteracao de container, que e o
# defeito que este projeto inteiro existe para excluir.
if [ ! -x build/engine ]; then
    pula "sem o motor"
else
    h=$(for _ in 1 2 3 4 5; do ./build/engine | md5sum; done | sort -u | wc -l)
    if [ "$h" = "1" ]; then
        passa "5 execucoes, 1 resultado"
    else
        falha "5 execucoes deram $h resultados diferentes"
    fi
fi

# --------------------------------- o nivel que da sentido a todos os outros
cabecalho "ponto fixo contra double: a prova de que a regra do spec importa"
# Esta secao e o controle do experimento, nos dois sentidos.
#
# POSITIVO: a mesma fonte em ponto fixo, sob quatro conjuntos de flags, TEM de
# dar o mesmo byte. Inteiro nao reassocia.
#
# NEGATIVO: a mesma simulacao com `double` TEM de mudar com a flag. Se nao
# mudar, a afirmacao do DETERMINISMO.md sobre ponto flutuante nao se sustenta
# nesta maquina, e o documento tem de ser corrigido em vez de mantido por fe.
#
# Sem o negativo, o positivo e compativel com um teste que aprova qualquer
# coisa -- a licao do alu_defeituosa.v do p09 e, mais caro, de uma mutacao que
# NAO mutava no p08.
FLAGS=("-O0" "-O2" "-O3 -ffast-math" "-O3 -ffast-math -march=native")
if ! tem g++ || ! tem md5sum; then
    pula "sem g++ ou md5sum"
else
    hs=""
    for f in "${FLAGS[@]}"; do
        if g++ -std=c++17 $f -o build/e_t cpp/engine.cpp 2>/dev/null; then
            hs="$hs$(./build/e_t | md5sum | cut -c1-16)\n"
        else
            hs="$hs(falhou ao compilar)\n"
        fi
    done
    u=$(printf "$hs" | sort -u | wc -l)
    if [ "$u" = "1" ]; then
        passa "ponto fixo: 1 resultado para as ${#FLAGS[@]} flags (imune)"
    else
        falha "ponto fixo mudou com a flag ($u resultados) -- isso nao deveria acontecer"
        printf "$hs" | sed 's/^/        /'
    fi

    hf=""
    for f in "${FLAGS[@]}"; do
        if g++ -std=c++17 $f -o build/f_t cpp/engine_float.cpp 2>/dev/null; then
            hf="$hf$(./build/f_t | md5sum | cut -c1-16)\n"
        fi
    done
    uf=$(printf "$hf" | sort -u | wc -l)
    if [ "$uf" -gt 1 ]; then
        passa "double: $uf resultados para as ${#FLAGS[@]} flags -- NAO e imune"
        printf "$hf" | sed 's/^/        /'
        echo "        (e por isso que o spec proibe float: a mesma fonte, o mesmo"
        echo "         algoritmo, a mesma ordem -- e bytes diferentes)"
    else
        falha "double deu 1 resultado: a afirmacao do spec NAO se sustenta aqui"
        echo "        Corrija o DETERMINISMO.md em vez de manter a alegacao."
    fi
fi

# ------------------------------------------- o que ainda nao esta aqui
cabecalho "o que ainda nao esta aqui"
printf '  %s  nenhum render, janela ou GIF -- ver o DETERMINISMO.md\n' "$(cinza declarado)"
printf '  %s  Unreal Blueprints exige conta Epic: bloqueado, nao esquecido\n' "$(cinza declarado)"
printf '  %s  C++, C#, Lua, HLSL e GLSL do plano ja constam em outros projetos\n' "$(cinza declarado)"

# ----------------------------------------------------------------- placar
cabecalho "placar"
printf '  falhas: %d    pulados: %d\n' "$falhas" "$pulados"
if [ "$falhas" -gt 0 ]; then
    printf '\n%s\n' "$(vermelho FALHOU)"
    exit 1
fi
if [ "$pulados" -gt 0 ]; then
    printf '\n\033[33mpassou, com %d pulado(s)\033[0m -- use P07_EXIGE=1 para exigir todos\n' "$pulados"
else
    # O numero de implementacoes e CONTADO, nao escrito a mao: em modo sem
    # Godot sao duas, e dizer "tres" ali seria falso -- o aviso logo abaixo
    # nao desfaz uma afirmacao errada, so a acompanha.
    if [ -n "$ADIADO" ]; then quantas=duas; else quantas=tres; fi
    printf '
%s -- %s implementacoes concordam byte a byte,
' "$(verde PASSOU)" "$quantas"
    printf '         a derivacao a mao confere, e a prova de que a regra
'
    printf '         do ponto fixo importa esta medida e nao professada
'
    # Em modo sem Godot o placar acima e verdadeiro e INCOMPLETO. Dizer so
    # "PASSOU" na ultima linha -- que e a que se le -- seria o mesmo
    # rotulo-que-nada-verifica que esta suite existe para cacar.
    if [ -n "$ADIADO" ]; then
        printf '
[33m         mas o GDScript NAO foi verificado aqui.[0m
'
        printf '         A concordancia com o Godot roda no trabalho dedicado.
'
    fi
fi
