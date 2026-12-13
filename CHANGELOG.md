# Changelog

## 1.0.0 — 2026-12-13

- Primeira versão do ARA 387, agente de fluxos em redes em PowerShell.
- Fluxo máximo na rede clássica do CLRS por Edmonds-Karp (3 aumentos)
  e Ford-Fulkerson com DFS (4 aumentos, um desfazendo fluxo por
  aresta reversa): 23 nos dois.
- Corte mínimo pela rede residual, S = {s, v1, v2, v4}, capacidade
  12 + 7 + 4 = 23, com a dualidade fluxo-máximo/corte-mínimo.
- Fluxo de custo mínimo por caminhos aumentantes mais baratos
  (Bellman-Ford por rodada): F=10 custa 38, marginal de 3 para 5.
- Emparelhamento bipartido via fluxo com capacidades unitárias:
  4 pares de 5 equipes, com a obstrução de Hall.
- CLI, página em estilo de planta hidráulica sobre papel vegetal e
  API JSON em 127.0.0.1:3870.
- 135 verificações internas em PowerShell e testes de integração.
