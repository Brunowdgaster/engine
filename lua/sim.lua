#!/usr/bin/env lua
-- sim.lua -- a QUARTA implementacao da mesma simulacao, escrita do
-- DETERMINISMO.md.
--
--     lua lua/sim.lua              as 11 linhas de amostra
--     lua lua/sim.lua --completo   o estado por entidade
--     lua lua/sim.lua --tick N     o estado completo de UM tick
--     lua lua/sim.lua --tipos      a guarda de tipo, demonstrada
--
-- ## Por que Lua entra, e o que ela traz que as outras tres nao podem trazer
--
-- O plano deste projeto poe Lua como o sistema de MODS -- o uso canonico da
-- linguagem. Um sistema de mods num motor deterministico tem um requisito que
-- ninguem enuncia e todos descobrem tarde: o script do mod roda DENTRO do
-- passo de simulacao, entao se ele introduzir um float, o lockstep quebra e a
-- divergencia aparece num cliente, num tick qualquer, dez minutos depois.
--
-- Por isso esta nao e so "a mesma conta num quarto sotaque".
--
-- ## O primeiro problema: o `//` do Lua tambem e PISO
--
-- Igual ao Python, e diferente de C++ e GDScript:
--
--     -7 // 2  ==  -4      (piso, o que o Lua faz)
--     -7  / 2  ==  -3.5    (FLOAT, proibido neste projeto)
--     o spec manda  -3     (truncamento em direcao a zero)
--
-- Entao `tdiv` tem de ser escrita aqui tambem. Isso e bom: o spec nao tem
-- padrao da linguagem para me salvar, e a ambiguidade aparece.
--
-- ## O segundo: `/` SEMPRE devolve float, mesmo entre inteiros
--
-- Medido: `math.type(7 // 2)` e `integer`, `math.type(7 / 2)` e `float`. Em
-- C++ um `int / int` continua `int` e o compilador nao deixa passar o
-- contrario. Em Lua uma barra trocada por descuido converte o estado inteiro
-- da simulacao para ponto flutuante, silenciosamente.
--
-- ## E o terceiro, que e o achado: `%d` ACEITA float
--
--     string.format("%d", 3.0)   -->  "3"
--
-- Um float que por acaso tenha valor inteiro IMPRIME IGUAL a um inteiro.
-- Entao a saida -- que e o que o `cmp` deste projeto compara -- NAO
-- distingue os dois. Um mod que fizesse `v = v / 2` em vez de `v // 2`
-- passaria pelo teste byte a byte em todos os ticks em que o resultado fosse
-- par, e divergiria nos outros.
--
-- Mas o Lua 5.4 tem `math.type`, que separa `integer` de `float` em tempo de
-- execucao. Entao esta e a UNICA das quatro implementacoes onde o vazamento
-- de float e possivel E detectavel de dentro do programa:
--
--     C++        impossivel: o tipo e estatico
--     GDScript   o `int` e estatico tambem
--     Python     possivel, e INDETECTAVEL por tipo -- o `int` do Python nao
--                tem subtipo, e `isinstance(x, int)` e False para `3.0` mas
--                `%d` imprime igual, entao so um assert explicito pegaria
--     Lua        possivel, e `math.type` pega
--
-- A guarda esta em `inteiro()` e cobre toda saida de `tdiv`. O modo `--tipos`
-- demonstra que ela dispara.
--
-- ## Uma nota sobre indice: aqui o indice ENTRA NA FISICA
--
-- Tabela de Lua e 1-indexada por convencao, e as formulas iniciais usam o
-- indice da entidade:
--
--     px[i] = tdiv((i * 37 + 11) * UM, 16)
--
-- Entao um erro de um em `i` nao desloca um vetor: muda a SIMULACAO. O estado
-- e guardado 1-indexado (idiomatico), e o `i` da fisica e da saida e
-- 0-indexado, convertido num lugar so -- `idx = i + 1`. A saida inclui o `i`,
-- entao a troca apareceria no `cmp`.
--
-- ## O que NAO esta aqui
--
-- Sandbox e hot reload, que sao a outra metade do que um sistema de mods
-- precisa. Este arquivo estabelece a parte mensuravel -- que o script produz
-- o MESMO estado, bit a bit, que o motor em C++ -- e o roadmap do P07 continua
-- marcando "mods com sandbox" como nao cumprido, nao como feito.

local UM          = 65536
local DT          = 1092
local G           = -9 * UM
local MUNDO       = 64 * UM
local RESTITUICAO = 58982
local N           = 12
local TICKS       = 600
local AMOSTRA     = 60

-- A guarda. Devolve o proprio valor para poder embrulhar expressoes.
local function inteiro(x, onde)
  if math.type(x) ~= "integer" then
    io.stderr:write(string.format(
      "sim.lua: FLOAT vazou em %s: %s (math.type=%s)\n",
      onde, tostring(x), tostring(math.type(x))))
    os.exit(70)
  end
  return x
end

-- Divisao inteira truncada em direcao a zero, como C++ e GDScript.
--
-- Nao e `a // b`: para sinais opostos o piso do Lua fica uma unidade abaixo.
-- Nao e `a / b` arredondado: isso passaria por float, que e justamente o que
-- este projeto nao faz.
local function tdiv(a, b)
  inteiro(a, "tdiv(a)")
  inteiro(b, "tdiv(b)")
  local q = math.abs(a) // math.abs(b)
  if (a >= 0) == (b >= 0) then return q end
  return -q
end

local function mul(a, b)
  return tdiv(a * b, UM)
end

local function inicia()
  local px, py, vx, vy = {}, {}, {}, {}
  for i = 0, N - 1 do
    local idx = i + 1
    px[idx] = tdiv((i * 37 + 11) * UM, 16)
    py[idx] = tdiv((i * 53 + 7) * UM, 16)
    vx[idx] = tdiv(((i * 29) % 13 - 6) * UM, 8)
    vy[idx] = tdiv(((i * 41) % 11 - 5) * UM, 8)
  end
  return px, py, vx, vy
end

local function parede(p, v)
  if p < 0 then
    return -p, mul(-v, RESTITUICAO)
  end
  if p > MUNDO then
    return 2 * MUNDO - p, mul(-v, RESTITUICAO)
  end
  return p, v
end

local function tick(px, py, vx, vy)
  -- 1. gravidade
  local g = mul(G, DT)
  for idx = 1, N do
    vy[idx] = vy[idx] + g
  end

  -- 2. integracao, com o vy JA atualizado pelo passo 1
  for idx = 1, N do
    px[idx] = px[idx] + mul(vx[idx], DT)
    py[idx] = py[idx] + mul(vy[idx], DT)
  end

  -- 3. paredes
  for idx = 1, N do
    px[idx], vx[idx] = parede(px[idx], vx[idx])
    py[idx], vy[idx] = parede(py[idx], vy[idx])
  end

  -- 4. colisoes: pares (i,j) com i<j, em ordem lexicografica.
  --    A ordem e parte da especificacao. Em Lua a tentacao equivalente ao
  --    `set` do Python e iterar com `pairs`, que NAO garante ordem -- daria
  --    um resultado plausivel e nao-deterministico. Por isso os dois lacos
  --    sao numericos.
  local raio2 = mul(2 * UM, 2 * UM)
  for i = 0, N - 1 do
    for j = i + 1, N - 1 do
      local a, b = i + 1, j + 1
      local dx = px[a] - px[b]
      local dy = py[a] - py[b]
      if mul(dx, dx) + mul(dy, dy) < raio2 then
        vx[a], vx[b] = vx[b], vx[a]
        vy[a], vy[b] = vy[b], vy[a]
      end
    end
  end
end

-- O modo --tipos: a guarda tem de DISPARAR, senao ela nao esta medindo nada.
local function demo_tipos()
  io.write("a guarda de tipo, demonstrada\n\n")
  io.write(string.format("  string.format('%%d', 3.0)  = %s",
    string.format("%d", 3.0)))
  io.write("   <- um float IMPRIME como inteiro\n")
  io.write(string.format("  math.type(3.0)            = %s   <- mas o tipo diz a verdade\n",
    tostring(math.type(3.0))))
  io.write(string.format("  math.type(7 // 2)         = %s\n", tostring(math.type(7 // 2))))
  io.write(string.format("  math.type(7 / 2)          = %s    <- a barra trocada\n",
    tostring(math.type(7 / 2))))
  io.write("\n  e agora tdiv com um float, que TEM de abortar:\n\n")
  io.flush()
  tdiv(7 / 2, 2)
  io.write("  FALHA: a guarda nao disparou\n")
  os.exit(1)
end

local function main(arg)
  local completo = false
  local alvo = -1
  for k = 1, #arg do
    if arg[k] == "--completo" then completo = true end
    if arg[k] == "--tipos" then demo_tipos() end
    if arg[k] == "--tick" then
      alvo = math.tointeger(tonumber(arg[k + 1]))
      completo = true
    end
  end

  local px, py, vx, vy = inicia()
  local saida = {}
  for t = 0, TICKS do
    if t > 0 then tick(px, py, vx, vy) end
    local imprime
    if alvo >= 0 then imprime = (t == alvo)
    else imprime = (t == 0 or t % AMOSTRA == 0) end
    if imprime then
      if completo then
        for i = 0, N - 1 do
          local idx = i + 1
          saida[#saida + 1] = string.format("%d|%d|%d|%d|%d|%d",
            t, i, inteiro(px[idx], "px"), inteiro(py[idx], "py"),
            inteiro(vx[idx], "vx"), inteiro(vy[idx], "vy"))
        end
      else
        local sx, sy, svx, svy = 0, 0, 0, 0
        for idx = 1, N do
          sx = sx + px[idx]; sy = sy + py[idx]
          svx = svx + vx[idx]; svy = svy + vy[idx]
        end
        saida[#saida + 1] = string.format("%d|%d|%d|%d|%d",
          t, inteiro(sx, "soma px"), inteiro(sy, "soma py"),
          inteiro(svx, "soma vx"), inteiro(svy, "soma vy"))
      end
    end
  end
  io.write(table.concat(saida, "\n"), "\n")
  return 0
end

os.exit(main(arg))
