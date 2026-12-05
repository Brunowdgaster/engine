#!/usr/bin/env bash
# confere.sh -- os dois shaders, e a unica afirmacao que vale sem GPU.
#
#     bash shaders/confere.sh
#
# ## O nivel declarado
#
# Nao ha GPU nem driver Vulkan nesta maquina. Entao estes shaders NAO sao
# executados, e o projeto nao afirma que foram -- mesmo nivel declarado do
# p06-gpu-arena: COMPILADO e validado.
#
# O que se pode verificar sem GPU, e que por sorte e exatamente o eixo deste
# projeto:
#
#   1. os dois compilam para SPIR-V que o `spirv-val` aceita;
#   2. nenhum dos dois modulos contem UMA instrucao de ponto flutuante --
#      contado no desmontado, nao afirmado no comentario;
#   3. o GLSL usa inteiro de 64 bits e o HLSL NAO PODE, e isso esta medido;
#   4. a emulacao de 32 bits do HLSL bate com int64 nos 7.299 pares que a
#      simulacao realmente produz (conferido na CPU, onde se pode executar).
#
# Num motor deterministico, (2) e a afirmacao que importa: um `float` no passo
# de simulacao e a divergencia de lockstep que aparece num cliente, num tick
# qualquer, dez minutos depois.
set -uo pipefail
cd "$(dirname "$0")/.."

RUINS=0
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

if ! command -v glslangValidator >/dev/null 2>&1; then
    echo "  glslangValidator ausente (pacote glslang-tools)" >&2
    exit 127
fi

echo
echo "os dois shaders: compilacao e validacao"
echo

if glslangValidator -V --target-env vulkan1.0 -o "$TMP/glsl.spv" \
        glsl/passo.comp > "$TMP/glsl.log" 2>&1; then
    echo "  ok      glsl/passo.comp compila para SPIR-V"
else
    echo "  FALHA   glsl/passo.comp nao compila"
    head -4 "$TMP/glsl.log" | sed 's/^/          /'
    RUINS=$((RUINS + 1))
fi

# O HLSL passa pelo MESMO compilador, com o frontend de HLSL (-D). E o mesmo
# caminho que o p06-gpu-arena usa.
if glslangValidator -V -D -S comp --target-env vulkan1.0 -e main \
        -o "$TMP/hlsl.spv" hlsl/passo.hlsl > "$TMP/hlsl.log" 2>&1; then
    echo "  ok      hlsl/passo.hlsl compila para SPIR-V (frontend -D)"
else
    echo "  FALHA   hlsl/passo.hlsl nao compila"
    head -4 "$TMP/hlsl.log" | sed 's/^/          /'
    RUINS=$((RUINS + 1))
fi

if command -v spirv-val >/dev/null 2>&1; then
    for n in glsl hlsl; do
        if [ -f "$TMP/$n.spv" ] && spirv-val "$TMP/$n.spv" >/dev/null 2>&1; then
            echo "  ok      o SPIR-V do $n passa no spirv-val"
        else
            echo "  FALHA   o SPIR-V do $n nao valida"
            RUINS=$((RUINS + 1))
        fi
    done
else
    echo "  (spirv-val ausente: validacao do modulo pulada)"
fi

echo
echo "a afirmacao de determinismo: ZERO ponto flutuante"
echo

if ! command -v spirv-dis >/dev/null 2>&1; then
    echo "  FALHA   spirv-dis ausente -- sem ele esta afirmacao nao e medida,"
    echo "          e uma afirmacao nao medida nao entra no verde"
    RUINS=$((RUINS + 1))
else
    for n in glsl hlsl; do
        [ -f "$TMP/$n.spv" ] || continue
        spirv-dis "$TMP/$n.spv" > "$TMP/$n.dis" 2>/dev/null
        # Tipos de float E instrucoes de float. O `OpF[A-Z][a-z]` cobre
        # OpFMul, OpFAdd, OpFDiv, OpFOrdLessThan, OpFConvert e companhia.
        nf=$(grep -cE 'OpTypeFloat|OpF[A-Z][a-z]' "$TMP/$n.dis")
        if [ "$nf" -eq 0 ]; then
            echo "  ok      $n: 0 instrucoes de ponto flutuante no modulo"
        else
            echo "  FALHA   $n: $nf instrucao(oes) de ponto flutuante"
            grep -oE 'OpTypeFloat|OpF[A-Z][a-z]+' "$TMP/$n.dis" \
                | sort -u | head -5 | sed 's/^/          /'
            RUINS=$((RUINS + 1))
        fi
    done
fi

echo
echo "o inteiro de 64 bits: um tem, o outro NAO PODE"
echo

# `grep -c` JA imprime 0 quando nao acha -- e sai com codigo 1. Entao
# `|| echo 0` acrescenta um SEGUNDO zero, e o resultado fica com DUAS
# linhas -- um zero do grep e outro do echo -- que o `[` rejeita com
# "integer expected". Foi o que aconteceu na primeira
# execucao deste arquivo.
i64_glsl=$(grep -c 'OpTypeInt 64 1' "$TMP/glsl.dis" 2>/dev/null); i64_glsl=${i64_glsl:-0}
i64_hlsl=$(grep -c 'OpTypeInt 64 1' "$TMP/hlsl.dis" 2>/dev/null); i64_hlsl=${i64_hlsl:-0}
printf '  %-8s OpTypeInt 64 1: %s\n' glsl "$i64_glsl"
printf '  %-8s OpTypeInt 64 1: %s\n' hlsl "$i64_hlsl"

if [ "$i64_glsl" -ge 1 ] && [ "$i64_hlsl" -eq 0 ]; then
    echo "  ok      o GLSL usa int64; o HLSL emula em limbs de 16 bits"
    echo "          (o frontend de HLSL do glslang nao conhece int64_t --"
    echo "           quem o implementa e o DXC, sem pacote livre aqui)"
else
    echo "  FALHA   a assimetria medida nao e a publicada"
    echo "          se o HLSL passou a ter int64, a emulacao ficou obsoleta"
    echo "          e o cabecalho do .hlsl precisa mudar"
    RUINS=$((RUINS + 1))
fi

# E o SPIR-V do HLSL tem de mostrar a emulacao: multiplicacoes e
# deslocamentos. Sem isto, "emula em limbs" seria afirmacao sobre o fonte e
# nao sobre o modulo gerado.
if [ -f "$TMP/hlsl.dis" ]; then
    nmul=$(grep -c 'OpIMul' "$TMP/hlsl.dis")
    nshift=$(grep -c 'OpShiftRightLogical' "$TMP/hlsl.dis")
    if [ "$nmul" -ge 3 ] && [ "$nshift" -ge 1 ]; then
        echo "  ok      e o modulo do HLSL mostra a emulacao:"
        echo "          $nmul OpIMul e $nshift OpShiftRightLogical"
    else
        echo "  FALHA   o modulo do HLSL nao mostra a emulacao"
        echo "          ($nmul OpIMul, $nshift OpShiftRightLogical)"
        RUINS=$((RUINS + 1))
    fi
fi

echo
echo "a emulacao, conferida contra int64 na CPU"
echo

if ! command -v python3 >/dev/null 2>&1; then
    echo "  FALHA   python3 ausente -- a emulacao ficaria sem conferencia"
    RUINS=$((RUINS + 1))
elif python3 -I shaders/emulacao.py; then
    :
else
    echo "  FALHA   a emulacao divergiu do inteiro de 64 bits"
    RUINS=$((RUINS + 1))
fi

echo
echo "  Nivel declarado: COMPILADO e verificado estaticamente. Execucao em"
echo "  GPU NAO e afirmada -- nao ha GPU nem driver Vulkan nesta maquina, e"
echo "  shader que 'deve funcionar' nao e verificacao."
echo
if [ $RUINS -eq 0 ]; then
    echo "  os dois shaders conferem"
else
    echo "  $RUINS falha(s)"
fi
exit $((RUINS > 0))
