// Sim.cs -- a QUINTA implementacao da mesma simulacao, escrita do
// DETERMINISMO.md.
//
//     dotnet build csharp -c Release
//     dotnet csharp/bin/Release/net10.0/sim.dll              as 11 linhas
//     dotnet csharp/bin/Release/net10.0/sim.dll --completo   por entidade
//     dotnet csharp/bin/Release/net10.0/sim.dll --tick N     um tick
//     dotnet csharp/bin/Release/net10.0/sim.dll --estouro    a prova abaixo
//
// ## O que o C# NAO traz, dito primeiro
//
// A referencia em Python existe porque o `//` do Python e PISO: a divisao
// truncada tem de ser ESCRITA, e por isso ela e uma terceira OPINIAO e nao um
// terceiro sotaque. O mesmo vale para o Lua, cujo `//` tambem e piso.
//
// O C# nao tem esse merito. Medido:
//
//     -7 / 2  ==  -3     truncamento em direcao a zero
//     -7 % 2  ==  -1     resto com o sinal do dividendo
//
// que e exatamente o que C++ e GDScript fazem. Entao `Tdiv` aqui e `a / b` e
// mais nada, e este arquivo CONCORDA COM O C++ POR CONSTRUCAO na parte que
// mais interessaria confirmar.
//
// Registrar isso e o mesmo movimento do porte em Vala do p01-metal-vm, que
// acerta os casos de sinal porque compila para C: quando a concordancia vem
// de graca, ela nao e evidencia.
//
// ## O que ele traz, e que nenhuma das outras quatro pode trazer
//
// Esta simulacao e inteira de ponta a ponta -- 600 ticks, 12 entidades,
// multiplicacoes de ponto fixo com `UM = 65536`. A pergunta que nenhuma das
// outras implementacoes responde e:
//
//     e se uma dessas multiplicacoes ESTOURAR?
//
// As quatro respostas possiveis ao estouro de inteiro, e o que cada
// implementacao deste projeto faz:
//
//     C++        da a volta       (comportamento indefinido em `signed`,
//                                  na pratica wraparound com -O2)
//     Lua 5.4    da a volta       (medido: maxinteger // 2 * 4 == -4)
//     GDScript   da a volta
//     Python     NUNCA estoura    (inteiro de precisao arbitraria)
//     C# checked LEVANTA          <- esta
//
// Nenhuma das outras quatro pode DETECTAR o estouro de dentro:
//
//   * as tres que dao a volta produzem um numero errado e seguem;
//   * o Python nao estoura, entao ele tambem nao avisa -- ele divergiria
//     SILENCIOSAMENTE das outras tres no tick seguinte, e o `cmp` acusaria
//     uma divergencia sem dizer a causa.
//
// Com `<CheckForOverflowUnderflow>true</CheckForOverflowUnderflow>` no
// csproj, toda a aritmetica deste arquivo e `checked`. Entao este arquivo
// bater byte a byte com o C++ nos 600 ticks e uma afirmacao MAIS FORTE que a
// das outras: alem de "o mesmo resultado", ele estabelece "e nenhuma das
// multiplicacoes estourou no caminho".
//
// O modo `--estouro` prova que a verificacao esta ligada de verdade, em vez
// de confiar numa linha do csproj.
//
// ## O que NAO esta aqui
//
// A camada de gameplay que o plano descreve (embedding de .NET no motor, ou
// porte Unity). Isto e a simulacao, nao o jogo, e o roadmap do P07 continua
// marcando a camada de gameplay como nao cumprida.

using System;
using System.Text;

internal static class Sim
{
    private const long UM = 65536;
    private const long DT = 1092;
    private const long G = -9 * UM;
    private const long MUNDO = 64 * UM;
    private const long RESTITUICAO = 58982;
    private const int N = 12;
    private const int TICKS = 600;
    private const int AMOSTRA = 60;

    // Divisao inteira truncada em direcao a zero.
    //
    // Em Python e em Lua isto precisa de cinco linhas, porque `//` e piso.
    // Em C# e uma barra -- e e justamente por isso que a concordancia com o
    // C++ nesta operacao nao prova nada sobre o spec.
    private static long Tdiv(long a, long b) => a / b;

    private static long Mul(long a, long b) => Tdiv(a * b, UM);

    private static void Inicia(long[] px, long[] py, long[] vx, long[] vy)
    {
        for (int i = 0; i < N; i++)
        {
            px[i] = Tdiv((i * 37 + 11) * UM, 16);
            py[i] = Tdiv((i * 53 + 7) * UM, 16);
            vx[i] = Tdiv(((i * 29) % 13 - 6) * UM, 8);
            vy[i] = Tdiv(((i * 41) % 11 - 5) * UM, 8);
        }
    }

    private static (long, long) Parede(long p, long v)
    {
        if (p < 0) return (-p, Mul(-v, RESTITUICAO));
        if (p > MUNDO) return (2 * MUNDO - p, Mul(-v, RESTITUICAO));
        return (p, v);
    }

    private static void Tick(long[] px, long[] py, long[] vx, long[] vy)
    {
        // 1. gravidade
        long g = Mul(G, DT);
        for (int i = 0; i < N; i++) vy[i] += g;

        // 2. integracao, com o vy JA atualizado pelo passo 1
        for (int i = 0; i < N; i++)
        {
            px[i] += Mul(vx[i], DT);
            py[i] += Mul(vy[i], DT);
        }

        // 3. paredes
        for (int i = 0; i < N; i++)
        {
            (px[i], vx[i]) = Parede(px[i], vx[i]);
            (py[i], vy[i]) = Parede(py[i], vy[i]);
        }

        // 4. colisoes: pares (i,j) com i<j, em ordem lexicografica. A ordem e
        //    parte da especificacao -- a tentacao em C# seria um
        //    `HashSet<(int,int)>` ou um LINQ sobre pares, e nenhum dos dois
        //    promete ordem.
        long raio2 = Mul(2 * UM, 2 * UM);
        for (int i = 0; i < N; i++)
        {
            for (int j = i + 1; j < N; j++)
            {
                long dx = px[i] - px[j];
                long dy = py[i] - py[j];
                if (Mul(dx, dx) + Mul(dy, dy) < raio2)
                {
                    (vx[i], vx[j]) = (vx[j], vx[i]);
                    (vy[i], vy[j]) = (vy[j], vy[i]);
                }
            }
        }
    }

    // A prova de que `checked` esta ligado. Se o csproj perder a propriedade,
    // esta funcao devolve um numero em vez de levantar, e o teste acusa.
    private static int Estouro()
    {
        Console.Out.Write("a verificacao de estouro, demonstrada\n\n");
        Console.Out.Write("  as outras quatro implementacoes deste projeto:\n");
        Console.Out.Write("    C++, Lua, GDScript  dao a volta, em silencio\n");
        Console.Out.Write("    Python              nunca estoura, e nunca avisa\n\n");
        Console.Out.Write("  e esta, com CheckForOverflowUnderflow:\n\n");
        try
        {
            long a = long.MaxValue / 2;
            long r = Mul(a, 4 * UM);
            Console.Out.Write($"  FALHA: nao levantou, devolveu {r}\n");
            Console.Out.Write("         o csproj perdeu CheckForOverflowUnderflow\n");
            return 1;
        }
        catch (OverflowException e)
        {
            Console.Out.Write($"    OverflowException: {e.Message}\n\n");
            Console.Out.Write("  Entao bater byte a byte com o C++ nos 600 ticks diz\n");
            Console.Out.Write("  mais que 'o mesmo resultado': diz que nenhuma das\n");
            Console.Out.Write("  multiplicacoes estourou no caminho.\n");
            return 0;
        }
    }

    public static int Main(string[] args)
    {
        bool completo = false;
        int alvo = -1;
        for (int k = 0; k < args.Length; k++)
        {
            if (args[k] == "--completo") completo = true;
            if (args[k] == "--estouro") return Estouro();
            if (args[k] == "--tick" && k + 1 < args.Length)
            {
                alvo = int.Parse(args[k + 1]);
                completo = true;
            }
        }

        var px = new long[N];
        var py = new long[N];
        var vx = new long[N];
        var vy = new long[N];
        Inicia(px, py, vx, vy);

        var sb = new StringBuilder();
        for (int t = 0; t <= TICKS; t++)
        {
            if (t > 0) Tick(px, py, vx, vy);
            bool imprime = alvo >= 0 ? t == alvo : (t == 0 || t % AMOSTRA == 0);
            if (!imprime) continue;

            if (completo)
            {
                for (int i = 0; i < N; i++)
                {
                    sb.Append($"{t}|{i}|{px[i]}|{py[i]}|{vx[i]}|{vy[i]}\n");
                }
            }
            else
            {
                long sx = 0, sy = 0, svx = 0, svy = 0;
                for (int i = 0; i < N; i++)
                {
                    sx += px[i]; sy += py[i]; svx += vx[i]; svy += vy[i];
                }
                sb.Append($"{t}|{sx}|{sy}|{svx}|{svy}\n");
            }
        }

        // `Console.Out.Write` com "\n" explicito, e nao WriteLine: o
        // Environment.NewLine no Windows e CRLF, e a comparacao e byte a
        // byte contra a saida do C++.
        Console.Out.Write(sb.ToString());
        return 0;
    }
}
