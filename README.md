# ARA 387 — Fluxos em redes em PowerShell

![logo](assets/logo.svg)

**O gargalo manda no prédio**

![demo](assets/demo.gif)

Uma planta hidráulica de prédio antigo, desenhada sobre papel
vegetal: tubulações azuis (água fria, com folga) e vermelhas
(quente, saturada), cotas em unidades de vazão, quadro de válvulas e
carimbo no canto. Por trás do desenho, o núcleo completo é
**PowerShell 7** — Ford-Fulkerson, Edmonds-Karp, corte mínimo,
fluxo de custo mínimo e emparelhamento bipartido, sem módulo externo
nenhum.

![print](assets/print.png)

![gráfico](assets/grafico.svg)

## Perguntas e respostas

| Pergunta | Resposta |
|---|---|
| Fluxo máximo na rede clássica do CLRS (s→t)? | **23** — a fonte despejaria 29, o gargalo segura |
| Em quantos aumentos o Edmonds-Karp chega lá? | **3** (gargalos 12, 4 e 7) |
| E o Ford-Fulkerson por DFS? | **4** aumentos (4, 8, 7, 4); o último desfaz fluxo por aresta reversa |
| Quais tubulações saturam? | v1→v3 (12/12), v4→v3 (7/7) e v4→t (4/4) |
| Corte mínimo? | S = {s, v1, v2, v4}, T = {v3, t}, capacidade 12 + 7 + 4 = **23** |
| Por que fluxo máximo = corte mínimo? | Nenhum fluxo passa de um corte, e este fluxo encosta neste corte: os dois são ótimos |
| Custo mínimo para enviar 10 unidades na rede de custos? | **38** (6 a 3 por s-a-t, 4 a 5 por s-b-t; médio 3,8) |
| E o custo marginal? | 3 por unidade até F=6; **5** da 7ª em diante — o marginal nunca cai |
| Custo de F=7? De F=12 (máximo)? | **23**; **48** |
| Emparelhamento máximo de 5 equipes em 4 frentes? | **4 pares** (Ana→T1, Clara→T2, Davi→T3, Elisa→T4); Bruno fica sem frente |
| Por que não há 5 pares? | As 5 equipes só alcançam 4 frentes — condição de Hall |

## Como rodar

Requer o PowerShell 7.4.6 (tarball oficial `powershell-7.4.6-linux-x64`
das releases do GitHub). O lançador procura, nesta ordem:
`$PWSH_BIN`, `~/powershell-ara387/pwsh`, `./powershell/pwsh` e `pwsh`
no PATH.

```sh
mkdir -p ~/powershell-ara387
curl -sL https://github.com/PowerShell/PowerShell/releases/download/v7.4.6/powershell-7.4.6-linux-x64.tar.gz \
  | tar xz -C ~/powershell-ara387
chmod +x ~/powershell-ara387/pwsh bin/ara387

./bin/ara387 --version
./bin/ara387 demo
./bin/ara387 custo 7
make test
make serve   # http://127.0.0.1:3870
```

Saída real de `./bin/ara387 fluxo` (trecho):

```text
PRANCHA 1 - Fluxo maximo na rede do CLRS (s -> t)
Capacidades: s->v1 16, s->v2 13, v1->v3 12, v2->v1 4, v2->v4 14,
             v3->v2 9, v3->t 20, v4->v3 7, v4->t 4
Edmonds-Karp (BFS, caminho aumentante mais curto):
  aumento 1: s -> v1 -> v3 -> t  gargalo 12
  aumento 2: s -> v2 -> v4 -> t  gargalo 4
  aumento 3: s -> v2 -> v4 -> v3 -> t  gargalo 7
Fluxo maximo: 23 em 3 aumentos
```

Saída real de `./bin/ara387 corte` (trecho):

```text
  S (alcancavel de s) = {s, v1, v2, v4}
  T (o resto)         = {v3, t}
Tubulacoes que cruzam de S para T (todas saturadas):
  v1 -> v3: 12/12 (capacidade 12)
  v4 -> v3: 7/7 (capacidade 7)
  v4 -> t: 4/4 (capacidade 4)
Capacidade do corte: 12 + 7 + 4 = 23
```

## Comandos

| Comando | O que faz |
|---|---|
| `--version` | `ARA 387 1.0.0` |
| `demo` | demonstração determinística completa (78 linhas, 4 pranchas) |
| `fluxo` | fluxo máximo na rede do CLRS: Edmonds-Karp e Ford-Fulkerson |
| `corte` | corte mínimo pela rede residual e a dualidade |
| `custo [F]` | fluxo de custo mínimo com F unidades (0 a 12, padrão 10) |
| `bipartido` | emparelhamento bipartido reduzido a fluxo |
| `grafico` | SVG da planta com fluxo/capacidade e a linha do corte (stdout) |
| `pagina` | página HTML da planta hidráulica (stdout) |
| `api <rota> [F]` | JSON: `resumo`, `fluxo`, `corte`, `custo`, `bipartido` |
| `testes` | 135 verificações internas em PowerShell |
| `ajuda` | ajuda |

## Web e API

`make serve` sobe um despachante Python mínimo em **127.0.0.1:3870**
(o núcleo é todo PowerShell; o despachante só repassa rotas — um
`HttpListener` em PowerShell também serviria, mas manteria o pwsh
residente só para HTTP). A página é a planta: papel vegetal,
quadriculado, quadro de válvulas e carimbo.

- `GET /` — página da planta
- `GET /api/resumo`, `/api/fluxo`, `/api/corte`, `/api/bipartido` — JSON
- `GET /api/custo?f=10` — JSON (`f` de 0 a 12; fora disso, 400)
- rota desconhecida: 404; método diferente de GET: 405

Exemplo real de `GET /api/custo?f=10`:

```json
{"f":10,"enviado":10,"custo_total":38,"custo_medio":3.8,"rodadas":[{"caminho":"s -> a -> t","quantidade":6,"custo_unitario":3},{"caminho":"s -> b -> t","quantidade":4,"custo_unitario":5}]}
```

## A matemática, prancha a prancha

**Prancha 1 — fluxo máximo.** Cada tubulação tem capacidade; o fluxo
respeita a capacidade em cada cano e conserva vazão em cada registro
intermediário (entra = sai). Ford-Fulkerson empurra fluxo por
caminhos aumentantes na **rede residual**, onde toda aresta ganha uma
reversa que permite desfazer decisões anteriores — é o que o 4º
aumento do DFS faz ao passar por v2→v3, cancelando parte do desvio
v3→v2 do 1º aumento. O Edmonds-Karp escolhe sempre o caminho
aumentante **mais curto** (BFS), o que garante O(V·E²) aumentos
independentemente das capacidades; aqui, 3 aumentos contra 4.

**Prancha 2 — corte mínimo.** Quando não há caminho aumentante, o
conjunto S alcançável a partir de s na rede residual define um corte
s–t cujas arestas estão todas saturadas. A capacidade desse corte
(12 + 7 + 4 = 23) iguala o valor do fluxo, e como nenhum fluxo pode
exceder corte algum, os dois são ótimos: é o teorema
fluxo-máximo/corte-mínimo. Na prática da obra: trocar qualquer cano
fora do corte não aumenta a vazão; para passar de 23, só alargando
v1→v3, v4→v3 ou v4→t.

**Prancha 3 — custo mínimo.** Com custo por unidade em cada cano,
empurrar sempre pelo caminho aumentante **mais barato** mantém a
otimalidade a cada valor intermediário. As reversas têm custo
negativo (desfazer devolve o dinheiro), então cada rodada roda
Bellman-Ford em vez de Dijkstra puro. Na rede do exemplo, as 6
primeiras unidades vão por s-a-t a 3 cada; saturados s→a e a→t, o
marginal sobe para 5 (s-b-t) e nunca mais desce: F=10 custa 38,
F=12 custa 48.

**Prancha 4 — emparelhamento bipartido.** Cinco equipes, quatro
frentes de obra: fonte→equipe, equipe→frente que ela sabe executar e
frente→sumidouro, tudo com capacidade 1. Capacidades inteiras geram
fluxo inteiro, e fluxo inteiro nessa rede é exatamente um
emparelhamento. O máximo é 4 porque as 5 equipes só alcançam 4
frentes (Hall) — alguém fica de fora em qualquer alocação.

## Testes

```sh
make test
```

135 verificações internas em PowerShell — âncoras conferidas
independentemente (CLRS 23/23, custo F=0..12, emparelhamento 4),
conservação e capacidades, corte mínimo por enumeração exaustiva dos
16 cortes s–t da rede do CLRS, e 12 redes pseudoaleatórias
determinísticas (LCG) onde Edmonds-Karp, Ford-Fulkerson e o corte
precisam concordar — mais testes de integração em shell, incluindo o
`grafico.svg` byte-idêntico ao gerado pelo núcleo.

## Estrutura

```text
bin/ara387            lançador (localiza o pwsh)
src/ara387.ps1        núcleo completo em PowerShell
src/web.py            despachante web mínimo (127.0.0.1:3870)
tests/testes.sh       integração
tools/make_gifs.py    gera demo.gif e print.png da demo real
assets/               logo.svg, grafico.svg, demo.gif, print.png
```

## Ressalvas honestas

- As redes são didáticas e fixas (a do CLRS, a de custos e a
  bipartida); o parâmetro livre é só o F do custo mínimo. Os
  algoritmos, porém, são gerais — os testes rodam em redes
  pseudoaleatórias de 10 nós.
- O Ford-Fulkerson por DFS depende da ordem de inserção das arestas;
  com capacidades irracionais ele pode nem terminar — é exatamente o
  problema que o Edmonds-Karp resolve escolhendo o caminho mais curto.
- No custo mínimo, Bellman-Ford a cada rodada é O(F·V·E) no pior
  caso; implementações sérias usam potenciais (Johnson) + Dijkstra.
  Aqui a clareza venceu: as reversas de custo negativo ficam visíveis.
- Cada invocação sobe o pwsh do zero (~1 s de CPU); a página e a API
  pagam esse custo por requisição. O lançador garante um `TMPDIR`
  próprio porque o pwsh cria arquivos temporários na largada e morre
  se o `/tmp` estiver cheio.
- A saída do núcleo é ASCII sem acentos, como a letra de uma planta
  antiga; o README e a página usam português completo.

## Licença

MIT © 2026 allyxzs. Veja [LICENSE](LICENSE).
