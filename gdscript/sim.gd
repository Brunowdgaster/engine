extends SceneTree

# sim.gd -- o mesmo nucleo do DETERMINISMO.md, em GDScript.
#
#     GD_SAIDA=/caminho/saida.txt godot3 --no-window --path gdscript -s sim.gd
#
# ## O papel de GDScript no plano
#
# E o prototipo rapido no Godot, o outro lado da comparacao que o projeto
# promete: motor proprio contra engine pronta. A comparacao so vale sobre algo
# medivel, e o que se mede num motor e DETERMINISMO -- por isso o que o Godot
# executa aqui e exatamente a mesma simulacao que o C++, e a pergunta e se as
# duas chegam ao mesmo estado byte a byte.
#
# ## Tres coisas que a sonda ensinou antes de eu escrever isto
#
# 1. O ponto de entrada de um script `-s` e `_initialize()`. Um `main()` nunca
#    e chamado: o SceneTree entra no loop e roda PARA SEMPRE. A primeira
#    tentativa travou 10 minutos por causa disso.
#
# 2. A divisao de inteiros do GDScript TRUNCA em direcao a zero, igual ao C++:
#    `-7 / 2 == -3`. Isso e o que torna a especificacao implementavel nas duas
#    sem regra de conversao -- e e medido, nao suposto.
#
# 3. `-3 >> 1 == -2`, ou seja, deslocamento e PISO. Por isso o spec manda
#    dividir e nunca deslocar: as duas linguagens truncam igual na divisao e
#    as duas pisam igual no deslocamento, e so a divisao e o que o documento
#    descreve.
#
# ## Por que a saida vai para ARQUIVO e nao para a tela
#
# O engine escreve em stdout antes do script rodar: a versao, um aviso de
# root, a linha do renderizador OpenGL. Comparar stdout com o do C++ exigiria
# filtrar esse banner, e um filtro e mais uma coisa que pode estar errada
# calada. Escrever num arquivo elimina o problema em vez de contorna-lo.

const UM          = 65536
const DT          = 1092
const G           = -9 * 65536
const MUNDO       = 64 * 65536
const RESTITUICAO = 58982
const N           = 12
const TICKS       = 600
const AMOSTRA     = 60

var px = []
var py = []
var vx = []
var vy = []


# (a*b)/UM, truncado em direcao a zero -- divisao, NUNCA `>> 16`.
static func mul(a, b):
    return (a * b) / UM


func inicia():
    px.resize(N); py.resize(N); vx.resize(N); vy.resize(N)
    for i in range(N):
        px[i] = (i * 37 + 11) * UM / 16
        py[i] = (i * 53 + 7) * UM / 16
        vx[i] = ((i * 29) % 13 - 6) * UM / 8
        vy[i] = ((i * 41) % 11 - 5) * UM / 8


func tick():
    # 1. gravidade
    var g = mul(G, DT)
    for i in range(N):
        vy[i] += g

    # 2. integracao, com o vy JA atualizado pelo passo 1 (Euler
    #    semi-implicito). Ler o vy antigo daria uma simulacao plausivel e
    #    diferente, e nenhum teste de "parece um jogo" pegaria isso.
    for i in range(N):
        px[i] += mul(vx[i], DT)
        py[i] += mul(vy[i], DT)

    # 3. paredes
    for i in range(N):
        if px[i] < 0:
            px[i] = -px[i]
            vx[i] = mul(-vx[i], RESTITUICAO)
        elif px[i] > MUNDO:
            px[i] = 2 * MUNDO - px[i]
            vx[i] = mul(-vx[i], RESTITUICAO)
        if py[i] < 0:
            py[i] = -py[i]
            vy[i] = mul(-vy[i], RESTITUICAO)
        elif py[i] > MUNDO:
            py[i] = 2 * MUNDO - py[i]
            vy[i] = mul(-vy[i], RESTITUICAO)

    # 4. colisoes: pares (i,j) com i<j, em ordem lexicografica.
    #
    #    A ORDEM E PARTE DA ESPECIFICACAO. Trocar isto por iterar sobre um
    #    Dictionary e o jeito classico de perder determinismo sem escrever
    #    nenhum bug aparente: o resultado continua plausivel.
    var raio2 = mul(2 * UM, 2 * UM)
    for i in range(N):
        for j in range(i + 1, N):
            var dx = px[i] - px[j]
            var dy = py[i] - py[j]
            if mul(dx, dx) + mul(dy, dy) < raio2:
                var t = vx[i]; vx[i] = vx[j]; vx[j] = t
                t = vy[i]; vy[i] = vy[j]; vy[j] = t


func _initialize():
    var destino = OS.get_environment("GD_SAIDA")
    if destino == "":
        printerr("defina GD_SAIDA com o caminho do arquivo de saida")
        quit(2)
        return

    var completo = OS.get_environment("GD_COMPLETO") != ""
    var alvo = -1
    var pedido = OS.get_environment("GD_TICK")
    if pedido != "":
        alvo = int(pedido)
        completo = true

    inicia()

    var linhas = []
    for t in range(TICKS + 1):
        if t > 0:
            tick()
        var imprime
        if alvo >= 0:
            imprime = (t == alvo)
        else:
            imprime = (t == 0 or t % AMOSTRA == 0)
        if imprime:
            if completo:
                for i in range(N):
                    linhas.append("%d|%d|%d|%d|%d|%d" % [t, i, px[i], py[i], vx[i], vy[i]])
            else:
                var spx = 0; var spy = 0; var svx = 0; var svy = 0
                for i in range(N):
                    spx += px[i]; spy += py[i]
                    svx += vx[i]; svy += vy[i]
                linhas.append("%d|%d|%d|%d|%d" % [t, spx, spy, svx, svy])

    var f = File.new()
    if f.open(destino, File.WRITE) != OK:
        printerr("nao consegui escrever em ", destino)
        quit(1)
        return
    f.store_string(PoolStringArray(linhas).join("\n") + "\n")
    f.close()
    quit()
