"""Desenha o ícone do DeskOS (1024 px) em App/Assets.xcassets/AppIcon.appiconset/icone.png.

Uso: python -I ferramentas/icone.py
Fundo em degradê azul-violeta, um monitor branco com uma janela e a Dock.
Desenha 4x maior e reduz, para as bordas saírem lisas.
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFilter

E = 4
T = 1024 * E
SAIDA = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "App", "Assets.xcassets", "AppIcon.appiconset", "icone.png")


def degrade(tam, cima, baixo):
    img = Image.new("RGB", (1, tam))
    for y in range(tam):
        t = y / (tam - 1)
        img.putpixel((0, y), tuple(int(cima[i] + (baixo[i] - cima[i]) * t) for i in range(3)))
    return img.resize((tam, tam))


def r(v):
    return int(v * E)


fundo = degrade(T, (86, 132, 255), (92, 52, 226))
# brilho suave no alto, como vidro
brilho = Image.new("L", (T, T), 0)
ImageDraw.Draw(brilho).ellipse((r(-200), r(-620), r(1224), r(430)), fill=70)
brilho = brilho.filter(ImageFilter.GaussianBlur(r(90)))
fundo = Image.composite(Image.new("RGB", (T, T), (255, 255, 255)), fundo, brilho)

d = ImageDraw.Draw(fundo, "RGBA")

# sombra do monitor
sombra = Image.new("L", (T, T), 0)
ImageDraw.Draw(sombra).rounded_rectangle((r(196), r(262), r(828), r(688)), radius=r(64), fill=110)
sombra = sombra.filter(ImageFilter.GaussianBlur(r(36)))
fundo = Image.composite(Image.new("RGB", (T, T), (30, 20, 90)), fundo, sombra)
d = ImageDraw.Draw(fundo, "RGBA")

# monitor
d.rounded_rectangle((r(192), r(236), r(832), r(664)), radius=r(62), fill=(255, 255, 255, 255))
# tela (área de trabalho)
tela = (r(222), r(266), r(802), r(634))
mascara = Image.new("L", (T, T), 0)
ImageDraw.Draw(mascara).rounded_rectangle(tela, radius=r(36), fill=255)
papel = degrade(T, (40, 56, 140), (120, 70, 210))
fundo = Image.composite(papel, fundo, mascara)
d = ImageDraw.Draw(fundo, "RGBA")
# barra de menus
d.rounded_rectangle((r(222), r(266), r(802), r(300)), radius=r(36), fill=(255, 255, 255, 60))
d.rectangle((r(222), r(284), r(802), r(300)), fill=(255, 255, 255, 60))
# janela
d.rounded_rectangle((r(282), r(330), r(642), r(540)), radius=r(22), fill=(255, 255, 255, 235))
d.rounded_rectangle((r(282), r(330), r(642), r(370)), radius=r(22), fill=(232, 236, 248, 255))
d.rectangle((r(282), r(352), r(642), r(370)), fill=(232, 236, 248, 255))
for i, cor in enumerate([(255, 95, 87), (254, 188, 46), (40, 200, 64)]):
    x = r(306 + i * 26)
    d.ellipse((x, r(342), x + r(16), r(358)), fill=cor)
for i, larg in enumerate([250, 300, 210]):
    y = r(398 + i * 36)
    d.rounded_rectangle((r(310), y, r(310 + larg), y + r(16)), radius=r(8), fill=(200, 208, 230, 255))
# dock
d.rounded_rectangle((r(392), r(574), r(632), r(616)), radius=r(21), fill=(255, 255, 255, 90))
for i, cor in enumerate([(60, 150, 255), (82, 168, 245), (255, 204, 60), (255, 159, 10)]):
    x = r(406 + i * 56)
    d.rounded_rectangle((x, r(581), x + r(40), r(609)), radius=r(9), fill=cor)
# pé
d.polygon([(r(452), r(664)), (r(572), r(664)), (r(590), r(742)), (r(434), r(742))], fill=(255, 255, 255, 235))
d.rounded_rectangle((r(392), r(734), r(632), r(764)), radius=r(15), fill=(255, 255, 255, 255))

final = fundo.resize((1024, 1024), Image.LANCZOS)
final.save(SAIDA)
print("ok", os.path.abspath(SAIDA), file=sys.stderr)
