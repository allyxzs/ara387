#!/usr/bin/env python3
"""Gera assets/demo.gif e assets/print.png (820x460) da demo real.

Estilo: planta hidráulica de prédio antigo — papel vegetal com
quadriculado fino, tubulação azul (fria) e vermelha (quente), cotas,
carimbo no canto. Sem gradientes nem efeitos.
"""
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

RAIZ = Path(__file__).resolve().parent.parent
LARG, ALT = 820, 460
PAPEL = (238, 240, 226)
GRADE = (216, 220, 196)
TINTA = (38, 51, 42)
AZUL = (39, 75, 115)
VERMELHO = (163, 51, 39)
CINZA = (90, 102, 80)


def fonte(tamanho, negrito=False):
    nomes = [
        "/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf" if negrito
        else "/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
    ]
    for nome in nomes:
        try:
            return ImageFont.truetype(nome, tamanho)
        except OSError:
            continue
    return ImageFont.load_default()


def quadro(linhas, destaque=None):
    img = Image.new("RGB", (LARG, ALT), PAPEL)
    d = ImageDraw.Draw(img)
    for x in range(40, LARG, 40):
        d.line([x, 0, x, ALT], fill=GRADE, width=1)
    for y in range(40, ALT, 40):
        d.line([0, y, LARG, y], fill=GRADE, width=1)
    d.rectangle([14, 14, LARG - 15, ALT - 15], outline=(60, 74, 58), width=2)
    d.rectangle([22, 22, LARG - 23, ALT - 23], outline=(154, 165, 131), width=1)
    # tubulação azul no topo esquerdo, vermelha no topo direito
    d.line([36, 58, 150, 58], fill=AZUL, width=6)
    d.ellipse([28, 50, 44, 66], fill=(207, 224, 239), outline=TINTA, width=2)
    d.line([670, 58, 784, 58], fill=VERMELHO, width=6)
    d.ellipse([776, 50, 792, 66], fill=(240, 213, 207), outline=TINTA, width=2)
    d.text((LARG // 2, 44), "PLANTA HIDRAULICA - PRANCHA 387 - FLUXOS EM REDES",
           font=fonte(14, negrito=True), fill=TINTA, anchor="mm")
    # cota
    d.line([60, 72, LARG - 60, 72], fill=CINZA, width=1)
    d.line([60, 67, 60, 77], fill=CINZA, width=1)
    d.line([LARG - 60, 67, LARG - 60, 77], fill=CINZA, width=1)
    y = 92
    for i, linha in enumerate(linhas):
        if linha.startswith("PRANCHA"):
            cor = AZUL
        elif "SATURADA" in linha or "corte" in linha.lower():
            cor = VERMELHO
        else:
            cor = TINTA
        if i == destaque:
            cor = VERMELHO
        f = fonte(14, negrito=linha.startswith("PRANCHA"))
        d.text((48, y), linha, font=f, fill=cor)
        y += 23
        if y > ALT - 56:
            break
    # carimbo
    d.rectangle([LARG - 252, ALT - 52, LARG - 28, ALT - 24],
                fill=(247, 248, 236), outline=TINTA, width=1)
    d.line([LARG - 252, ALT - 38, LARG - 28, ALT - 38], fill=TINTA, width=1)
    d.text((LARG - 244, ALT - 49), "ARA 387 - POWERSHELL 7",
           font=fonte(10), fill=TINTA)
    d.text((LARG - 244, ALT - 35), "ESCALA 1:1   FOLHA 01/01",
           font=fonte(10), fill=TINTA)
    d.text((48, ALT - 40), "O gargalo manda no predio",
           font=fonte(13), fill=CINZA)
    return img


def main():
    demo = subprocess.run([str(RAIZ / "bin" / "ara387"), "demo"],
                          capture_output=True, text=True, check=True).stdout
    linhas = [l for l in demo.splitlines() if l.strip()]
    # print.png: primeira prancha (linhas iniciais da demo)
    quadro(linhas[:13]).save(RAIZ / "assets" / "print.png")
    # demo.gif: pranchas revelando as linhas, ~15 s no total
    paginas = [linhas[i:i + 13] for i in range(0, len(linhas), 13)]
    quadros = []
    for pagina in paginas:
        for corte in range(2, len(pagina) + 1, 2):
            quadros.append(quadro(pagina[:corte], destaque=corte - 1))
        quadros.append(quadro(pagina))
    duracao = max(300, 15000 // len(quadros))
    quadros[0].save(RAIZ / "assets" / "demo.gif", save_all=True,
                    append_images=quadros[1:], duration=duracao, loop=0)
    print(f"{len(quadros)} quadros, {duracao} ms cada, "
          f"total {len(quadros) * duracao / 1000:.1f} s, "
          f"{len(linhas)} linhas de demo")
    return 0


if __name__ == "__main__":
    sys.exit(main())
