# ARA 387 - Fluxos em redes em PowerShell
# O gargalo manda no predio.
#
# Nucleo completo em PowerShell 7: Ford-Fulkerson (DFS), Edmonds-Karp
# (BFS), corte minimo pela rede residual, fluxo de custo minimo por
# caminhos aumentantes mais baratos (Bellman-Ford a cada rodada, pois
# as arestas reversas tem custo negativo) e emparelhamento bipartido
# reduzido a fluxo maximo. Sem modulos externos, sem rede, sem relogio:
# a demo e deterministica byte a byte.
#
# Convencoes de saida: numeros com ponto decimal (cultura invariante),
# texto em pt-BR. O lancador bin/ara387 localiza o pwsh.

$ErrorActionPreference = 'Stop'
[System.Threading.Thread]::CurrentThread.CurrentCulture =
    [System.Globalization.CultureInfo]::InvariantCulture
[System.Threading.Thread]::CurrentThread.CurrentUICulture =
    [System.Globalization.CultureInfo]::InvariantCulture
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }

$script:Versao = 'ARA 387 1.0.0'

# ---------------------------------------------------------------------
# Formatacao deterministica
# ---------------------------------------------------------------------

function Fmt([double]$x, [int]$casas = 6) {
    $padrao = '0.' + ('0' * $casas)
    return $x.ToString($padrao, [System.Globalization.CultureInfo]::InvariantCulture)
}

function FmtNum([double]$x) {
    # JSON: inteiro sem casas, fracionario sem zeros a direita.
    if ($x -eq [Math]::Floor($x)) {
        return ([long]$x).ToString([System.Globalization.CultureInfo]::InvariantCulture)
    }
    return $x.ToString('0.######', [System.Globalization.CultureInfo]::InvariantCulture)
}

# ---------------------------------------------------------------------
# Rede de fluxo: lista de adjacencia com arestas reversas explicitas.
# Cada aresta original ganha uma reversa de capacidade 0 e custo
# negado; o fluxo da reversa e sempre o negativo do fluxo da original,
# logo o residual da reversa e exatamente o fluxo que pode ser desfeito.
# ---------------------------------------------------------------------

function New-Rede([string[]]$Nomes) {
    $adj = @()
    foreach ($nome in $Nomes) {
        $adj += , ([System.Collections.ArrayList]::new())
    }
    return [pscustomobject]@{
        Nomes   = $Nomes
        Arestas = [System.Collections.ArrayList]::new()
        Adj     = $adj
    }
}

function Add-Aresta($Rede, [int]$De, [int]$Para, [long]$Cap, [long]$Custo = 0) {
    $i = $Rede.Arestas.Count
    $ida = [pscustomobject]@{
        De = $De; Para = $Para; Cap = $Cap; Fluxo = [long]0
        Custo = $Custo; Rev = $i + 1; Original = $true
    }
    $volta = [pscustomobject]@{
        De = $Para; Para = $De; Cap = [long]0; Fluxo = [long]0
        Custo = -$Custo; Rev = $i; Original = $false
    }
    [void]$Rede.Arestas.Add($ida)
    [void]$Rede.Arestas.Add($volta)
    [void]$Rede.Adj[$De].Add($i)
    [void]$Rede.Adj[$Para].Add($i + 1)
}

function Get-Residual($Aresta) {
    return $Aresta.Cap - $Aresta.Fluxo
}

function Invoke-Aumento($Rede, [int[]]$CaminhoArestas, [long]$Quantidade) {
    foreach ($i in $CaminhoArestas) {
        $e = $Rede.Arestas[$i]
        $e.Fluxo += $Quantidade
        $Rede.Arestas[$e.Rev].Fluxo -= $Quantidade
    }
}

function Get-CaminhoNomes($Rede, [int[]]$CaminhoArestas, [int]$Fonte) {
    $nomes = @($Rede.Nomes[$Fonte])
    foreach ($i in $CaminhoArestas) {
        $nomes += $Rede.Nomes[$Rede.Arestas[$i].Para]
    }
    return ($nomes -join ' -> ')
}

function Get-Gargalo($Rede, [int[]]$CaminhoArestas) {
    $g = [long]::MaxValue
    foreach ($i in $CaminhoArestas) {
        $r = Get-Residual $Rede.Arestas[$i]
        if ($r -lt $g) { $g = $r }
    }
    return $g
}

function Get-ValorFluxo($Rede, [int]$Fonte) {
    # Valor = fluxo liquido que sai da fonte (arestas originais).
    $valor = [long]0
    foreach ($e in $Rede.Arestas) {
        if (-not $e.Original) { continue }
        if ($e.De -eq $Fonte) { $valor += $e.Fluxo }
        if ($e.Para -eq $Fonte) { $valor -= $e.Fluxo }
    }
    return $valor
}

function Test-Capacidades($Rede) {
    foreach ($e in $Rede.Arestas) {
        if ($e.Original -and ($e.Fluxo -lt 0 -or $e.Fluxo -gt $e.Cap)) {
            return $false
        }
    }
    return $true
}

function Test-Conservacao($Rede, [int]$Fonte, [int]$Sumidouro) {
    $n = $Rede.Nomes.Count
    $saldo = New-Object 'long[]' $n
    foreach ($e in $Rede.Arestas) {
        if (-not $e.Original) { continue }
        $saldo[$e.De] -= $e.Fluxo
        $saldo[$e.Para] += $e.Fluxo
    }
    for ($v = 0; $v -lt $n; $v++) {
        if ($v -ne $Fonte -and $v -ne $Sumidouro -and $saldo[$v] -ne 0) {
            return $false
        }
    }
    return ($saldo[$Sumidouro] -eq -$saldo[$Fonte])
}

# ---------------------------------------------------------------------
# Edmonds-Karp: Ford-Fulkerson com caminho aumentante mais curto (BFS
# na rede residual). Complexidade O(V E^2), independente das capacidades.
# ---------------------------------------------------------------------

function Invoke-EdmondsKarp($Rede, [int]$Fonte, [int]$Sumidouro) {
    $n = $Rede.Nomes.Count
    $aumentos = [System.Collections.ArrayList]::new()
    while ($true) {
        $paiAresta = New-Object 'int[]' $n
        $visto = New-Object 'bool[]' $n
        for ($i = 0; $i -lt $n; $i++) { $paiAresta[$i] = -1 }
        $fila = [System.Collections.Queue]::new()
        $visto[$Fonte] = $true
        $fila.Enqueue($Fonte)
        while ($fila.Count -gt 0 -and -not $visto[$Sumidouro]) {
            $u = [int]$fila.Dequeue()
            foreach ($i in $Rede.Adj[$u]) {
                $e = $Rede.Arestas[$i]
                if (-not $visto[$e.Para] -and (Get-Residual $e) -gt 0) {
                    $visto[$e.Para] = $true
                    $paiAresta[$e.Para] = $i
                    $fila.Enqueue($e.Para)
                }
            }
        }
        if (-not $visto[$Sumidouro]) { break }
        $caminho = [System.Collections.ArrayList]::new()
        $v = $Sumidouro
        while ($v -ne $Fonte) {
            $i = $paiAresta[$v]
            [void]$caminho.Insert(0, $i)
            $v = $Rede.Arestas[$i].De
        }
        $arestas = [int[]]$caminho.ToArray([int])
        $gargalo = Get-Gargalo $Rede $arestas
        Invoke-Aumento $Rede $arestas $gargalo
        [void]$aumentos.Add([pscustomobject]@{
            Caminho = Get-CaminhoNomes $Rede $arestas $Fonte
            Gargalo = $gargalo
        })
    }
    return [pscustomobject]@{
        Valor    = Get-ValorFluxo $Rede $Fonte
        Aumentos = $aumentos
    }
}

# ---------------------------------------------------------------------
# Ford-Fulkerson classico: caminho aumentante qualquer, aqui por DFS
# na ordem de insercao das arestas. Na rede do CLRS ele faz 4 aumentos
# (um deles desfaz fluxo por aresta reversa), contra 3 do Edmonds-Karp.
# ---------------------------------------------------------------------

function Find-CaminhoDFS($Rede, [int]$U, [int]$Sumidouro, $Visitado, $Caminho) {
    if ($U -eq $Sumidouro) { return $true }
    $Visitado[$U] = $true
    foreach ($i in $Rede.Adj[$U]) {
        $e = $Rede.Arestas[$i]
        if (-not $Visitado[$e.Para] -and (Get-Residual $e) -gt 0) {
            [void]$Caminho.Add($i)
            if (Find-CaminhoDFS $Rede $e.Para $Sumidouro $Visitado $Caminho) {
                return $true
            }
            $Caminho.RemoveAt($Caminho.Count - 1)
        }
    }
    return $false
}

function Invoke-FordFulkerson($Rede, [int]$Fonte, [int]$Sumidouro) {
    $n = $Rede.Nomes.Count
    $aumentos = [System.Collections.ArrayList]::new()
    while ($true) {
        $visitado = New-Object 'bool[]' $n
        $caminho = [System.Collections.ArrayList]::new()
        $achou = Find-CaminhoDFS $Rede $Fonte $Sumidouro $visitado $caminho
        if (-not $achou) { break }
        $arestas = [int[]]$caminho.ToArray([int])
        $gargalo = Get-Gargalo $Rede $arestas
        Invoke-Aumento $Rede $arestas $gargalo
        [void]$aumentos.Add([pscustomobject]@{
            Caminho = Get-CaminhoNomes $Rede $arestas $Fonte
            Gargalo = $gargalo
        })
    }
    return [pscustomobject]@{
        Valor    = Get-ValorFluxo $Rede $Fonte
        Aumentos = $aumentos
    }
}

# ---------------------------------------------------------------------
# Corte minimo: ao fim do fluxo maximo, S e o conjunto alcancavel a
# partir da fonte na rede residual. Toda aresta original de S para o
# complemento esta saturada, e a capacidade do corte e o valor do
# fluxo (teorema fluxo-maximo/corte-minimo).
# ---------------------------------------------------------------------

function Get-CorteMinimo($Rede, [int]$Fonte) {
    $n = $Rede.Nomes.Count
    $visto = New-Object 'bool[]' $n
    $fila = [System.Collections.Queue]::new()
    $visto[$Fonte] = $true
    $fila.Enqueue($Fonte)
    while ($fila.Count -gt 0) {
        $u = [int]$fila.Dequeue()
        foreach ($i in $Rede.Adj[$u]) {
            $e = $Rede.Arestas[$i]
            if (-not $visto[$e.Para] -and (Get-Residual $e) -gt 0) {
                $visto[$e.Para] = $true
                $fila.Enqueue($e.Para)
            }
        }
    }
    $ladoS = @()
    $ladoT = @()
    for ($v = 0; $v -lt $n; $v++) {
        if ($visto[$v]) { $ladoS += $Rede.Nomes[$v] }
        else { $ladoT += $Rede.Nomes[$v] }
    }
    $arestasCorte = [System.Collections.ArrayList]::new()
    $capacidade = [long]0
    foreach ($e in $Rede.Arestas) {
        if ($e.Original -and $visto[$e.De] -and -not $visto[$e.Para]) {
            [void]$arestasCorte.Add($e)
            $capacidade += $e.Cap
        }
    }
    return [pscustomobject]@{
        LadoS      = $ladoS
        LadoT      = $ladoT
        Arestas    = $arestasCorte
        Capacidade = $capacidade
        Visto      = $visto
    }
}

# ---------------------------------------------------------------------
# Fluxo de custo minimo: caminhos aumentantes sucessivos mais baratos.
# Cada rodada roda Bellman-Ford na rede residual (custos negativos nas
# reversas, mas sem ciclo negativo se o fluxo parcial ja e otimo para
# o seu valor). Empurrar sempre pelo caminho mais barato mantem a
# otimalidade a cada valor intermediario: o custo marginal e nao
# decrescente.
# ---------------------------------------------------------------------

function Invoke-CustoMinimo($Rede, [int]$Fonte, [int]$Sumidouro, [long]$Meta) {
    $n = $Rede.Nomes.Count
    $enviado = [long]0
    $rodadas = [System.Collections.ArrayList]::new()
    while ($enviado -lt $Meta) {
        $dist = New-Object 'long[]' $n
        $paiAresta = New-Object 'int[]' $n
        for ($i = 0; $i -lt $n; $i++) {
            $dist[$i] = [long]::MaxValue / 4
            $paiAresta[$i] = -1
        }
        $dist[$Fonte] = 0
        for ($passo = 0; $passo -lt $n; $passo++) {
            $mudou = $false
            for ($i = 0; $i -lt $Rede.Arestas.Count; $i++) {
                $e = $Rede.Arestas[$i]
                if ((Get-Residual $e) -gt 0 -and
                    $dist[$e.De] -ne ([long]::MaxValue / 4) -and
                    $dist[$e.De] + $e.Custo -lt $dist[$e.Para]) {
                    $dist[$e.Para] = $dist[$e.De] + $e.Custo
                    $paiAresta[$e.Para] = $i
                    $mudou = $true
                }
            }
            if (-not $mudou) { break }
        }
        if ($paiAresta[$Sumidouro] -eq -1) { break }
        $caminho = [System.Collections.ArrayList]::new()
        $v = $Sumidouro
        while ($v -ne $Fonte) {
            $i = $paiAresta[$v]
            [void]$caminho.Insert(0, $i)
            $v = $Rede.Arestas[$i].De
        }
        $arestas = [int[]]$caminho.ToArray([int])
        $quantidade = Get-Gargalo $Rede $arestas
        $falta = $Meta - $enviado
        if ($quantidade -gt $falta) { $quantidade = $falta }
        Invoke-Aumento $Rede $arestas $quantidade
        $enviado += $quantidade
        [void]$rodadas.Add([pscustomobject]@{
            Caminho       = Get-CaminhoNomes $Rede $arestas $Fonte
            Quantidade    = $quantidade
            CustoUnitario = $dist[$Sumidouro]
        })
    }
    $custoTotal = [long]0
    foreach ($e in $Rede.Arestas) {
        if ($e.Original) { $custoTotal += $e.Fluxo * $e.Custo }
    }
    return [pscustomobject]@{
        Enviado    = $enviado
        CustoTotal = $custoTotal
        Rodadas    = $rodadas
    }
}

# ---------------------------------------------------------------------
# As redes da planta
# ---------------------------------------------------------------------

function New-RedeCLRS {
    # Rede classica de Cormen-Leiserson-Rivest-Stein (fig. 26.1):
    # fluxo maximo 23, corte minimo {s, v1, v2, v4} | {v3, t}.
    $rede = New-Rede @('s', 'v1', 'v2', 'v3', 'v4', 't')
    Add-Aresta $rede 0 1 16
    Add-Aresta $rede 0 2 13
    Add-Aresta $rede 1 3 12
    Add-Aresta $rede 2 1 4
    Add-Aresta $rede 2 4 14
    Add-Aresta $rede 3 2 9
    Add-Aresta $rede 3 5 20
    Add-Aresta $rede 4 3 7
    Add-Aresta $rede 4 5 4
    return $rede
}

function New-RedeCusto {
    # s -> a (cap 6, custo 1), s -> b (cap 6, custo 4),
    # a -> b (cap 3, custo 1), a -> t (cap 6, custo 2),
    # b -> t (cap 6, custo 1). As 6 primeiras unidades custam 3 cada
    # (s-a-t); da 7a em diante, 5 cada (s-b-t). F=10 custa 38.
    $rede = New-Rede @('s', 'a', 'b', 't')
    Add-Aresta $rede 0 1 6 1
    Add-Aresta $rede 0 2 6 4
    Add-Aresta $rede 1 2 3 1
    Add-Aresta $rede 1 3 6 2
    Add-Aresta $rede 2 3 6 1
    return $rede
}

function New-RedeBipartida {
    # Cinco equipes, quatro frentes de obra. Fonte liga em cada equipe
    # (cap 1), equipe liga nas frentes que sabe fazer (cap 1), frente
    # liga no sumidouro (cap 1). Fluxo maximo = emparelhamento maximo.
    $rede = New-Rede @('s', 'Ana', 'Bruno', 'Clara', 'Davi', 'Elisa',
                       'T1', 'T2', 'T3', 'T4', 't')
    for ($i = 1; $i -le 5; $i++) { Add-Aresta $rede 0 $i 1 }
    $preferencias = @(
        @(6, 7),      # Ana:   T1, T2
        @(6),         # Bruno: T1
        @(7, 8),      # Clara: T2, T3
        @(8, 9),      # Davi:  T3, T4
        @(9)          # Elisa: T4
    )
    for ($i = 0; $i -lt 5; $i++) {
        foreach ($tarefa in $preferencias[$i]) {
            Add-Aresta $rede ($i + 1) $tarefa 1
        }
    }
    for ($j = 6; $j -le 9; $j++) { Add-Aresta $rede $j 10 1 }
    return $rede
}

function Get-Emparelhamento($Rede) {
    $pares = [System.Collections.ArrayList]::new()
    $comPar = @{}
    foreach ($e in $Rede.Arestas) {
        if ($e.Original -and $e.De -ge 1 -and $e.De -le 5 -and
            $e.Para -ge 6 -and $e.Para -le 9 -and $e.Fluxo -eq 1) {
            [void]$pares.Add([pscustomobject]@{
                Equipe = $Rede.Nomes[$e.De]
                Frente = $Rede.Nomes[$e.Para]
            })
            $comPar[$Rede.Nomes[$e.De]] = $true
        }
    }
    $semPar = @()
    foreach ($nome in @('Ana', 'Bruno', 'Clara', 'Davi', 'Elisa')) {
        if (-not $comPar.ContainsKey($nome)) { $semPar += $nome }
    }
    return [pscustomobject]@{ Pares = $pares; SemPar = $semPar }
}

function Get-ArestasOriginais($Rede) {
    $lista = [System.Collections.ArrayList]::new()
    foreach ($e in $Rede.Arestas) {
        if ($e.Original) { [void]$lista.Add($e) }
    }
    return $lista
}

function Format-Aresta($Rede, $Aresta) {
    return ('{0} -> {1}: {2}/{3}' -f $Rede.Nomes[$Aresta.De],
            $Rede.Nomes[$Aresta.Para], $Aresta.Fluxo, $Aresta.Cap)
}

# ---------------------------------------------------------------------
# Saidas de texto (pranchas da planta)
# ---------------------------------------------------------------------

function Get-TextoFluxo {
    $redeEK = New-RedeCLRS
    $ek = Invoke-EdmondsKarp $redeEK 0 5
    $redeFF = New-RedeCLRS
    $ff = Invoke-FordFulkerson $redeFF 0 5
    $linhas = [System.Collections.ArrayList]::new()
    [void]$linhas.Add('PRANCHA 1 - Fluxo maximo na rede do CLRS (s -> t)')
    [void]$linhas.Add('Capacidades: s->v1 16, s->v2 13, v1->v3 12, v2->v1 4, v2->v4 14,')
    [void]$linhas.Add('             v3->v2 9, v3->t 20, v4->v3 7, v4->t 4')
    [void]$linhas.Add('Edmonds-Karp (BFS, caminho aumentante mais curto):')
    $k = 1
    foreach ($a in $ek.Aumentos) {
        [void]$linhas.Add(('  aumento {0}: {1}  gargalo {2}' -f $k, $a.Caminho, $a.Gargalo))
        $k++
    }
    [void]$linhas.Add(('Fluxo maximo: {0} em {1} aumentos' -f $ek.Valor, $ek.Aumentos.Count))
    [void]$linhas.Add('Ford-Fulkerson (DFS, caminho qualquer):')
    $k = 1
    foreach ($a in $ff.Aumentos) {
        [void]$linhas.Add(('  aumento {0}: {1}  gargalo {2}' -f $k, $a.Caminho, $a.Gargalo))
        $k++
    }
    [void]$linhas.Add(('Fluxo maximo: {0} em {1} aumentos (o 4o desfaz fluxo por reversa)' -f
        $ff.Valor, $ff.Aumentos.Count))
    [void]$linhas.Add('Fluxo final por tubulacao (fluxo/capacidade):')
    foreach ($e in (Get-ArestasOriginais $redeEK)) {
        $marca = ''
        if ($e.Fluxo -eq $e.Cap) { $marca = '  SATURADA' }
        [void]$linhas.Add(('  {0}{1}' -f (Format-Aresta $redeEK $e), $marca))
    }
    [void]$linhas.Add('A fonte poderia despejar 29 (16+13); o gargalo segura em 23.')
    return $linhas
}

function Get-TextoCorte {
    $rede = New-RedeCLRS
    $ek = Invoke-EdmondsKarp $rede 0 5
    $corte = Get-CorteMinimo $rede 0
    $linhas = [System.Collections.ArrayList]::new()
    [void]$linhas.Add('PRANCHA 2 - Corte minimo e dualidade')
    [void]$linhas.Add('Sem caminho aumentante, a rede residual separa a planta em dois lados:')
    [void]$linhas.Add(('  S (alcancavel de s) = {{{0}}}' -f ($corte.LadoS -join ', ')))
    [void]$linhas.Add(('  T (o resto)         = {{{0}}}' -f ($corte.LadoT -join ', ')))
    [void]$linhas.Add('Tubulacoes que cruzam de S para T (todas saturadas):')
    foreach ($e in $corte.Arestas) {
        [void]$linhas.Add(('  {0} (capacidade {1})' -f (Format-Aresta $rede $e), $e.Cap))
    }
    $soma = ($corte.Arestas | ForEach-Object { $_.Cap }) -join ' + '
    [void]$linhas.Add(('Capacidade do corte: {0} = {1}' -f $soma, $corte.Capacidade))
    [void]$linhas.Add(('Valor do fluxo maximo: {0}' -f $ek.Valor))
    [void]$linhas.Add('Iguais: nenhum fluxo passa de um corte, e este fluxo encosta neste')
    [void]$linhas.Add('corte - logo os dois sao otimos (fluxo-maximo/corte-minimo).')
    [void]$linhas.Add('Trocar qualquer cano fora do corte nao aumenta a vazao do predio;')
    [void]$linhas.Add('para passar de 23, e preciso alargar v1->v3, v4->v3 ou v4->t.')
    return $linhas
}

function Get-TextoCusto([long]$Meta) {
    $rede = New-RedeCusto
    $resultado = Invoke-CustoMinimo $rede 0 3 $Meta
    $linhas = [System.Collections.ArrayList]::new()
    [void]$linhas.Add(('PRANCHA 3 - Fluxo de custo minimo, F = {0} unidades de s a t' -f $Meta))
    [void]$linhas.Add('s->a cap 6 custo 1; s->b cap 6 custo 4; a->b cap 3 custo 1;')
    [void]$linhas.Add('a->t cap 6 custo 2; b->t cap 6 custo 1 (custo por unidade)')
    if ($resultado.Rodadas.Count -eq 0) {
        [void]$linhas.Add('Nenhuma unidade enviada: custo total 0.')
    } else {
        [void]$linhas.Add('Rodadas (caminho aumentante mais barato, Bellman-Ford):')
        foreach ($r in $resultado.Rodadas) {
            [void]$linhas.Add(('  {0}: {1} unidades a {2} cada = {3}' -f
                $r.Caminho, $r.Quantidade, $r.CustoUnitario,
                ($r.Quantidade * $r.CustoUnitario)))
        }
    }
    [void]$linhas.Add('Fluxo final por tubulacao (fluxo/capacidade, custo unitario):')
    foreach ($e in (Get-ArestasOriginais $rede)) {
        [void]$linhas.Add(('  {0}  custo {1}' -f (Format-Aresta $rede $e), $e.Custo))
    }
    $medio = 0.0
    if ($resultado.Enviado -gt 0) {
        $medio = $resultado.CustoTotal / [double]$resultado.Enviado
    }
    [void]$linhas.Add(('Enviadas {0} unidades, custo total {1}, custo medio {2}' -f
        $resultado.Enviado, $resultado.CustoTotal, (Fmt $medio 4)))
    [void]$linhas.Add('Custo marginal: 3 por unidade ate F=6 (s-a-t); 5 da 7a em diante')
    [void]$linhas.Add('(s-b-t), porque s->a e a->t saturam. O marginal nunca cai.')
    return $linhas
}

function Get-TextoBipartido {
    $rede = New-RedeBipartida
    $ek = Invoke-EdmondsKarp $rede 0 10
    $emp = Get-Emparelhamento $rede
    $linhas = [System.Collections.ArrayList]::new()
    [void]$linhas.Add('PRANCHA 4 - Emparelhamento bipartido via fluxo')
    [void]$linhas.Add('Equipes e frentes que sabem executar:')
    [void]$linhas.Add('  Ana: T1, T2    Bruno: T1    Clara: T2, T3')
    [void]$linhas.Add('  Davi: T3, T4   Elisa: T4')
    [void]$linhas.Add('Rede: s -> equipe (cap 1), equipe -> frente (cap 1), frente -> t (cap 1).')
    [void]$linhas.Add(('Fluxo maximo = emparelhamento maximo: {0} pares' -f $ek.Valor))
    foreach ($par in $emp.Pares) {
        [void]$linhas.Add(('  {0} -> {1}' -f $par.Equipe, $par.Frente))
    }
    if ($emp.SemPar.Count -gt 0) {
        [void]$linhas.Add(('Sem frente nesta alocacao: {0}' -f ($emp.SemPar -join ', ')))
    }
    [void]$linhas.Add('Nao ha 5 pares: as 5 equipes so alcancam 4 frentes (Hall).')
    [void]$linhas.Add('Capacidades unitarias fazem o fluxo integral virar emparelhamento.')
    return $linhas
}

function Get-Demo {
    $linhas = [System.Collections.ArrayList]::new()
    [void]$linhas.Add('ARA 387 - Fluxos em redes em PowerShell')
    [void]$linhas.Add('O gargalo manda no predio')
    [void]$linhas.Add('Planta hidraulica: tubulacoes azuis e vermelhas sobre papel vegetal,')
    [void]$linhas.Add('cotadas em unidades de vazao. Fonte s, sumidouro t.')
    [void]$linhas.Add('')
    foreach ($linha in (Get-TextoFluxo)) { [void]$linhas.Add($linha) }
    [void]$linhas.Add('')
    foreach ($linha in (Get-TextoCorte)) { [void]$linhas.Add($linha) }
    [void]$linhas.Add('')
    foreach ($linha in (Get-TextoCusto 10)) { [void]$linhas.Add($linha) }
    [void]$linhas.Add('')
    foreach ($linha in (Get-TextoBipartido)) { [void]$linhas.Add($linha) }
    [void]$linhas.Add('')
    [void]$linhas.Add('Resumo da obra: fluxo maximo 23 = corte minimo 23; custo minimo')
    [void]$linhas.Add('de 10 unidades = 38; emparelhamento maximo = 4 de 5 equipes.')
    return $linhas
}

function Get-Ajuda {
    $linhas = @(
        'ARA 387 - Fluxos em redes em PowerShell'
        'O gargalo manda no predio'
        ''
        'Uso: ./bin/ara387 <comando> [argumentos]'
        ''
        'Comandos:'
        '  --version        ARA 387 1.0.0'
        '  demo             demonstracao deterministica completa (4 pranchas)'
        '  fluxo            fluxo maximo na rede do CLRS (EK e Ford-Fulkerson)'
        '  corte            corte minimo e dualidade fluxo/corte'
        '  custo [F]        fluxo de custo minimo com F unidades (0 a 12, padrao 10)'
        '  bipartido        emparelhamento bipartido via fluxo'
        '  grafico          SVG da planta com fluxo/capacidade (stdout)'
        '  pagina           pagina HTML da planta hidraulica (stdout)'
        '  api <rota> [F]   JSON: resumo, fluxo, corte, custo, bipartido'
        '  testes           verificacoes internas em PowerShell'
        '  ajuda            esta ajuda'
        ''
        'Web: make serve sobe o despachante em http://127.0.0.1:3870'
    )
    return $linhas
}

# ---------------------------------------------------------------------
# Grafico SVG gerado pelo nucleo: a planta da rede do CLRS com o fluxo
# maximo cotado em cada tubulacao e a linha do corte minimo.
# Azul = agua fria (com folga), vermelho = saturada / cruza o corte.
# ---------------------------------------------------------------------

function Get-Grafico {
    $rede = New-RedeCLRS
    $ek = Invoke-EdmondsKarp $rede 0 5
    $corte = Get-CorteMinimo $rede 0
    # posicoes dos nos na prancha (x, y)
    $pos = @{
        0 = @(90, 230); 1 = @(300, 110); 2 = @(300, 350)
        3 = @(545, 110); 4 = @(545, 350); 5 = @(725, 205)
    }
    # rotulos fluxo/cap: posicao (x, y) de cada aresta original, na ordem
    $rotulos = @(
        @(185, 150), @(185, 315), @(422, 92), @(268, 232), @(422, 368),
        @(422, 262), @(648, 140), @(568, 232), @(660, 300)
    )
    $sb = [System.Text.StringBuilder]::new()
    [void]$sb.Append('<?xml version="1.0" encoding="UTF-8"?>')
    [void]$sb.Append('<svg xmlns="http://www.w3.org/2000/svg" width="820" height="460" viewBox="0 0 820 460">')
    [void]$sb.Append('<defs><marker id="seta" markerWidth="9" markerHeight="9" refX="7" refY="4.5" orient="auto"><path d="M0,0 L9,4.5 L0,9 z" fill="#274b73"/></marker>')
    [void]$sb.Append('<marker id="setaR" markerWidth="9" markerHeight="9" refX="7" refY="4.5" orient="auto"><path d="M0,0 L9,4.5 L0,9 z" fill="#a33327"/></marker></defs>')
    [void]$sb.Append('<rect width="820" height="460" fill="#eef0e2"/>')
    # quadricula do papel vegetal
    for ($x = 40; $x -lt 820; $x += 40) {
        [void]$sb.Append(('<line x1="{0}" y1="0" x2="{0}" y2="460" stroke="#d8dcc4" stroke-width="1"/>' -f $x))
    }
    for ($y = 40; $y -lt 460; $y += 40) {
        [void]$sb.Append(('<line x1="0" y1="{0}" x2="820" y2="{0}" stroke="#d8dcc4" stroke-width="1"/>' -f $y))
    }
    [void]$sb.Append('<rect x="14" y="14" width="792" height="432" fill="none" stroke="#3c4a3a" stroke-width="2"/>')
    [void]$sb.Append('<text x="410" y="48" text-anchor="middle" font-family="monospace" font-size="21" letter-spacing="2" fill="#26332a">PLANTA HIDRAULICA - REDE DO CLRS</text>')
    [void]$sb.Append('<text x="410" y="72" text-anchor="middle" font-family="monospace" font-size="13" fill="#5a6650">fluxo maximo 23 - cotas em fluxo/capacidade - vermelho: saturada</text>')
    # cota superior
    [void]$sb.Append('<line x1="90" y1="88" x2="725" y2="88" stroke="#5a6650" stroke-width="1"/>')
    [void]$sb.Append('<line x1="90" y1="82" x2="90" y2="94" stroke="#5a6650" stroke-width="1"/>')
    [void]$sb.Append('<line x1="725" y1="82" x2="725" y2="94" stroke="#5a6650" stroke-width="1"/>')
    [void]$sb.Append('<text x="407" y="84" text-anchor="middle" font-family="monospace" font-size="11" fill="#5a6650">s - - - - - - - - - - 635 - - - - - - - - - - t</text>')
    # linha do corte minimo (tracejada)
    [void]$sb.Append('<path d="M432,96 L432,218 L642,218 L642,404" fill="none" stroke="#a33327" stroke-width="2" stroke-dasharray="8,6"/>')
    [void]$sb.Append('<text x="640" y="420" text-anchor="end" font-family="monospace" font-size="13" fill="#a33327">corte minimo = 12 + 7 + 4 = 23</text>')
    [void]$sb.Append('<text x="150" y="420" font-family="monospace" font-size="13" fill="#26332a">S = {s, v1, v2, v4}</text>')
    [void]$sb.Append('<text x="560" y="150" font-family="monospace" font-size="13" fill="#26332a">T = {v3, t}</text>')
    # tubulacoes
    $originais = Get-ArestasOriginais $rede
    for ($k = 0; $k -lt $originais.Count; $k++) {
        $e = $originais[$k]
        $p1 = $pos[$e.De]
        $p2 = $pos[$e.Para]
        # encurta a linha para nao entrar no circulo do no destino
        $dx = $p2[0] - $p1[0]
        $dy = $p2[1] - $p1[1]
        $comprimento = [Math]::Sqrt($dx * $dx + $dy * $dy)
        $ux = $dx / $comprimento
        $uy = $dy / $comprimento
        $x1 = [int][Math]::Round($p1[0] + 24 * $ux)
        $y1 = [int][Math]::Round($p1[1] + 24 * $uy)
        $x2 = [int][Math]::Round($p2[0] - 30 * $ux)
        $y2 = [int][Math]::Round($p2[1] - 30 * $uy)
        $saturada = ($e.Fluxo -eq $e.Cap)
        $cor = '#274b73'
        $marcador = 'seta'
        if ($saturada) { $cor = '#a33327'; $marcador = 'setaR' }
        [void]$sb.Append(('<line x1="{0}" y1="{1}" x2="{2}" y2="{3}" stroke="{4}" stroke-width="5" marker-end="url(#{5})"/>' -f
            $x1, $y1, $x2, $y2, $cor, $marcador))
        $r = $rotulos[$k]
        [void]$sb.Append(('<rect x="{0}" y="{1}" width="52" height="20" fill="#eef0e2" stroke="{2}" stroke-width="1"/>' -f
            ($r[0] - 26), ($r[1] - 14), $cor))
        [void]$sb.Append(('<text x="{0}" y="{1}" text-anchor="middle" font-family="monospace" font-size="13" fill="{2}">{3}/{4}</text>' -f
            $r[0], $r[1], $cor, $e.Fluxo, $e.Cap))
    }
    # nos: registros de inspecao
    for ($v = 0; $v -lt 6; $v++) {
        $p = $pos[$v]
        $preenchimento = '#f7f8ec'
        if ($v -eq 0) { $preenchimento = '#cfe0ef' }
        if ($v -eq 5) { $preenchimento = '#f0d5cf' }
        [void]$sb.Append(('<circle cx="{0}" cy="{1}" r="23" fill="{2}" stroke="#26332a" stroke-width="2"/>' -f
            $p[0], $p[1], $preenchimento))
        [void]$sb.Append(('<text x="{0}" y="{1}" text-anchor="middle" font-family="monospace" font-size="16" fill="#26332a">{2}</text>' -f
            $p[0], ($p[1] + 6), $rede.Nomes[$v]))
    }
    [void]$sb.Append('<text x="90" y="282" text-anchor="middle" font-family="monospace" font-size="12" fill="#274b73">FONTE</text>')
    [void]$sb.Append('<text x="725" y="257" text-anchor="middle" font-family="monospace" font-size="12" fill="#a33327">SUMIDOURO</text>')
    # carimbo da prancha
    [void]$sb.Append('<rect x="588" y="392" width="204" height="40" fill="#f7f8ec" stroke="#26332a" stroke-width="1"/>')
    [void]$sb.Append('<line x1="588" y1="412" x2="792" y2="412" stroke="#26332a" stroke-width="1"/>')
    [void]$sb.Append('<text x="598" y="406" font-family="monospace" font-size="11" fill="#26332a">ARA 387 - FLUXOS EM REDES</text>')
    [void]$sb.Append('<text x="598" y="426" font-family="monospace" font-size="11" fill="#26332a">ESCALA 1:1   FOLHA 01/01</text>')
    [void]$sb.Append('</svg>')
    return $sb.ToString()
}

# ---------------------------------------------------------------------
# Pagina HTML: planta hidraulica de predio antigo. Papel vegetal,
# quadricula fina, tubulacao azul (fria) e vermelha (quente/saturada),
# cotas, quadro de valvulas e carimbo no canto. Sem gradiente, sem
# vidro, sem brilho: tinta sobre papel.
# ---------------------------------------------------------------------

function Get-Pagina {
    $rede = New-RedeCLRS
    $ek = Invoke-EdmondsKarp $rede 0 5
    $corte = Get-CorteMinimo $rede 0
    $redeCusto = New-RedeCusto
    $custo = Invoke-CustoMinimo $redeCusto 0 3 10
    $redeBip = New-RedeBipartida
    $bip = Invoke-EdmondsKarp $redeBip 0 10
    $emp = Get-Emparelhamento $redeBip

    $linhasValvulas = ''
    foreach ($e in (Get-ArestasOriginais $rede)) {
        $estado = 'com folga'
        $classe = 'fria'
        if ($e.Fluxo -eq $e.Cap) { $estado = 'SATURADA'; $classe = 'quente' }
        $linhasValvulas += ('<tr><td>{0} -&gt; {1}</td><td>{2}</td><td>{3}</td><td class="{4}">{5}</td></tr>' -f
            $rede.Nomes[$e.De], $rede.Nomes[$e.Para], $e.Fluxo, $e.Cap, $classe, $estado)
    }
    $paresHtml = ''
    foreach ($par in $emp.Pares) {
        $paresHtml += ('<li>{0} -&gt; {1}</li>' -f $par.Equipe, $par.Frente)
    }
    $semPar = $emp.SemPar -join ', '

    $html = @'
<!DOCTYPE html>
<html lang="pt-BR">
<head>
<meta charset="utf-8">
<title>ARA 387 - Fluxos em redes</title>
<style>
body { background:#dfe3cf; color:#26332a; font-family:ui-monospace,Menlo,Consolas,monospace;
       margin:0; padding:28px 16px; }
.folha { max-width:860px; margin:0 auto; background:#eef0e2; border:2px solid #3c4a3a;
         padding:26px 34px 20px; }
.margem { border:1px solid #9aa583; padding:22px 26px; }
h1 { font-size:30px; letter-spacing:3px; margin:0 0 2px; text-align:center; }
.sub { text-align:center; letter-spacing:2px; font-size:13px; color:#5a6650; margin:0; }
.slogan { text-align:center; font-style:italic; font-size:16px; margin:10px 0 4px; }
.cota { border-top:1px solid #5a6650; margin:16px 0 4px; position:relative; }
.cota span { position:absolute; top:-9px; left:50%; transform:translateX(-50%);
             background:#eef0e2; padding:0 10px; font-size:12px; color:#5a6650; }
h2 { font-size:16px; letter-spacing:2px; border-bottom:2px solid #274b73;
     padding-bottom:4px; margin:26px 0 10px; }
h2.vermelho { border-bottom-color:#a33327; }
p, li { font-size:14px; line-height:1.55; }
table { border-collapse:collapse; width:100%; font-size:14px; }
th, td { border:1px solid #9aa583; padding:5px 10px; text-align:left; }
th { background:#e2e6cf; letter-spacing:1px; }
.fria { color:#274b73; }
.quente { color:#a33327; font-weight:bold; }
.numero { font-size:34px; font-weight:bold; }
.carimbo { margin-top:30px; margin-left:auto; width:320px; border:2px solid #26332a;
           font-size:12px; }
.carimbo td { border:1px solid #26332a; }
.nota { font-size:12px; color:#5a6650; }
</style>
</head>
<body>
<div class="folha"><div class="margem">
<p class="sub">PREDIO ANTIGO - INSTALACOES HIDRAULICAS - PRANCHA 387</p>
<h1>ARA 387</h1>
<p class="sub">FLUXOS EM REDES - EM POWERSHELL</p>
<p class="slogan">O gargalo manda no predio</p>
<div class="cota"><span>s |&lt;---------------- 23 unidades de vazao ----------------&gt;| t</span></div>

<h2>1. FLUXO MAXIMO (REDE DO CLRS)</h2>
<p>A fonte <b>s</b> poderia despejar 29 (16 + 13), mas a planta segura
<span class="numero">23</span> unidades ate o sumidouro <b>t</b>.
Edmonds-Karp chega la em 3 aumentos (12 + 4 + 7); o Ford-Fulkerson
por DFS faz 4, um deles desfazendo fluxo por uma aresta reversa.</p>

<h2>QUADRO DE VALVULAS</h2>
<table>
<tr><th>TUBULACAO</th><th>FLUXO</th><th>CAPACIDADE</th><th>ESTADO</th></tr>
__VALVULAS__
</table>
<p class="nota">Azul: agua fria, com folga. Vermelho: saturada, sem folga nenhuma.</p>

<h2 class="vermelho">2. CORTE MINIMO</h2>
<p>Alcancavel de s na rede residual: <b>S = {s, v1, v2, v4}</b>;
o resto e <b>T = {v3, t}</b>. Cruzam o corte v1 -&gt; v3 (12),
v4 -&gt; v3 (7) e v4 -&gt; t (4): <b>12 + 7 + 4 = 23</b>, igual ao
fluxo maximo. Para passar de 23, so alargando um desses tres canos.</p>

<h2>3. FLUXO DE CUSTO MINIMO</h2>
<p>Enviar 10 unidades pela rede de custos sai por <b>__CUSTO__</b>:
6 unidades a 3 cada por s-a-t e 4 a 5 cada por s-b-t. O custo
marginal sobe de 3 para 5 quando s-&gt;a e a-&gt;t saturam - e nunca
desce.</p>

<h2>4. EMPARELHAMENTO BIPARTIDO</h2>
<p>Cinco equipes, quatro frentes: o fluxo maximo na rede com
capacidades unitarias e o emparelhamento maximo, com
<b>__PARES__ pares</b>.</p>
<ul>__LISTA_PARES__</ul>
<p>Sem frente nesta alocacao: __SEMPAR__. Nao ha 5 pares porque as
5 equipes so alcancam 4 frentes (condicao de Hall).</p>

<table class="carimbo">
<tr><td>PROJETO</td><td>ARA 387 - FLUXOS EM REDES</td></tr>
<tr><td>LINGUAGEM</td><td>PowerShell 7</td></tr>
<tr><td>ESCALA</td><td>1:1</td></tr>
<tr><td>FOLHA</td><td>01/01 - 127.0.0.1:3870</td></tr>
</table>
</div></div>
</body>
</html>
'@
    $html = $html.Replace('__VALVULAS__', $linhasValvulas)
    $html = $html.Replace('__CUSTO__', [string]$custo.CustoTotal)
    $html = $html.Replace('__PARES__', [string]$bip.Valor)
    $html = $html.Replace('__LISTA_PARES__', $paresHtml)
    $html = $html.Replace('__SEMPAR__', $semPar)
    return $html
}

# ---------------------------------------------------------------------
# API JSON (montada a mao para ordem e formato deterministicos)
# ---------------------------------------------------------------------

function Get-Api([string]$Rota, [long]$Meta) {
    switch ($Rota) {
        'resumo' {
            return '{"projeto":"ARA 387","tema":"fluxos em redes","linguagem":"PowerShell","slogan":"O gargalo manda no predio","fluxo_maximo":23,"corte_minimo":23,"custo_minimo_f10":38,"emparelhamento":4,"porta":3870}'
        }
        'fluxo' {
            $redeEK = New-RedeCLRS
            $ek = Invoke-EdmondsKarp $redeEK 0 5
            $redeFF = New-RedeCLRS
            $ff = Invoke-FordFulkerson $redeFF 0 5
            $saturadas = @()
            foreach ($e in (Get-ArestasOriginais $redeEK)) {
                if ($e.Fluxo -eq $e.Cap) {
                    $saturadas += ('"{0}->{1}"' -f $redeEK.Nomes[$e.De], $redeEK.Nomes[$e.Para])
                }
            }
            return ('{{"rede":"CLRS","fluxo_maximo":{0},"aumentos_edmonds_karp":{1},"aumentos_ford_fulkerson":{2},"saturadas":[{3}]}}' -f
                $ek.Valor, $ek.Aumentos.Count, $ff.Aumentos.Count, ($saturadas -join ','))
        }
        'corte' {
            $rede = New-RedeCLRS
            $null = Invoke-EdmondsKarp $rede 0 5
            $corte = Get-CorteMinimo $rede 0
            $ladoS = ($corte.LadoS | ForEach-Object { '"' + $_ + '"' }) -join ','
            $ladoT = ($corte.LadoT | ForEach-Object { '"' + $_ + '"' }) -join ','
            $arestas = @()
            foreach ($e in $corte.Arestas) {
                $arestas += ('{{"de":"{0}","para":"{1}","capacidade":{2}}}' -f
                    $rede.Nomes[$e.De], $rede.Nomes[$e.Para], $e.Cap)
            }
            return ('{{"lado_s":[{0}],"lado_t":[{1}],"capacidade":{2},"arestas":[{3}]}}' -f
                $ladoS, $ladoT, $corte.Capacidade, ($arestas -join ','))
        }
        'custo' {
            $rede = New-RedeCusto
            $resultado = Invoke-CustoMinimo $rede 0 3 $Meta
            $medio = 0.0
            if ($resultado.Enviado -gt 0) {
                $medio = $resultado.CustoTotal / [double]$resultado.Enviado
            }
            $rodadas = @()
            foreach ($r in $resultado.Rodadas) {
                $rodadas += ('{{"caminho":"{0}","quantidade":{1},"custo_unitario":{2}}}' -f
                    $r.Caminho, $r.Quantidade, $r.CustoUnitario)
            }
            return ('{{"f":{0},"enviado":{1},"custo_total":{2},"custo_medio":{3},"rodadas":[{4}]}}' -f
                $Meta, $resultado.Enviado, $resultado.CustoTotal,
                (FmtNum $medio), ($rodadas -join ','))
        }
        'bipartido' {
            $rede = New-RedeBipartida
            $ek = Invoke-EdmondsKarp $rede 0 10
            $emp = Get-Emparelhamento $rede
            $pares = @()
            foreach ($par in $emp.Pares) {
                $pares += ('["{0}","{1}"]' -f $par.Equipe, $par.Frente)
            }
            $semPar = ($emp.SemPar | ForEach-Object { '"' + $_ + '"' }) -join ','
            return ('{{"tamanho":{0},"pares":[{1}],"sem_par":[{2}]}}' -f
                $ek.Valor, ($pares -join ','), $semPar)
        }
        default {
            return $null
        }
    }
}

# ---------------------------------------------------------------------
# Testes internos. Ancoras conferidas independentemente (Python):
# rede do CLRS fluxo 23 / corte 23, custo minimo F=10 -> 38,
# emparelhamento 4. Alem das ancoras: conservacao, capacidades,
# dualidade em redes pseudoaleatorias deterministicas (LCG) e
# enumeracao exaustiva dos cortes da rede do CLRS.
# ---------------------------------------------------------------------

$script:TestTotal = 0
$script:TestFalhas = 0
$script:TestLinhas = $null

function Conferir([string]$Nome, $Obtido, $Esperado) {
    $script:TestTotal++
    if ([string]$Obtido -eq [string]$Esperado) {
        [void]$script:TestLinhas.Add(('ok   {0}' -f $Nome))
    } else {
        $script:TestFalhas++
        [void]$script:TestLinhas.Add(('FALHOU {0}: esperado [{1}], obtido [{2}]' -f
            $Nome, $Esperado, $Obtido))
    }
}

function ConferirContem([string]$Nome, [string]$Texto, [string]$Trecho) {
    $script:TestTotal++
    if ($Texto.Contains($Trecho)) {
        [void]$script:TestLinhas.Add(('ok   {0}' -f $Nome))
    } else {
        $script:TestFalhas++
        [void]$script:TestLinhas.Add(('FALHOU {0}: nao contem [{1}]' -f $Nome, $Trecho))
    }
}

function Invoke-Testes {
    $script:TestTotal = 0
    $script:TestFalhas = 0
    $script:TestLinhas = [System.Collections.ArrayList]::new()

    Conferir 'versao' $script:Versao 'ARA 387 1.0.0'
    Conferir 'Fmt 3.8' (Fmt 3.8 4) '3.8000'
    Conferir 'FmtNum inteiro' (FmtNum 38.0) '38'
    Conferir 'FmtNum fracao' (FmtNum 3.8) '3.8'

    # --- rede do CLRS, Edmonds-Karp ---
    $rede = New-RedeCLRS
    $ek = Invoke-EdmondsKarp $rede 0 5
    Conferir 'CLRS fluxo maximo EK' $ek.Valor 23
    Conferir 'CLRS aumentos EK' $ek.Aumentos.Count 3
    Conferir 'CLRS gargalo 1' $ek.Aumentos[0].Gargalo 12
    Conferir 'CLRS gargalo 2' $ek.Aumentos[1].Gargalo 4
    Conferir 'CLRS gargalo 3' $ek.Aumentos[2].Gargalo 7
    Conferir 'CLRS caminho 1' $ek.Aumentos[0].Caminho 's -> v1 -> v3 -> t'
    Conferir 'CLRS caminho 2' $ek.Aumentos[1].Caminho 's -> v2 -> v4 -> t'
    Conferir 'CLRS caminho 3' $ek.Aumentos[2].Caminho 's -> v2 -> v4 -> v3 -> t'
    $fluxosEsperados = @(12, 11, 12, 0, 11, 0, 19, 7, 4)
    $originais = Get-ArestasOriginais $rede
    for ($i = 0; $i -lt 9; $i++) {
        Conferir ('CLRS fluxo aresta {0}' -f $i) $originais[$i].Fluxo $fluxosEsperados[$i]
    }
    $saturadas = 0
    foreach ($e in $originais) { if ($e.Fluxo -eq $e.Cap) { $saturadas++ } }
    Conferir 'CLRS saturadas' $saturadas 3
    Conferir 'CLRS conservacao' (Test-Conservacao $rede 0 5) 'True'
    Conferir 'CLRS capacidades' (Test-Capacidades $rede) 'True'

    # --- rede do CLRS, Ford-Fulkerson DFS ---
    $redeFF = New-RedeCLRS
    $ff = Invoke-FordFulkerson $redeFF 0 5
    Conferir 'CLRS fluxo maximo FF' $ff.Valor 23
    Conferir 'CLRS aumentos FF' $ff.Aumentos.Count 4
    Conferir 'FF gargalos' (($ff.Aumentos | ForEach-Object { $_.Gargalo }) -join ',') '4,8,7,4'
    Conferir 'FF caminho 1 (desvia)' $ff.Aumentos[0].Caminho 's -> v1 -> v3 -> v2 -> v4 -> t'
    Conferir 'FF caminho 4 (reversa)' $ff.Aumentos[3].Caminho 's -> v2 -> v3 -> t'
    Conferir 'FF conservacao' (Test-Conservacao $redeFF 0 5) 'True'

    # --- corte minimo ---
    $corte = Get-CorteMinimo $rede 0
    Conferir 'corte lado S' ($corte.LadoS -join ',') 's,v1,v2,v4'
    Conferir 'corte lado T' ($corte.LadoT -join ',') 'v3,t'
    Conferir 'corte capacidade' $corte.Capacidade 23
    Conferir 'corte arestas' $corte.Arestas.Count 3
    Conferir 'dualidade fluxo=corte' $ek.Valor $corte.Capacidade
    $todasSaturadas = $true
    foreach ($e in $corte.Arestas) {
        if ($e.Fluxo -ne $e.Cap) { $todasSaturadas = $false }
    }
    Conferir 'corte arestas saturadas' $todasSaturadas 'True'
    # enumeracao exaustiva: nenhum corte s-t e menor que 23
    $redeBruta = New-RedeCLRS
    $minimoBruto = [long]::MaxValue
    for ($mascara = 0; $mascara -lt 16; $mascara++) {
        $emS = New-Object 'bool[]' 6
        $emS[0] = $true
        for ($v = 1; $v -le 4; $v++) {
            $emS[$v] = (($mascara -shr ($v - 1)) -band 1) -eq 1
        }
        $cap = [long]0
        foreach ($e in (Get-ArestasOriginais $redeBruta)) {
            if ($emS[$e.De] -and -not $emS[$e.Para]) { $cap += $e.Cap }
        }
        if ($cap -lt $minimoBruto) { $minimoBruto = $cap }
    }
    Conferir 'corte minimo por enumeracao' $minimoBruto 23

    # --- redes pequenas com resposta conhecida ---
    $r = New-Rede @('s', 'a', 'b', 't')
    Add-Aresta $r 0 1 10; Add-Aresta $r 0 2 10; Add-Aresta $r 1 3 10
    Add-Aresta $r 2 3 10; Add-Aresta $r 1 2 5
    Conferir 'losango' (Invoke-EdmondsKarp $r 0 3).Valor 20

    $r = New-Rede @('s', 'a', 'b', 't')
    Add-Aresta $r 0 1 5; Add-Aresta $r 1 2 3; Add-Aresta $r 2 3 7
    $res = Invoke-EdmondsKarp $r 0 3
    Conferir 'cadeia gargalo' $res.Valor 3
    Conferir 'cadeia corte' (Get-CorteMinimo $r 0).Capacidade 3

    $r = New-Rede @('s', 'a', 't')
    Add-Aresta $r 0 1 4
    Conferir 'desconexa' (Invoke-EdmondsKarp $r 0 2).Valor 0

    $r = New-Rede @('s', 'a', 't')
    Add-Aresta $r 0 1 4; Add-Aresta $r 0 1 6; Add-Aresta $r 1 2 7
    Conferir 'paralelas' (Invoke-EdmondsKarp $r 0 2).Valor 7

    $r = New-Rede @('s', 'a', 'b', 't')
    Add-Aresta $r 0 1 10; Add-Aresta $r 1 2 5; Add-Aresta $r 2 1 5
    Add-Aresta $r 2 3 10; Add-Aresta $r 0 2 3; Add-Aresta $r 1 3 3
    $res = Invoke-EdmondsKarp $r 0 3
    Conferir 'antiparalelas' $res.Valor 11
    Conferir 'antiparalelas corte' (Get-CorteMinimo $r 0).Capacidade 11

    $r = New-Rede @('s', 't')
    Add-Aresta $r 0 1 5
    Conferir 'aresta unica' (Invoke-EdmondsKarp $r 0 1).Valor 5

    $r = New-Rede @('s', 't')
    Add-Aresta $r 0 1 0
    Conferir 'capacidade zero' (Invoke-EdmondsKarp $r 0 1).Valor 0

    # --- redes pseudoaleatorias: EK = FF, fluxo = corte, conservacao ---
    for ($semente = 1; $semente -le 12; $semente++) {
        $estado = [long](387 * $semente + 17)
        $nomes = @('s', 'a', 'b', 'c', 'd', 'e', 'f', 'g', 'h', 't')
        $arestasGeradas = [System.Collections.ArrayList]::new()
        for ($i = 0; $i -lt 10; $i++) {
            for ($j = $i + 1; $j -lt 10; $j++) {
                $estado = (1103515245 * $estado + 12345) % 2147483648
                if (($estado % 100) -lt 38) {
                    $cap = 1 + ($estado % 20)
                    [void]$arestasGeradas.Add(@($i, $j, $cap))
                }
            }
        }
        $redeA = New-Rede $nomes
        $redeB = New-Rede $nomes
        foreach ($a in $arestasGeradas) {
            Add-Aresta $redeA $a[0] $a[1] $a[2]
            Add-Aresta $redeB $a[0] $a[1] $a[2]
        }
        $valorEK = (Invoke-EdmondsKarp $redeA 0 9).Valor
        $valorFF = (Invoke-FordFulkerson $redeB 0 9).Valor
        Conferir ('aleatoria {0} EK=FF' -f $semente) $valorEK $valorFF
        Conferir ('aleatoria {0} fluxo=corte' -f $semente) `
            (Get-CorteMinimo $redeA 0).Capacidade $valorEK
        Conferir ('aleatoria {0} conservacao' -f $semente) `
            (Test-Conservacao $redeA 0 9) 'True'
    }

    # --- custo minimo: tabela completa F=0..12 ---
    $custosEsperados = @(0, 3, 6, 9, 12, 15, 18, 23, 28, 33, 38, 43, 48)
    for ($f = 0; $f -le 12; $f++) {
        $redeC = New-RedeCusto
        $resC = Invoke-CustoMinimo $redeC 0 3 $f
        Conferir ('custo F={0}' -f $f) $resC.CustoTotal $custosEsperados[$f]
    }
    $redeC = New-RedeCusto
    $resC = Invoke-CustoMinimo $redeC 0 3 10
    Conferir 'custo F=10 enviado' $resC.Enviado 10
    Conferir 'custo F=10 rodadas' $resC.Rodadas.Count 2
    Conferir 'custo rodada 1' $resC.Rodadas[0].Caminho 's -> a -> t'
    Conferir 'custo rodada 1 qtd' $resC.Rodadas[0].Quantidade 6
    Conferir 'custo rodada 1 unitario' $resC.Rodadas[0].CustoUnitario 3
    Conferir 'custo rodada 2' $resC.Rodadas[1].Caminho 's -> b -> t'
    Conferir 'custo rodada 2 qtd' $resC.Rodadas[1].Quantidade 4
    Conferir 'custo rodada 2 unitario' $resC.Rodadas[1].CustoUnitario 5
    $fluxosCusto = (Get-ArestasOriginais $redeC |
        ForEach-Object { $_.Fluxo }) -join ','
    Conferir 'custo fluxos finais' $fluxosCusto '6,4,0,6,4'
    Conferir 'custo conservacao' (Test-Conservacao $redeC 0 3) 'True'
    Conferir 'custo capacidades' (Test-Capacidades $redeC) 'True'
    $marginalNaoDesce = $true
    for ($f = 2; $f -le 12; $f++) {
        $m1 = $custosEsperados[$f] - $custosEsperados[$f - 1]
        $m0 = $custosEsperados[$f - 1] - $custosEsperados[$f - 2]
        if ($m1 -lt $m0) { $marginalNaoDesce = $false }
    }
    Conferir 'custo marginal nao decrescente' $marginalNaoDesce 'True'
    $redeC = New-RedeCusto
    $resC = Invoke-CustoMinimo $redeC 0 3 99
    Conferir 'custo meta impossivel enviado' $resC.Enviado 12
    Conferir 'custo meta impossivel total' $resC.CustoTotal 48

    # --- emparelhamento bipartido ---
    $redeBip = New-RedeBipartida
    $bip = Invoke-EdmondsKarp $redeBip 0 10
    $emp = Get-Emparelhamento $redeBip
    Conferir 'bipartido tamanho' $bip.Valor 4
    Conferir 'bipartido pares' $emp.Pares.Count 4
    Conferir 'bipartido sem par' $emp.SemPar.Count 1
    $frentesUsadas = @{}
    $equipesUsadas = @{}
    $preferencias = @{
        'Ana' = @('T1', 'T2'); 'Bruno' = @('T1'); 'Clara' = @('T2', 'T3')
        'Davi' = @('T3', 'T4'); 'Elisa' = @('T4')
    }
    $valido = $true
    foreach ($par in $emp.Pares) {
        if ($frentesUsadas.ContainsKey($par.Frente)) { $valido = $false }
        if ($equipesUsadas.ContainsKey($par.Equipe)) { $valido = $false }
        if ($preferencias[$par.Equipe] -notcontains $par.Frente) { $valido = $false }
        $frentesUsadas[$par.Frente] = $true
        $equipesUsadas[$par.Equipe] = $true
    }
    Conferir 'bipartido pares validos e disjuntos' $valido 'True'
    Conferir 'bipartido conservacao' (Test-Conservacao $redeBip 0 10) 'True'
    Conferir 'bipartido corte' (Get-CorteMinimo $redeBip 0).Capacidade 4

    # --- textos, grafico, pagina, api ---
    $demo = (Get-Demo) -join "`n"
    ConferirContem 'demo fluxo' $demo 'Fluxo maximo: 23 em 3 aumentos'
    ConferirContem 'demo corte' $demo 'Capacidade do corte: 12 + 7 + 4 = 23'
    ConferirContem 'demo custo' $demo 'custo total 38'
    ConferirContem 'demo bipartido' $demo 'emparelhamento maximo: 4 pares'
    $grafico = Get-Grafico
    ConferirContem 'grafico svg' $grafico '<svg'
    ConferirContem 'grafico cota saturada' $grafico '12/12'
    ConferirContem 'grafico corte' $grafico 'corte minimo = 12 + 7 + 4 = 23'
    Conferir 'grafico fecha svg' $grafico.EndsWith('</svg>') 'True'
    $pagina = Get-Pagina
    ConferirContem 'pagina titulo' $pagina 'ARA 387'
    ConferirContem 'pagina quadro' $pagina 'QUADRO DE VALVULAS'
    ConferirContem 'pagina saturada' $pagina 'SATURADA'
    ConferirContem 'pagina carimbo' $pagina 'FOLHA'
    ConferirContem 'api resumo' (Get-Api 'resumo' 10) '"fluxo_maximo":23'
    ConferirContem 'api fluxo' (Get-Api 'fluxo' 10) '"aumentos_ford_fulkerson":4'
    ConferirContem 'api corte' (Get-Api 'corte' 10) '"capacidade":23'
    ConferirContem 'api custo' (Get-Api 'custo' 10) '"custo_total":38'
    ConferirContem 'api custo medio' (Get-Api 'custo' 10) '"custo_medio":3.8'
    ConferirContem 'api bipartido' (Get-Api 'bipartido' 10) '"tamanho":4'
    Conferir 'api rota desconhecida' (Get-Api 'nada' 10) ''
    ConferirContem 'ajuda grafico' ((Get-Ajuda) -join "`n") 'grafico'

    [void]$script:TestLinhas.Add(('Testes PowerShell: {0}/{1} passaram' -f
        ($script:TestTotal - $script:TestFalhas), $script:TestTotal))
    return [pscustomobject]@{
        Linhas = $script:TestLinhas
        Falhas = $script:TestFalhas
        Total  = $script:TestTotal
    }
}

# ---------------------------------------------------------------------
# Despacho da linha de comando (sem param block: --version precisa
# chegar cru em $args, o ligador de parametros o engoliria).
# ---------------------------------------------------------------------

function Write-Linhas($Linhas) {
    foreach ($linha in $Linhas) { Write-Output $linha }
}

function Read-Meta($Texto, [long]$Padrao) {
    if ($null -eq $Texto -or $Texto -eq '') { return $Padrao }
    $valor = [long]0
    if (-not [long]::TryParse([string]$Texto, [ref]$valor)) { return -1 }
    if ($valor -lt 0 -or $valor -gt 12) { return -1 }
    return $valor
}

$comando = 'ajuda'
if ($args.Count -ge 1) { $comando = [string]$args[0] }

switch ($comando) {
    '--version' { Write-Output $script:Versao }
    'versao'    { Write-Output $script:Versao }
    'demo'      { Write-Linhas (Get-Demo) }
    'fluxo'     { Write-Linhas (Get-TextoFluxo) }
    'corte'     { Write-Linhas (Get-TextoCorte) }
    'bipartido' { Write-Linhas (Get-TextoBipartido) }
    'grafico'   { Write-Output (Get-Grafico) }
    'pagina'    { Write-Output (Get-Pagina) }
    'ajuda'     { Write-Linhas (Get-Ajuda) }
    '--help'    { Write-Linhas (Get-Ajuda) }
    '-h'        { Write-Linhas (Get-Ajuda) }
    'custo' {
        $meta = Read-Meta $(if ($args.Count -ge 2) { $args[1] } else { $null }) 10
        if ($meta -lt 0) {
            [Console]::Error.WriteLine('erro: F deve ser inteiro entre 0 e 12')
            exit 2
        }
        Write-Linhas (Get-TextoCusto $meta)
    }
    'api' {
        $rota = 'resumo'
        if ($args.Count -ge 2) { $rota = [string]$args[1] }
        $meta = Read-Meta $(if ($args.Count -ge 3) { $args[2] } else { $null }) 10
        if ($meta -lt 0) {
            [Console]::Error.WriteLine('erro: F deve ser inteiro entre 0 e 12')
            exit 2
        }
        $json = Get-Api $rota $meta
        if ($null -eq $json) {
            [Console]::Error.WriteLine(('erro: rota desconhecida: {0}' -f $rota))
            exit 2
        }
        Write-Output $json
    }
    'testes' {
        $resultado = Invoke-Testes
        Write-Linhas $resultado.Linhas
        if ($resultado.Falhas -gt 0) { exit 1 }
    }
    default {
        [Console]::Error.WriteLine(('erro: comando desconhecido: {0}' -f $comando))
        foreach ($linha in (Get-Ajuda)) { [Console]::Error.WriteLine($linha) }
        exit 2
    }
}
