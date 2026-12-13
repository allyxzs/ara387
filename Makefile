# Makefile do ARA 387 - Fluxos em redes em PowerShell.

.PHONY: build test demo grafico serve clean

build:
	./bin/ara387 --version

test:
	sh tests/testes.sh

demo:
	./bin/ara387 demo

grafico:
	./bin/ara387 grafico > assets/grafico.svg

serve:
	python3 src/web.py 3870

clean:
	rm -rf build
