#!/bin/sh
# Testes de integração do ARA 387.
# Cada invocação sobe o pwsh, então o roteiro reaproveita a saída da
# demo para a maioria das conferências.
set -eu
cd "$(dirname "$0")/.."
falhas=0
total=0
conferir() {
    total=$((total + 1))
    if [ "$1" = "$2" ]; then
        :
    else
        falhas=$((falhas + 1))
        echo "FALHOU: $3 (esperado [$2], obtido [$1])"
    fi
}
contem() {
    total=$((total + 1))
    case "$1" in
        *"$2"*) : ;;
        *) falhas=$((falhas + 1)); echo "FALHOU: $3 não contém [$2]" ;;
    esac
}

conferir "$(./bin/ara387 --version)" "ARA 387 1.0.0" "versão"
demo=$(./bin/ara387 demo)
contem "$demo" "Fluxo maximo: 23 em 3 aumentos" "demo EK"
contem "$demo" "Fluxo maximo: 23 em 4 aumentos" "demo FF"
contem "$demo" "v1 -> v3: 12/12  SATURADA" "demo saturada"
contem "$demo" "S (alcancavel de s) = {s, v1, v2, v4}" "demo corte S"
contem "$demo" "Capacidade do corte: 12 + 7 + 4 = 23" "demo corte"
contem "$demo" "Enviadas 10 unidades, custo total 38" "demo custo"
contem "$demo" "emparelhamento maximo: 4 pares" "demo bipartido"
contem "$demo" "Sem frente nesta alocacao: Bruno" "demo sem par"
contem "$(./bin/ara387 custo 7)" "custo total 23" "custo 7"
contem "$(./bin/ara387 api custo 10)" '"custo_total":38' "api custo"
contem "$(./bin/ara387 api corte)" '"capacidade":23' "api corte"
contem "$(./bin/ara387 pagina)" "QUADRO DE VALVULAS" "página"
contem "$(./bin/ara387 ajuda)" "grafico" "ajuda"

# grafico.svg gerado pelo núcleo deve ser byte-idêntico ao versionado
tmp_grafico=$(mktemp)
tmp_testes=$(mktemp)
trap 'rm -f "$tmp_grafico" "$tmp_testes"' EXIT
./bin/ara387 grafico > "$tmp_grafico"
total=$((total + 1))
if ! cmp -s "$tmp_grafico" assets/grafico.svg; then
    falhas=$((falhas + 1)); echo "FALHOU: grafico.svg difere do gerado"
fi

# testes internos em PowerShell (135 verificações)
./bin/ara387 testes > "$tmp_testes"
contem "$(cat "$tmp_testes")" "135/135" "testes PowerShell"

echo "Integração: $((total - falhas))/$total passaram"
[ "$falhas" -eq 0 ]
