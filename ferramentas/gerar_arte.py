#!/usr/bin/env python3
"""Gera a arte ORIGINAL do mod (mapa em pergaminho, molduras, marcadores, brasões).

Nada aqui copia mapas oficiais: a geografia sai das coordenadas de `mapa.lua`
(quadro 0..100) e de alguns traços desenhados à mão abaixo (cordilheiras, rios,
florestas), tudo desenhado proceduralmente.

Uso:  python3 ferramentas/gerar_arte.py [--fontes /mnt/c/Windows/Fonts]
Saída: mod/arte/*.png e mod/scripts_modinstalled/internal/terra-media/mapa_arte.lua

Textos desenhados (nomes das regiões, mares, título) vêm dos catálogos de idioma do mod
(idiomas/<id>.lua): o mapa e o estandarte saem uma vez por idioma.
"""
import argparse
import glob
import hashlib
import io
import math
import os
import random
import re

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
from scipy import ndimage

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SAIDA_ARTE = os.path.join(RAIZ, 'mod', 'arte')
SAIDA_LUA = os.path.join(RAIZ, 'mod', 'scripts_modinstalled', 'internal', 'terra-media', 'mapa_arte.lua')
MAPA_LUA = os.path.join(RAIZ, 'mod', 'scripts_modinstalled', 'internal', 'terra-media', 'mapa.lua')
PASTA_IDIOMAS = os.path.join(RAIZ, 'mod', 'scripts_modinstalled', 'internal', 'terra-media', 'idiomas')
IDIOMAS = ['pt', 'en']

# pixels por célula do DF nas texturas (2x a célula 10x16 de uma tela 2560x1080)
CEL_W, CEL_H = 20, 32
SUPER = 2   # superamostragem (desenha em 2x e reduz)

# tamanhos do mapa (em células) e margem interna onde cabe o quadro 0..100
TAMANHOS = {
    'grande': dict(w=96, h=54, mx=3, my=2),
    'pequeno': dict(w=64, h=36, mx=2, my=1),
}

TINTA = (62, 38, 20)
TINTA_CLARA = (120, 84, 50)
PERGAMINHO = (226, 205, 158)
MAR = (150, 172, 168)
FLORESTA = (150, 160, 98)
FLORESTA_ESCURA = (98, 110, 70)
OURO = (214, 170, 60)
CINZA_MORDOR = (120, 100, 88)
AREIA = (222, 190, 120)

# ----------------------------------------------------------------------------- geografia (quadro 0..100)
COSTA_OESTE = [(0, 0), (5, 0), (4, 8), (5.5, 15), (4, 22), (6, 30), (5, 38), (7, 46), (10, 53), (12, 58),
               (16, 64), (20, 69), (25, 73), (29, 76), (34, 79), (39, 82), (43, 86.5), (48, 89), (53, 90.5),
               (57, 92), (60, 94), (61.5, 97), (62, 100), (0, 100)]
LAGOS = [  # (cx, cy, rx, ry, chave do nome no catálogo)
    (88, 40, 6.5, 4, 'arte.mar_rhun'),
    (84.5, 82.5, 5, 2.4, 'arte.mar_nurnen'),
    (70.6, 30.2, 0.9, 1.8, None),
    (58.5, 61.2, 0.8, 1.6, None),
]
CORDILHEIRAS = [  # (pontos, tamanho)
    ([(45, 11), (44.5, 18), (43.5, 25), (44, 31), (44.5, 37), (43.5, 43), (43, 49), (42.5, 54), (41.5, 58)], 1.0),
    ([(47.5, 14.5), (52, 15.5), (57, 16.5), (62, 16), (66.5, 15)], 0.85),
    ([(8, 11), (9, 17), (8.5, 23), (9.5, 29)], 0.85),
    ([(29, 75), (33, 73.5), (37, 72.5), (41, 72.8), (45, 73.5), (49, 74.5), (53, 75.2), (55.5, 75)], 0.95),
    ([(68.5, 67), (69, 71), (69.8, 75), (69.3, 80), (70, 85), (71.5, 90)], 0.95),
    ([(70.5, 66), (75, 66.8), (80, 66.3), (85, 66.8), (90, 67.8)], 0.95),
    ([(80.5, 20), (83, 19.4), (86, 19.8), (88, 21)], 0.7),
]
PICOS_ISOLADOS = [(72, 19.4, 1.5, 'erebor'), (79.2, 71.6, 1.2, 'orodruin')]
COLINAS = [(58, 58.8), (60.5, 58.2), (62, 60.6), (59.4, 62.6), (61.8, 63), (32.5, 30.5), (34, 31.6),
           (31, 32.4), (27, 46), (29, 47.3), (15, 21), (17.5, 20.5), (76, 58), (78, 59.5)]
FLORESTAS = [  # (polígono, cor, dourada)
    ([(57, 20), (62, 19), (66.5, 19.5), (67.5, 24), (66, 30), (67.5, 36), (66.5, 43), (63, 49.5), (58, 51),
      (55.5, 46), (56.5, 39), (56, 31), (56.5, 25)], 'escura', False),
    ([(43.5, 56.5), (47.5, 55.8), (50, 58.5), (49.3, 61.8), (45.5, 62.6), (43.6, 60)], 'normal', False),
    ([(48, 48.5), (51.5, 48.2), (52.8, 51), (51.5, 53.8), (48.5, 53.8), (47.3, 51)], 'normal', True),
    ([(18.5, 35.5), (21.5, 35), (22, 37.6), (19.3, 38.3)], 'normal', False),
    ([(62.8, 69.5), (65.5, 69), (66.8, 73), (66.2, 79.5), (63.5, 80.5), (62.6, 75)], 'normal', False),
    ([(25.5, 31), (28, 30.6), (28.3, 33), (26, 33.3)], 'normal', False),
    ([(53, 71), (55.6, 70.6), (56, 73), (53.4, 73.2)], 'normal', False),
]
RIOS = [  # (pontos, largura inicial, final)
    ([(52, 16), (53, 23), (54.3, 30), (53.8, 37), (53.4, 44), (53.6, 50), (55, 54.5), (57.4, 58), (58.4, 61),
      (59, 64.5), (60, 68), (60.6, 72), (61.2, 76.5), (61, 80.5), (60, 84), (60.8, 88), (59.6, 92)], 1.0, 3.2),
    ([(41, 60.5), (39.5, 65), (36, 70), (32, 74), (28.5, 76.5)], 0.8, 1.8),
    ([(48.5, 61), (51.5, 63.6), (55, 65.7), (58, 67), (60, 68)], 0.6, 1.3),
    ([(18, 20), (19, 27), (18.6, 33), (18, 40), (16, 48), (13.5, 55), (11.6, 58.5)], 0.7, 1.8),
    ([(36.5, 28), (34, 36), (32.5, 44), (28.5, 52), (22.5, 62), (18.6, 67.6)], 0.7, 2.0),
    ([(72.5, 24.5), (74.5, 29), (78, 34), (82, 37.5)], 0.6, 1.4),
    ([(84.5, 24.5), (86, 30), (86.6, 36)], 0.5, 1.1),
]
ESTRADAS = [
    [(10, 34), (14, 34), (19, 34.6), (24, 35), (30, 34.2), (37, 33)],          # Grande Estrada do Leste
    [(24, 35), (25, 42), (27, 50), (31, 57), (36, 63), (41, 66.5), (48, 67), (54, 70), (57, 78)],  # Estrada Norte-Sul
    [(43, 49), (46, 50.5), (50, 51)],
]
COLINAS_SOLTAS = [(12, 27), (22, 22), (29, 18), (35, 15), (26, 58), (31, 64), (74, 40), (80, 44), (70, 54),
                  (84, 56), (92, 60), (76, 30), (90, 30), (12, 47), (52, 26), (95, 46)]
BOSQUES_SOLTOS = [(30, 24), (13, 42), (33, 48), (75, 52), (88, 58), (22, 54), (35, 20), (93, 36)]
PANTANOS = [(65.5, 64.5, 3.4, 1.9)]
CINZAS = [(70.5, 67.5), (80, 67.5), (90, 68.5), (93, 76), (91, 86), (84, 91.5), (75, 91), (71, 86), (70, 76)]
DESERTO_Y = 88   # ao sul disso e a leste de x=63: deserto
PLANICIES_ROHAN = [(40, 62), (58, 63), (58, 71), (40, 71)]
ROTULOS_AREA = [  # (x, y, texto, tamanho relativo)
    (22, 42, 'ERIADOR', 1.25), (77, 47, 'RHOVANION', 1.15), (85.5, 75.5, 'MORDOR', 1.25),
    (24, 12, 'FORODWAITH', 0.9), (34, 60, 'ENEDWAITH', 0.9),
]
ROTULOS_MAR = [(13, 86, 'arte.grande_mar', 1.2), (49.5, 95, 'arte.baia_belfalas', 0.8)]   # chaves do catálogo

# ----------------------------------------------------------------------------- utilidades

ARQUIVOS = {}   # nome lógico -> arquivo gravado (com hash: o DFHack guarda texturas pelo caminho)


def salvar(img, base, **kw):
    buf = io.BytesIO()
    img.save(buf, 'PNG', **kw)
    dados = buf.getvalue()
    nome = f'{base}-{hashlib.md5(dados).hexdigest()[:8]}.png'
    for velho in glob.glob(os.path.join(SAIDA_ARTE, f'{base}-*.png')) + glob.glob(os.path.join(SAIDA_ARTE, f'{base}.png')):
        if os.path.basename(velho) != nome:
            os.remove(velho)
    open(os.path.join(SAIDA_ARTE, nome), 'wb').write(dados)
    ARQUIVOS[base] = nome
    return nome



CATALOGOS = {}   # idioma -> {chave: texto} (só entradas simples de uma linha)


def ler_catalogo(idioma):
    if idioma not in CATALOGOS:
        texto = open(os.path.join(PASTA_IDIOMAS, idioma + '.lua'), encoding='utf-8').read()
        CATALOGOS[idioma] = {m.group(1): m.group(2).replace("\\'", "'")
                             for m in re.finditer(r"\['([^']+)'\]\s*=\s*'((?:[^'\\]|\\.)*)',", texto)}
    return CATALOGOS[idioma]


def tr(chave, idioma):
    cat = ler_catalogo(idioma)
    return cat.get(chave) or ler_catalogo('pt')[chave]


def ler_regioes():
    texto = open(MAPA_LUA, encoding='utf-8').read()
    regs = []
    for m in re.finditer(r"\{id = '(\w+)', x = ([\d.]+), y = ([\d.]+), terreno = '(\w+)'\}", texto):
        regs.append(dict(id=m.group(1), x=float(m.group(2)), y=float(m.group(3)), terreno=m.group(4)))
    terr = {}
    bloco = re.search(r'TERRITORIOS_INICIAIS = \{(.*?)\n\}', texto, re.S).group(1)
    for m in re.finditer(r"(\w+) = \{([^}]*)\}", bloco):
        for rid in re.findall(r"'(\w+)'", m.group(2)):
            terr[rid] = m.group(1)
    return regs, terr


class Quadro:
    """Converte coordenadas do quadro 0..100 em pixels (e células) para um tamanho de mapa."""

    def __init__(self, t, escala):
        self.wc, self.hc, self.mx, self.my = t['w'], t['h'], t['mx'], t['my']
        self.cw, self.ch = CEL_W * escala, CEL_H * escala
        self.W, self.H = self.wc * self.cw, self.hc * self.ch
        self.esc = escala

    def cel(self, x, y):   # célula (float) — a MESMA fórmula fica em mapa_arte.lua
        return (self.mx + x / 100 * (self.wc - 2 * self.mx), self.my + y / 100 * (self.hc - 2 * self.my))

    def px(self, x, y):
        cx, cy = self.cel(x, y)
        return cx * self.cw, cy * self.ch

    def u(self, d):   # tamanho em pixels de "d" unidades do quadro (média dos eixos)
        sx = (self.wc - 2 * self.mx) * self.cw / 100
        sy = (self.hc - 2 * self.my) * self.ch / 100
        return d * (sx + sy) / 2


def ruido(w, h, escala, semente, oitavas=4):
    rng = np.random.default_rng(semente)
    total = np.zeros((h, w), np.float32)
    amp, soma = 1.0, 0.0
    for o in range(oitavas):
        gw, gh = max(2, int(w / escala) + 2), max(2, int(h / escala) + 2)
        grade = Image.fromarray((rng.random((gh, gw)) * 255).astype(np.uint8))
        camada = np.asarray(grade.resize((w, h), Image.BICUBIC), np.float32) / 255
        total += camada * amp
        soma += amp
        amp *= 0.5
        escala /= 2
    return total / soma


def suavizar_linha(pts, passos=8, rng=None, tremor=0.0):
    """Catmull-Rom + tremor perpendicular (traço à mão)."""
    if len(pts) < 2:
        return pts
    ext = [pts[0]] + pts + [pts[-1]]
    saida = []
    for i in range(1, len(ext) - 2):
        p0, p1, p2, p3 = ext[i - 1], ext[i], ext[i + 1], ext[i + 2]
        for s in range(passos):
            t = s / passos
            t2, t3 = t * t, t * t * t
            x = 0.5 * ((2 * p1[0]) + (-p0[0] + p2[0]) * t + (2 * p0[0] - 5 * p1[0] + 4 * p2[0] - p3[0]) * t2
                       + (-p0[0] + 3 * p1[0] - 3 * p2[0] + p3[0]) * t3)
            y = 0.5 * ((2 * p1[1]) + (-p0[1] + p2[1]) * t + (2 * p0[1] - 5 * p1[1] + 4 * p2[1] - p3[1]) * t2
                       + (-p0[1] + 3 * p1[1] - 3 * p2[1] + p3[1]) * t3)
            saida.append((x, y))
    saida.append(pts[-1])
    if rng and tremor:
        saida = [(x + rng.uniform(-tremor, tremor), y + rng.uniform(-tremor, tremor)) for x, y in saida]
    return saida


def pontos_na_linha(pts, espaco):
    """Pontos igualmente espaçados ao longo de uma polilinha."""
    saida, resto = [], 0.0
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        seg = math.hypot(x1 - x0, y1 - y0)
        d = resto
        while d < seg:
            t = d / seg
            saida.append((x0 + (x1 - x0) * t, y0 + (y1 - y0) * t))
            d += espaco
        resto = d - seg
    return saida


def dentro(pt, poli):
    x, y = pt
    c = False
    for (x0, y0), (x1, y1) in zip(poli, poli[1:] + poli[:1]):
        if (y0 > y) != (y1 > y) and x < (x1 - x0) * (y - y0) / (y1 - y0) + x0:
            c = not c
    return c


def misturar(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


# ----------------------------------------------------------------------------- desenho do mapa

class Fontes:
    def __init__(self, pasta):
        def f(nome):
            caminho = os.path.join(pasta, nome)
            if not os.path.exists(caminho):
                raise SystemExit(f'fonte não encontrada: {caminho} (use --fontes)')
            return caminho
        self.normal = f('pala.ttf')
        self.negrito = f('palab.ttf')
        self.italico = f('palai.ttf')

    def obter(self, tipo, tam):
        return ImageFont.truetype(getattr(self, tipo), max(6, int(tam)))


def desenhar_montanha(d, x, y, tam, rng, escuro=False):
    """Pico em estilo de gravura: contorno, lado esquerdo claro, lado direito hachurado."""
    h = tam * rng.uniform(0.9, 1.2)
    w = tam * rng.uniform(0.75, 1.0)
    topo = (x + rng.uniform(-0.08, 0.08) * w, y - h)
    esq, dir_ = (x - w, y), (x + w, y)
    meio = (x + w * 0.15, y - h * 0.25)
    base = (90, 74, 56) if escuro else (205, 182, 140)
    sombra = (60, 48, 38) if escuro else (168, 140, 100)
    d.polygon([esq, topo, dir_], fill=base)
    d.polygon([topo, dir_, meio], fill=sombra)
    lw = max(1, int(tam / 9))
    # hachuras do lado da sombra
    n = max(3, int(h / (lw * 3)))
    for i in range(1, n):
        t = i / n
        ax, ay = topo[0] + (dir_[0] - topo[0]) * t, topo[1] + (dir_[1] - topo[1]) * t
        bx, by = topo[0] + (meio[0] - topo[0]) * t, topo[1] + (meio[1] - topo[1]) * t
        d.line([(ax, ay), (bx + (ax - bx) * 0.3, by + (ay - by) * 0.3)], fill=TINTA_CLARA, width=max(1, lw // 2))
    d.line([esq, topo, dir_], fill=TINTA, width=lw, joint='curve')
    d.line([topo, (topo[0] + w * 0.1, topo[1] + h * 0.35), meio], fill=TINTA, width=max(1, lw // 2))


def desenhar_colina(d, x, y, tam):
    lw = max(1, int(tam / 8))
    d.arc([x - tam, y - tam * 0.7, x + tam, y + tam * 0.7], 200, 340, fill=TINTA, width=lw)
    for i in range(3):
        xx = x + tam * (0.15 + i * 0.22)
        d.line([(xx, y - tam * 0.45 + i * tam * 0.1), (xx + tam * 0.1, y - tam * 0.1)], fill=TINTA_CLARA,
               width=max(1, lw // 2))


def desenhar_arvore(d, x, y, tam, rng, cor, dourada=False):
    copa = misturar(cor, PERGAMINHO, rng.uniform(0.0, 0.25))
    if dourada:
        copa = misturar((214, 178, 70), PERGAMINHO, rng.uniform(0.0, 0.2))
    r = tam * rng.uniform(0.85, 1.1)
    lw = max(1, int(tam / 7))
    d.line([(x, y), (x, y - r * 0.6)], fill=TINTA, width=lw)
    d.ellipse([x - r * 0.7, y - r * 1.9, x + r * 0.7, y - r * 0.5], fill=copa, outline=TINTA, width=lw)
    d.arc([x - r * 0.45, y - r * 1.6, x + r * 0.3, y - r * 0.8], 100, 200, fill=TINTA_CLARA, width=max(1, lw // 2))


def desenhar_tufo(d, x, y, tam, cor=TINTA_CLARA):
    lw = max(1, int(tam / 6))
    for dx in (-0.5, 0, 0.5):
        d.line([(x + dx * tam * 0.6, y), (x + dx * tam, y - tam * (0.9 if dx == 0 else 0.6))], fill=cor, width=lw)


def desenhar_vulcao(d, x, y, tam):
    w, h = tam * 1.1, tam * 1.2
    d.polygon([(x - w, y), (x - w * 0.25, y - h), (x + w * 0.25, y - h), (x + w, y)], fill=(80, 60, 50))
    d.line([(x - w, y), (x - w * 0.25, y - h), (x + w * 0.25, y - h), (x + w, y)], fill=TINTA,
           width=max(1, int(tam / 8)))
    d.ellipse([x - w * 0.3, y - h * 1.12, x + w * 0.3, y - h * 0.92], fill=(200, 60, 30))
    for i in range(3):   # fumaça
        r = tam * (0.25 + i * 0.12)
        cx, cy = x + tam * (0.1 + i * 0.35), y - h * (1.35 + i * 0.35)
        d.ellipse([cx - r, cy - r, cx + r, cy + r], outline=(90, 80, 75), width=max(1, int(tam / 12)))


def rosa_dos_ventos(d, x, y, r, fonte):
    lw = max(1, int(r / 25))
    d.ellipse([x - r * 0.62, y - r * 0.62, x + r * 0.62, y + r * 0.62], outline=TINTA, width=lw)
    d.ellipse([x - r * 0.52, y - r * 0.52, x + r * 0.52, y + r * 0.52], outline=TINTA_CLARA, width=lw)
    for ang, comp in [(0, 1), (90, 1), (180, 1), (270, 1), (45, 0.55), (135, 0.55), (225, 0.55), (315, 0.55)]:
        a = math.radians(ang - 90)
        ponta = (x + math.cos(a) * r * comp, y + math.sin(a) * r * comp)
        l1 = (x + math.cos(a + math.pi / 2) * r * 0.12, y + math.sin(a + math.pi / 2) * r * 0.12)
        l2 = (x + math.cos(a - math.pi / 2) * r * 0.12, y + math.sin(a - math.pi / 2) * r * 0.12)
        d.polygon([ponta, l1, (x, y)], fill=TINTA)
        d.polygon([ponta, l2, (x, y)], fill=(230, 214, 172))
        d.line([l1, ponta, l2], fill=TINTA, width=lw)
    bb = d.textbbox((0, 0), 'N', font=fonte)
    d.text((x - (bb[2] - bb[0]) / 2, y - r * 1.05 - (bb[3] - bb[1]) - bb[1]), 'N', font=fonte, fill=TINTA)


def texto_espacado(d, x, y, txt, fonte, cor, espaco, contorno=None, sw=0):
    larg = sum(d.textlength(c, font=fonte) for c in txt) + espaco * (len(txt) - 1)
    cx = x - larg / 2
    for c in txt:
        d.text((cx, y), c, font=fonte, fill=cor, anchor='lm', stroke_width=sw, stroke_fill=contorno)
        cx += d.textlength(c, font=fonte) + espaco


def gerar_mapa(nome, tam, regioes, fontes, idioma, semente=1937):
    q = Quadro(tam, SUPER)
    rng = random.Random(semente)
    W, H = q.W, q.H

    # --- pergaminho
    n1 = ruido(W, H, W / 6, semente)
    n2 = ruido(W, H, W / 40, semente + 1, 3)
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    vinheta = np.sqrt(((xx / W - 0.5) * 2) ** 2 * 0.9 + ((yy / H - 0.5) * 2) ** 2 * 0.9)
    vinheta = np.clip(vinheta - 0.55, 0, 1) ** 1.6
    brilho = 1.0 + (n1 - 0.5) * 0.16 + (n2 - 0.5) * 0.06 - vinheta * 0.55
    base = np.array(PERGAMINHO, np.float32)[None, None, :] * brilho[..., None]

    # --- terra x mar (máscara)
    mascara = Image.new('L', (W, H), 255)
    dm = ImageDraw.Draw(mascara)
    costa = suavizar_linha([(x, y) for x, y in COSTA_OESTE[1:-1]], 10)
    costa_px = [q.px(x, y) for x, y in costa]
    # tremor fractal na costa
    nc = ruido(len(costa_px) + 2, 2, 6, semente + 7, 4)[0]
    nf = ruido(len(costa_px) + 2, 2, 1.5, semente + 8, 2)[0]
    costa_px = [(x + (nc[i] - 0.5) * q.u(3.0) + (nf[i] - 0.5) * q.u(0.9), y) for i, (x, y) in enumerate(costa_px)]
    dm.polygon([q.px(0, -5)] + [q.px(-5, -5)] + [q.px(-5, 105)] + [q.px(62, 105)] + costa_px[::-1], fill=0)
    for cx, cy, rx, ry, _ in LAGOS:
        pts = []
        fases = [rng.uniform(0, 6.3) for _ in range(3)]
        for i in range(96):
            a = 2 * math.pi * i / 96
            k = 1 + 0.08 * math.sin(2 * a + fases[0]) + 0.05 * math.sin(3 * a + fases[1]) \
                + 0.03 * math.sin(5 * a + fases[2])
            pts.append(q.px(cx + math.cos(a) * rx * k, cy + math.sin(a) * ry * k))
        dm.polygon(pts, fill=0)
    terra = np.asarray(mascara, np.float32) / 255
    terra = (np.asarray(Image.fromarray((terra * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(q.esc)),
                        np.float32) / 255 > 0.5).astype(np.float32)

    # mar: tom + linhas de onda paralelas à costa
    dist_mar = ndimage.distance_transform_edt(1 - terra)
    cor_mar = np.array(MAR, np.float32)
    agua = (1 - terra)[..., None]
    sombra_costa = np.clip(1 - dist_mar / q.u(6), 0, 1)[..., None]
    mar_cor = base * 0.35 + cor_mar * 0.65 * brilho[..., None] - sombra_costa * 18
    img = base * (1 - agua) + mar_cor * agua
    passo = q.u(0.9)
    for k in range(1, 5):
        faixa = np.abs(dist_mar - k * passo) < q.esc * (1.1 - k * 0.15)
        img[faixa] = img[faixa] * 0.75 + np.array(TINTA_CLARA, np.float32) * 0.25 * (1.2 - k * 0.2)

    # lavagens de cor (floresta, cinzas, deserto, planície)
    lav = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    dl = ImageDraw.Draw(lav)
    for poli, tipo, dourada in FLORESTAS:
        cor = (196, 170, 80) if dourada else (FLORESTA_ESCURA if tipo == 'escura' else FLORESTA)
        dl.polygon([q.px(*p) for p in suavizar_linha(poli + poli[:1], 6)], fill=cor + (95,))
    dl.polygon([q.px(*p) for p in suavizar_linha(CINZAS + CINZAS[:1], 8)], fill=CINZA_MORDOR + (120,))
    dl.polygon([q.px(63, DESERTO_Y), q.px(100, DESERTO_Y - 3), q.px(100, 100), q.px(62, 100)], fill=AREIA + (80,))
    dl.polygon([q.px(*p) for p in PLANICIES_ROHAN], fill=(200, 200, 120, 40))
    lav = lav.filter(ImageFilter.GaussianBlur(q.u(1.6)))
    la = np.asarray(lav, np.float32)
    alfa = la[..., 3:4] / 255 * terra[..., None]
    img = img * (1 - alfa) + la[..., :3] * alfa

    im = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8), 'RGB')
    d = ImageDraw.Draw(im)

    # contorno da costa e dos lagos (tinta)
    bordas = terra - ndimage.binary_erosion(terra, iterations=max(1, int(q.esc * 1.2))).astype(np.float32)
    ys, xs = np.nonzero(bordas)
    arr = np.asarray(im).copy()
    arr[ys, xs] = TINTA
    im = Image.fromarray(arr)
    d = ImageDraw.Draw(im)

    # rios (antes dos símbolos)
    for pts, l0, l1 in RIOS:
        linha = [q.px(*p) for p in suavizar_linha(pts, 10, rng, 0.15)]
        n = len(linha)
        for i in range(n - 1):
            lw = q.u(0.12) * (l0 + (l1 - l0) * i / n)
            d.line([linha[i], linha[i + 1]], fill=(70, 90, 110), width=max(1, int(lw)))

    # estradas (tracejado vermelho-tinta)
    for pts in ESTRADAS:
        linha = [q.px(*p) for p in suavizar_linha(pts, 10)]
        for i, (a, b) in enumerate(zip(linha, linha[1:])):
            if i % 3 != 2:
                d.line([a, b], fill=(140, 50, 35), width=max(1, int(q.u(0.12))))

    # pântanos
    for cx, cy, rx, ry in PANTANOS:
        for _ in range(int(60 * rx * ry / 6)):
            a, r = rng.uniform(0, 2 * math.pi), math.sqrt(rng.random())
            x, y = q.px(cx + math.cos(a) * rx * r, cy + math.sin(a) * ry * r)
            desenhar_tufo(d, x, y, q.u(0.6), (70, 80, 60))
            d.line([(x - q.u(0.5), y + q.u(0.12)), (x + q.u(0.5), y + q.u(0.12))], fill=(80, 100, 110),
                   width=max(1, int(q.u(0.06))))

    # deserto: pontilhado e dunas
    for _ in range(int(W * H / (q.u(1) ** 2) * 0.004)):
        x, y = rng.uniform(63, 99), rng.uniform(DESERTO_Y + 1, 99)
        if y < DESERTO_Y + (x - 63) * -0.08:
            continue
        px, py = q.px(x, y)
        if rng.random() < 0.15:
            d.arc([px - q.u(1.2), py - q.u(0.5), px + q.u(1.2), py + q.u(0.5)], 200, 340, fill=TINTA_CLARA,
                  width=max(1, int(q.u(0.07))))
        else:
            r = q.u(0.06)
            d.ellipse([px - r, py - r, px + r, py + r], fill=TINTA_CLARA)

    # cinzas de Mordor: pontilhado
    for _ in range(500):
        x, y = rng.uniform(70, 92), rng.uniform(67, 91)
        if dentro((x, y), CINZAS):
            px, py = q.px(x, y)
            r = q.u(0.07)
            d.ellipse([px - r, py - r, px + r, py + r], fill=(70, 56, 50))

    # planícies (tufos esparsos)
    for _ in range(60):
        x, y = rng.uniform(40, 58), rng.uniform(62.5, 71)
        if dentro((x, y), PLANICIES_ROHAN):
            desenhar_tufo(d, *q.px(x, y), q.u(0.45))

    # símbolos ordenados por y (o de baixo cobre o de cima)
    simbolos = []
    for pts, fator in CORDILHEIRAS:
        linha = suavizar_linha(pts, 8)
        for (x, y) in pontos_na_linha(linha, 1.7 * fator):
            jx, jy = rng.uniform(-0.8, 0.8), rng.uniform(-0.7, 0.7)
            simbolos.append(('m', x + jx, y + jy, 1.6 * fator * rng.uniform(0.75, 1.25)))
            if rng.random() < 0.6:
                simbolos.append(('m', x + jx + rng.uniform(-1.6, 1.6), y + jy + rng.uniform(0.4, 1.4),
                                 1.0 * fator * rng.uniform(0.8, 1.1)))
    for x, y, t, tipo in PICOS_ISOLADOS:
        simbolos.append(('v' if tipo == 'orodruin' else 'm', x, y, t * 1.5))
    for x, y in COLINAS:
        simbolos.append(('c', x, y, 1.0))
    for x, y in COLINAS_SOLTAS:
        for k in range(rng.randint(1, 3)):
            simbolos.append(('c', x + rng.uniform(-1.5, 1.5), y + rng.uniform(-0.8, 0.8), rng.uniform(0.7, 0.95)))
    for x, y in BOSQUES_SOLTOS:
        for k in range(rng.randint(2, 5)):
            simbolos.append(('a', x + rng.uniform(-1.4, 1.4), y + rng.uniform(-0.8, 0.8), 0.65, 'normal', False))
    for poli, tipo, dourada in FLORESTAS:
        xs_ = [p[0] for p in poli]
        ys_ = [p[1] for p in poli]
        passo_f = 1.35
        y = min(ys_)
        lin = 0
        while y < max(ys_):
            x = min(xs_) + (passo_f / 2 if lin % 2 else 0)
            while x < max(xs_):
                px_, py_ = x + rng.uniform(-0.35, 0.35), y + rng.uniform(-0.3, 0.3)
                if dentro((px_, py_), poli):
                    simbolos.append(('a', px_, py_ + 1.0, 0.75, tipo, dourada))
                x += passo_f
            y += passo_f * 0.8
            lin += 1
    simbolos.sort(key=lambda s: s[2])
    for s in simbolos:
        px, py = q.px(s[1], s[2])
        if s[0] == 'm':
            escuro = dentro((s[1], s[2] - 1), CINZAS) or s[1] > 68 and 64 < s[2] < 92
            desenhar_montanha(d, px, py, q.u(s[3]), rng, escuro)
        elif s[0] == 'v':
            desenhar_vulcao(d, px, py, q.u(s[3]))
        elif s[0] == 'c':
            desenhar_colina(d, px, py, q.u(s[3]))
        else:
            cor = FLORESTA_ESCURA if s[4] == 'escura' else FLORESTA
            desenhar_arvore(d, px, py, q.u(s[3]), rng, cor, s[5])

    # rótulos de área e de mar
    fa = fontes.obter('italico', q.u(1.7))
    for x, y, txt, k in ROTULOS_AREA:
        f = fontes.obter('normal', q.u(1.55 * k))
        texto_espacado(d, *q.px(x, y), txt, f, (110, 76, 44), q.u(0.55 * k), PERGAMINHO, max(1, int(q.esc)))
    for x, y, chave, k in ROTULOS_MAR:
        f = fontes.obter('italico', q.u(1.7 * k))
        texto_espacado(d, *q.px(x, y), tr(chave, idioma), f, (60, 80, 92), q.u(0.25 * k))
    for cx, cy, rx, ry, chave_lago in LAGOS:
        if chave_lago:
            f = fontes.obter('italico', q.u(1.05))
            texto_espacado(d, *q.px(cx, cy), tr(chave_lago, idioma), f, (50, 70, 84), q.u(0.05))

    # rótulos das regiões (abaixo do marcador; evita colisões)
    ocupado = []
    for r in regioes:
        cx, cy = q.cel(r['x'], r['y'])
        ix, iy = int(cx), int(cy)
        ocupado.append((ix * q.cw - q.cw * 0.3, iy * q.ch - q.ch * 0.1, (ix + 1.3) * q.cw, (iy + 1.1) * q.ch))
    f_reg = fontes.obter('negrito', q.ch * 0.62)

    def colide(bb):
        for o in ocupado:
            if bb[0] < o[2] and bb[2] > o[0] and bb[1] < o[3] and bb[3] > o[1]:
                return True
        return bb[0] < q.cw or bb[2] > W - q.cw or bb[1] < q.ch * 0.6 or bb[3] > H - q.ch * 0.6

    for r in regioes:
        cx, cy = q.cel(r['x'], r['y'])
        mx_, my_ = (int(cx) + 0.5) * q.cw, (int(cy) + 0.5) * q.ch
        nome_r = tr('regiao.' + r['id'], idioma)
        tl = d.textlength(nome_r, font=f_reg)
        alt = q.ch * 0.75
        opcoes = [(mx_ - tl / 2, my_ + q.ch * 0.55), (mx_ - tl / 2, my_ - q.ch * 0.55 - alt),
                  (mx_ + q.cw * 0.8, my_ - alt / 2), (mx_ - q.cw * 0.8 - tl, my_ - alt / 2),
                  (mx_ - tl / 2, my_ + q.ch * 1.3), (mx_ - tl / 2, my_ - q.ch * 1.3 - alt)]
        for ox, oy in opcoes:
            bb = (ox - 4, oy, ox + tl + 4, oy + alt)
            if not colide(bb):
                break
        ocupado.append(bb)
        d.text((ox, oy + alt / 2), nome_r, font=f_reg, fill=TINTA, anchor='lm',
               stroke_width=max(3, int(q.esc * 2.5)), stroke_fill=(236, 220, 180))

    # rosa dos ventos e cartela do título
    rosa_dos_ventos(d, *q.px(30, 92), q.u(4.2), fontes.obter('negrito', q.u(1.8)))
    tx, ty = q.px(15, 4.2)
    ft = fontes.obter('negrito', q.u(2.6))
    fs = fontes.obter('italico', q.u(1.5))
    titulo, subtitulo = tr('arte.titulo', idioma), tr('arte.subtitulo', idioma)
    larg = max(d.textlength(titulo, font=ft), d.textlength(subtitulo, font=fs)) + q.u(4)
    cart = [tx - larg / 2, ty - q.u(2.6), tx + larg / 2, ty + q.u(3.0)]
    d.rounded_rectangle(cart, radius=q.u(0.8), fill=(234, 216, 172), outline=TINTA, width=max(2, int(q.esc * 1.5)))
    d.rounded_rectangle([cart[0] + q.u(0.5), cart[1] + q.u(0.5), cart[2] - q.u(0.5), cart[3] - q.u(0.5)],
                        radius=q.u(0.6), outline=TINTA_CLARA, width=max(1, int(q.esc)))
    d.text((tx, ty - q.u(0.6)), titulo, font=ft, fill=(120, 30, 20), anchor='mm')
    d.text((tx, ty + q.u(1.7)), subtitulo, font=fs, fill=TINTA, anchor='mm')

    # moldura: filete duplo e cantoneiras
    m1, m2 = q.cw * 0.35, q.cw * 0.6
    lw = max(2, int(q.esc * 2))
    d.rectangle([m1, m1, W - m1, H - m1], outline=TINTA, width=lw)
    d.rectangle([m2, m2, W - m2, H - m2], outline=TINTA_CLARA, width=max(1, lw // 2))
    for cx, cy in [(m1, m1), (W - m1, m1), (m1, H - m1), (W - m1, H - m1)]:
        r = q.cw * 0.45
        d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(150, 40, 30), outline=TINTA, width=lw)

    # textura leve de tinta/papel por cima
    grao = (ruido(W, H, 3, semente + 9, 2) - 0.5) * 14
    arr = np.asarray(im, np.float32) + grao[..., None]
    im = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8))

    final = im.resize((tam['w'] * CEL_W, tam['h'] * CEL_H), Image.LANCZOS)
    # paleta de 256 cores com pontilhado: ~40% menor e sem diferença visível no pergaminho
    final = final.quantize(256, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.FLOYDSTEINBERG)
    salvar(final, f'mapa_{nome}_{idioma}', optimize=True)

    # máscara por célula: '.' mar, letra = região mais próxima em terra (para tingir territórios)
    terra_red = np.asarray(Image.fromarray((terra * 255).astype(np.uint8)).resize(
        (tam['w'], tam['h']), Image.BOX), np.float32) / 255
    linhas = []
    for cy in range(tam['h']):
        lin = ''
        for cx in range(tam['w']):
            if terra_red[cy, cx] < 0.5 or cx < 1 or cy < 1 or cx >= tam['w'] - 1 or cy >= tam['h'] - 1:
                lin += '.'
                continue
            melhor, idx = None, None
            for i, r in enumerate(regioes):
                rx, ry = q.cel(r['x'], r['y'])
                dd = math.hypot((rx - cx - 0.5) * CEL_W, (ry - cy - 0.5) * CEL_H)
                if melhor is None or dd < melhor:
                    melhor, idx = dd, i
            alcance = 8.0 * (CEL_W + CEL_H) / 2
            lin += chr(ord('A') + idx) if melhor <= alcance else '.'
        linhas.append(lin)
    return linhas


# ----------------------------------------------------------------------------- moldura e marcadores

def gerar_moldura():
    """Atlas 7x3 no formato das molduras do DFHack (índices 1..21), 16x24 px por peça."""
    tw, th = 16, 24
    im = Image.new('RGBA', (tw * 7, th * 3), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    escuro, bronze, ouro, brilho = (40, 26, 16, 255), (128, 84, 40, 255), (200, 150, 60, 255), (240, 200, 110, 255)
    fundo = (18, 12, 8, 255)

    def peca(i):
        c, l = (i - 1) % 7, (i - 1) // 7
        return c * tw, l * th

    def barra_h(x, y, comp=tw):
        d.rectangle([x, y + th // 2 - 5, x + comp - 1, y + th // 2 + 4], fill=escuro)
        d.rectangle([x, y + th // 2 - 4, x + comp - 1, y + th // 2 - 3], fill=ouro)
        d.rectangle([x, y + th // 2 - 1, x + comp - 1, y + th // 2], fill=bronze)
        d.rectangle([x, y + th // 2 + 2, x + comp - 1, y + th // 2 + 3], fill=ouro)

    def barra_v(x, y, comp=th):
        d.rectangle([x + tw // 2 - 5, y, x + tw // 2 + 4, y + comp - 1], fill=escuro)
        d.rectangle([x + tw // 2 - 4, y, x + tw // 2 - 3, y + comp - 1], fill=ouro)
        d.rectangle([x + tw // 2 - 1, y, x + tw // 2, y + comp - 1], fill=bronze)
        d.rectangle([x + tw // 2 + 2, y, x + tw // 2 + 3, y + comp - 1], fill=ouro)

    def fundo_peca(i):
        x, y = peca(i)
        d.rectangle([x, y, x + tw - 1, y + th - 1], fill=fundo)
        return x, y

    def meia_h(x, y, lado):   # lado: -1 esquerda, +1 direita
        if lado < 0:
            barra_h(x, y, tw // 2 + 1)
        else:
            barra_h(x + tw // 2 - 1, y, tw - tw // 2 + 1)

    def meia_v(x, y, lado):
        if lado < 0:
            barra_v(x, y, th // 2 + 1)
        else:
            barra_v(x, y + th // 2 - 1, th - th // 2 + 1)

    def joia(x, y, cor=(170, 40, 30, 255)):
        cx, cy = x + tw // 2, y + th // 2
        d.polygon([(cx, cy - 7), (cx + 6, cy), (cx, cy + 7), (cx - 6, cy)], fill=escuro)
        d.polygon([(cx, cy - 6), (cx + 5, cy), (cx, cy + 6), (cx - 5, cy)], fill=ouro)
        d.polygon([(cx, cy - 3), (cx + 2, cy), (cx, cy + 3), (cx - 2, cy)], fill=cor)
        d.point([(cx - 1, cy - 4)], fill=brilho)

    # cantos externos (1 lt, 3 rt, 15 lb, 17 rb)
    for i, (h, v) in {1: (1, 1), 3: (-1, 1), 15: (1, -1), 17: (-1, -1)}.items():
        x, y = fundo_peca(i)
        meia_h(x, y, h)
        meia_v(x, y, v)
        joia(x, y)
    for i in (2, 16, 6):
        x, y = fundo_peca(i)
        barra_h(x, y)
    for i in (8, 10, 5):
        x, y = fundo_peca(i)
        barra_v(x, y)
    # cruz e junções
    x, y = fundo_peca(4)
    barra_h(x, y)
    barra_v(x, y)
    joia(x, y, (40, 100, 160, 255))
    for i, (hs, vs) in {11: ((-1, 1), (1,)), 21: ((-1, 1), (1,)), 12: ((-1, 1), (-1,)), 20: ((-1, 1), (-1,)),
                        13: ((1,), (-1, 1)), 19: ((1,), (-1, 1)), 14: ((-1,), (-1, 1)), 18: ((-1,), (-1, 1))}.items():
        x, y = fundo_peca(i)
        for h in hs:
            meia_h(x, y, h)
        for v in vs:
            meia_v(x, y, v)
    x, y = fundo_peca(9)   # interior (não usado)
    salvar(im, 'moldura')


CORES_REINO = {
    'erebor': ((150, 40, 30), (230, 180, 60)),      # vermelho e ouro
    'gondor': ((25, 25, 35), (235, 235, 240)),      # negro e prata
    'lothlorien': ((40, 110, 70), (235, 210, 110)), # verde e ouro claro
    'mordor': ((30, 20, 18), (220, 50, 20)),        # negro e fogo
    None: ((150, 135, 110), (230, 220, 190)),
}


def desenhar_escudo(d, x0, y0, w, h, reino, emblema=True):
    campo, metal = CORES_REINO[reino]
    lw = max(1, int(w / 10))
    pts = [(x0 + w * 0.08, y0 + h * 0.06), (x0 + w * 0.92, y0 + h * 0.06), (x0 + w * 0.92, y0 + h * 0.5),
           (x0 + w * 0.5, y0 + h * 0.96), (x0 + w * 0.08, y0 + h * 0.5)]
    d.polygon(pts, fill=campo + (255,), outline=(20, 12, 6, 255))
    if lw > 1:
        d.line(pts + pts[:1], fill=metal + (255,), width=lw)
    if not emblema:
        return
    cx, cy = x0 + w / 2, y0 + h * 0.43
    s = w * 0.3
    m = metal + (255,)
    if reino == 'erebor':        # montanha com coroa
        d.polygon([(cx - s, cy + s * 0.8), (cx, cy - s * 0.6), (cx + s, cy + s * 0.8)], fill=m)
        d.polygon([(cx - s * 0.5, cy - s * 0.75), (cx - s * 0.25, cy - s * 1.1), (cx, cy - s * 0.85),
                   (cx + s * 0.25, cy - s * 1.1), (cx + s * 0.5, cy - s * 0.75)], fill=m)
    elif reino == 'gondor':      # árvore branca e estrelas
        d.line([(cx, cy + s * 0.9), (cx, cy - s * 0.6)], fill=m, width=max(1, int(s / 4)))
        for k in (-1, 1):
            d.line([(cx, cy - s * 0.1), (cx + k * s * 0.7, cy - s * 0.7)], fill=m, width=max(1, int(s / 6)))
            d.line([(cx, cy + s * 0.3), (cx + k * s * 0.6, cy - s * 0.1)], fill=m, width=max(1, int(s / 6)))
        r = max(1, s * 0.12)
        for k in (-1, 0, 1):
            d.ellipse([cx + k * s * 0.6 - r, cy - s * 1.05 - r, cx + k * s * 0.6 + r, cy - s * 1.05 + r], fill=m)
    elif reino == 'lothlorien':  # folha
        d.ellipse([cx - s * 0.55, cy - s, cx + s * 0.55, cy + s * 0.8], fill=m)
        d.line([(cx, cy - s * 0.8), (cx, cy + s * 1.0)], fill=campo + (255,), width=max(1, int(s / 6)))
    elif reino == 'mordor':      # olho em chamas
        d.ellipse([cx - s, cy - s * 0.5, cx + s, cy + s * 0.5], fill=m)
        d.ellipse([cx - s * 0.14, cy - s * 0.45, cx + s * 0.14, cy + s * 0.45], fill=(10, 5, 5, 255))
    else:
        r = s * 0.35
        d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=m)



# ----------------------------------------------------------------------------- estruturas do mapa (v0.13, ART-05)
TIPOS_ESTRUTURA = ['ruina', 'fortaleza_abandonada', 'mina', 'torre', 'acampamento', 'monumento', 'cidade_destruida',
                   'floresta_especial', 'caverna', 'passagem', 'local_historico']   # mesma ordem de estruturas.lua
# variação 1 = gasta (pedra clara), 2 = comum (tinta), 3 = grandiosa (detalhe em ouro)
PALETA_VAR = {
    1: dict(pedra=(170, 160, 140), tinta=(95, 80, 62), destaque=(150, 140, 120)),
    2: dict(pedra=(140, 122, 100), tinta=TINTA, destaque=(150, 30, 20)),
    3: dict(pedra=(120, 104, 86), tinta=(40, 24, 12), destaque=OURO),
}


def desenhar_estrutura(tipo, var):
    """Ícone de 1 célula (20x32), desenhado em 2x e reduzido."""
    W, H = CEL_W * 2, CEL_H * 2
    t = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(t)
    p = PALETA_VAR[var]
    pedra, tinta, dest = p['pedra'] + (255,), p['tinta'] + (255,), p['destaque'] + (255,)
    escuro = (25, 15, 8, 255)
    base = H - 14
    # sombra no chão (ajuda a ler sobre o pergaminho)
    d.ellipse([4, base - 3, W - 4, base + 5], fill=(60, 40, 20, 90))
    if tipo == 'ruina':
        d.rectangle([7, base - 26, 14, base], fill=pedra, outline=tinta, width=2)
        d.rectangle([24, base - 16, 31, base], fill=pedra, outline=tinta, width=2)
        d.line([(7, base - 26), (11, base - 30), (14, base - 26)], fill=tinta, width=2)
        d.rectangle([4, base - 30, 18, base - 27], fill=pedra, outline=tinta)
        for x, y in [(18, base - 2), (34, base - 3), (20, base - 6)]:
            d.ellipse([x - 3, y - 2, x + 3, y + 2], fill=pedra, outline=tinta)
        if var == 3: d.rectangle([7, base - 33, 14, base - 31], fill=dest)
    elif tipo == 'fortaleza_abandonada':
        d.rectangle([4, base - 22, W - 4, base], fill=pedra, outline=tinta, width=2)
        for x in range(4, W - 4, 8):
            d.rectangle([x, base - 28, x + 4, base - 22], fill=pedra, outline=tinta)
        d.chord([14, base - 14, 26, base + 4], 180, 360, fill=escuro)
        d.rectangle([14, base - 5, 26, base], fill=escuro)
        d.line([(9, base - 18), (12, base - 8)], fill=tinta, width=1)
        if var == 3: d.polygon([(19, base - 40), (19, base - 30), (27, base - 35)], fill=dest)
        d.line([(19, base - 41), (19, base - 28)], fill=tinta, width=2)
    elif tipo == 'mina':
        d.polygon([(2, base), (20, base - 30), (38, base)], fill=pedra, outline=tinta)
        d.chord([12, base - 16, 28, base + 6], 180, 360, fill=escuro)
        d.rectangle([12, base - 5, 28, base], fill=escuro)
        d.line([(11, base - 5), (11, base - 14), (29, base - 14), (29, base - 5)], fill=(120, 80, 40, 255), width=2)
        d.line([(26, base - 34), (34, base - 26)], fill=tinta, width=2)
        d.arc([22, base - 40, 38, base - 28], 200, 320, fill=dest, width=3)
    elif tipo == 'torre':
        d.polygon([(13, base), (15, base - 36), (25, base - 36), (27, base)], fill=pedra, outline=tinta)
        for x in (12, 18, 24):
            d.rectangle([x, base - 42, x + 4, base - 36], fill=pedra, outline=tinta)
        d.rectangle([18, base - 26, 22, base - 20], fill=escuro)
        d.chord([16, base - 8, 24, base + 4], 180, 360, fill=escuro)
        if var == 3: d.ellipse([17, base - 50, 23, base - 44], fill=dest, outline=tinta)
    elif tipo == 'acampamento':
        for x0, w, h in [(2, 18, 20), (17, 20, 26)]:
            d.polygon([(x0, base), (x0 + w / 2, base - h), (x0 + w, base)], fill=(150, 110, 70, 255), outline=tinta)
            d.line([(x0 + w / 2, base - h), (x0 + w / 2, base)], fill=escuro, width=2)
        d.line([(27, base - 26), (27, base - 40)], fill=tinta, width=2)
        d.polygon([(27, base - 40), (37, base - 37), (27, base - 33)], fill=(170, 20, 10, 255))
        d.ellipse([6, base - 4, 12, base + 2], fill=(230, 120, 20, 255))
    elif tipo == 'monumento':
        d.rectangle([10, base - 6, 30, base], fill=pedra, outline=tinta)
        d.polygon([(15, base - 6), (17, base - 38), (20, base - 44), (23, base - 38), (25, base - 6)], fill=pedra,
                  outline=tinta)
        d.line([(20, base - 34), (20, base - 14)], fill=tinta, width=1)
        if var >= 2: d.ellipse([17, base - 30, 23, base - 24], fill=dest)
    elif tipo == 'cidade_destruida':
        for x0, h in [(3, 18), (14, 26), (26, 14)]:
            d.polygon([(x0, base), (x0, base - h), (x0 + 5, base - h - 4), (x0 + 10, base - h + 3), (x0 + 11, base)],
                      fill=pedra, outline=tinta)
            d.rectangle([x0 + 3, base - h + 6, x0 + 6, base - h + 10], fill=escuro)
        for i, (x, y) in enumerate([(20, base - 34), (24, base - 40), (19, base - 46)]):
            r = 4 + i
            d.ellipse([x - r, y - r, x + r, y + r], fill=(110, 100, 95, 150))
    elif tipo == 'floresta_especial':
        d.rectangle([18, base - 14, 22, base], fill=(90, 60, 30, 255))
        cor = {1: (110, 140, 80), 2: (70, 120, 60), 3: (214, 180, 70)}[var] + (255,)
        for cx, cy, r in [(20, base - 26, 13), (11, base - 18, 8), (29, base - 18, 8)]:
            d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=cor, outline=tinta)
        d.ellipse([16, base - 32, 22, base - 26], fill=(255, 245, 200, 200))
    elif tipo == 'caverna':
        d.polygon([(2, base), (8, base - 22), (18, base - 32), (30, base - 26), (38, base)], fill=pedra, outline=tinta)
        d.chord([10, base - 18, 30, base + 8], 180, 360, fill=escuro)
        d.rectangle([10, base - 5, 30, base], fill=escuro)
        if var == 3:
            for x, y in [(16, base - 6), (24, base - 8)]:
                d.ellipse([x - 2, y - 2, x + 2, y + 2], fill=(240, 60, 20, 255))
    elif tipo == 'passagem':
        d.polygon([(0, base), (10, base - 30), (17, base)], fill=pedra, outline=tinta)
        d.polygon([(23, base), (30, base - 34), (40, base)], fill=pedra, outline=tinta)
        d.line([(20, base + 2), (19, base - 8), (21, base - 16), (20, base - 24)], fill=dest, width=3)
        d.polygon([(8, base - 26), (10, base - 30), (12, base - 26)], fill=(245, 245, 250, 255))
        d.polygon([(28, base - 30), (30, base - 34), (32, base - 30)], fill=(245, 245, 250, 255))
    else:  # local_historico: pedra erguida com runa
        d.polygon([(12, base), (13, base - 34), (20, base - 40), (27, base - 34), (28, base)], fill=pedra,
                  outline=tinta)
        cx, cy = 20, base - 22
        pts = []
        for i in range(10):
            a = -math.pi / 2 + i * math.pi / 5
            rr = 6 if i % 2 == 0 else 2.6
            pts.append((cx + math.cos(a) * rr, cy + math.sin(a) * rr))
        d.polygon(pts, fill=dest)
    return t.resize((CEL_W, CEL_H), Image.LANCZOS)


def gerar_marcadores():
    """Atlas de marcadores (1 célula cada, 20x32, fundo transparente). Ordem em mapa_arte.lua."""
    ordem = ['erebor', 'gondor', 'lothlorien', 'mordor', None]
    nomes = [f'escudo_{r or "neutro"}' for r in ordem]
    tiles = []
    for r in ordem:
        t = Image.new('RGBA', (CEL_W, CEL_H), (0, 0, 0, 0))
        d = ImageDraw.Draw(t)
        desenhar_escudo(d, 0, 5, CEL_W, CEL_W * 1.2, r, emblema=True)
        tiles.append(t)

    def novo():
        t = Image.new('RGBA', (CEL_W, CEL_H), (0, 0, 0, 0))
        return t, ImageDraw.Draw(t)

    # ponto de rota (e o ponto aceso que corre pela rota — v0.15, ART-06)
    t, d = novo()
    d.ellipse([6, 12, 14, 20], fill=(150, 30, 20, 255), outline=(40, 10, 5, 255))
    tiles.append(t); nomes.append('rota')
    t, d = novo()
    d.ellipse([4, 10, 16, 22], fill=(240, 120, 40, 255), outline=(90, 20, 5, 255), width=2)
    d.ellipse([8, 14, 12, 18], fill=(255, 230, 150, 255))
    tiles.append(t); nomes.append('rota_acesa')
    # exército em marcha (v0.15, ART-06): mastro com a flâmula do reino tremulando, 2 quadros
    for r in ['erebor', 'gondor', 'lothlorien', 'mordor']:
        campo, metal = CORES_REINO[r]
        for q in (1, 2):
            t, d = novo()
            d.line([(5, 3), (5, 29)], fill=(70, 45, 25, 255), width=2)
            d.ellipse([3, 1, 7, 5], fill=metal + (255,))
            onda = 2 if q == 1 else -2
            pts = [(6, 5), (12, 5 + onda), (19, 7), (13, 11 - onda), (19, 15), (12, 17 + onda), (6, 15)]
            d.polygon(pts, fill=campo + (255,), outline=(20, 12, 6, 255))
            d.line([(6, 10), (11, 10 + onda // 2)], fill=metal + (255,), width=2)
            d.ellipse([2, 26, 10, 31], fill=(40, 25, 12, 160))
            tiles.append(t); nomes.append(f'exercito_{r}_{q}')
    # caravana (carroça)
    t, d = novo()
    d.rectangle([2, 10, 18, 19], fill=(150, 100, 50, 255), outline=(40, 25, 10, 255))
    d.chord([3, 4, 17, 16], 180, 360, fill=(235, 225, 200, 255), outline=(40, 25, 10, 255))
    for x in (6, 14):
        d.ellipse([x - 3, 18, x + 3, 24], fill=(60, 40, 20, 255))
    tiles.append(t); nomes.append('caravana')
    # seleção (moldura)
    t, d = novo()
    d.rectangle([0, 0, CEL_W - 1, CEL_H - 1], outline=(255, 230, 120, 255), width=2)
    tiles.append(t); nomes.append('selecao')
    # estrela de capital
    t, d = novo()
    cx, cy, R, r = 10, 16, 9, 4
    pts = []
    for i in range(10):
        a = -math.pi / 2 + i * math.pi / 5
        rr = R if i % 2 == 0 else r
        pts.append((cx + math.cos(a) * rr, cy + math.sin(a) * rr))
    d.polygon(pts, fill=(240, 200, 60, 255), outline=(60, 30, 10, 255))
    tiles.append(t); nomes.append('capital')
    # tintas de território (translúcidas) por reino + destaque
    for r in ['erebor', 'gondor', 'lothlorien', 'mordor']:
        t, d = novo()
        cor = {'erebor': (235, 150, 0), 'gondor': (30, 110, 240), 'lothlorien': (20, 180, 60),
               'mordor': (220, 20, 10)}[r]
        d.rectangle([0, 0, CEL_W, CEL_H], fill=cor + (88,))
        tiles.append(t); nomes.append(f'tinta_{r}')
    t, d = novo()
    d.rectangle([0, 0, CEL_W, CEL_H], fill=(255, 240, 170, 80))
    tiles.append(t); nomes.append('tinta_destaque')
    # bordas de território por reino: máscara de lados (n=1, s=2, o=4, l=8), 1..15
    for r in ['erebor', 'gondor', 'lothlorien', 'mordor']:
        cor = {'erebor': (235, 150, 0), 'gondor': (30, 110, 240), 'lothlorien': (20, 180, 60),
               'mordor': (220, 20, 10)}[r]
        forte = {'erebor': (190, 110, 0), 'gondor': (20, 70, 190), 'lothlorien': (10, 130, 40),
                 'mordor': (170, 10, 0)}[r]
        for mascara in range(1, 16):
            t, d = novo()
            d.rectangle([0, 0, CEL_W, CEL_H], fill=cor + (88,))
            for bit, caixa in [(1, [0, 0, CEL_W, 3]), (2, [0, CEL_H - 4, CEL_W, CEL_H]), (4, [0, 0, 3, CEL_H]),
                               (8, [CEL_W - 4, 0, CEL_W, CEL_H])]:
                if mascara & bit:
                    d.rectangle(caixa, fill=forte + (240,))
            tiles.append(t); nomes.append(f'borda_{r}_{mascara}')
    # local (vila) — ponto de tinta
    t, d = novo()
    d.ellipse([5, 11, 15, 21], fill=(236, 220, 180, 255), outline=(62, 38, 20, 255), width=2)
    d.ellipse([8, 14, 12, 18], fill=(62, 38, 20, 255))
    tiles.append(t); nomes.append('local')
    # estruturas do mapa (v0.13, ART-05): um ícone por tipo e variação
    for tipo in TIPOS_ESTRUTURA:
        for var in (1, 2, 3):
            tiles.append(desenhar_estrutura(tipo, var)); nomes.append(f'est_{tipo}_{var}')
    # combinações marcador + tinta (o DF só mistura uma peça sobre o fundo)
    por_nome = dict(zip(nomes, tiles))
    marcas = [n for n in nomes if n.startswith('escudo_') or n.startswith('est_') or n.startswith('exercito_')
              or n in ('rota', 'rota_acesa', 'caravana', 'local')]
    fundos = [n for n in nomes if n.startswith('tinta_')]
    for m in marcas:
        for f in fundos:
            tiles.append(Image.alpha_composite(por_nome[f], por_nome[m])); nomes.append(f'{m}+{f}')
    atlas = Image.new('RGBA', (CEL_W * len(tiles), CEL_H), (0, 0, 0, 0))
    for i, t in enumerate(tiles):
        atlas.paste(t, (i * CEL_W, 0))
    salvar(atlas, 'marcadores')
    return nomes


BRASAO_QUADROS = 8   # v0.15 (ART-06): quadro 0 = parado; 1..7 = faixa de brilho cruzando o escudo


def gerar_brasoes():
    """Brasões grandes (6x4 células, 120x128 px) para painel, sala e diplomacia; uma linha por quadro de brilho."""
    w, h = 6 * CEL_W, 4 * CEL_H
    ordem = ['erebor', 'gondor', 'lothlorien', 'mordor', None]
    atlas = Image.new('RGBA', (w * len(ordem), h * BRASAO_QUADROS), (0, 0, 0, 0))
    for i, r in enumerate(ordem):
        t = Image.new('RGBA', (w * SUPER, h * SUPER), (0, 0, 0, 0))
        d = ImageDraw.Draw(t)
        lado = h * SUPER * 0.95
        desenhar_escudo(d, (w * SUPER - lado * 0.85) / 2, h * SUPER * 0.02, lado * 0.85, lado, r)
        base = t.resize((w, h), Image.LANCZOS)
        for q in range(BRASAO_QUADROS):
            quadro = base.copy()
            if q > 0:   # faixa diagonal clara, só onde há escudo
                luz = Image.new('L', (w, h), 0)
                dl = ImageDraw.Draw(luz)
                x = -w * 0.6 + (q - 1) / (BRASAO_QUADROS - 2) * w * 1.6
                dl.polygon([(x, 0), (x + w * 0.18, 0), (x + w * 0.18 - h * 0.5, h), (x - h * 0.5, h)], fill=200)
                luz = luz.filter(ImageFilter.GaussianBlur(3))
                luz = Image.fromarray((np.array(luz, np.float32) * (np.array(base.getchannel('A'), np.float32) / 255))
                                      .astype(np.uint8))
                branco = Image.new('RGBA', (w, h), (255, 250, 230, 255))
                quadro = Image.composite(Image.blend(quadro, branco, 0.7), quadro, luz)
                quadro.putalpha(base.getchannel('A'))
            atlas.paste(quadro, (i * w, q * h))
    salvar(atlas, 'brasoes')
    return [f'{r or "neutro"}' for r in ordem]


ESTANDARTE_QUADROS = 6   # v0.15 (ART-06): a faixa tremula (onda que corre da esquerda para a direita)


def gerar_estandarte(fontes, idioma):
    """Faixa de título (40x3 células) usada na sala e no painel."""
    wc, hc = 40, 3
    W, H = wc * CEL_W * SUPER, hc * CEL_H * SUPER
    im = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    n = ruido(W, H, W / 8, 77)
    perg = np.array(PERGAMINHO, np.float32)[None, None, :] * (0.92 + (n[..., None] - 0.5) * 0.2)
    corpo = Image.fromarray(np.clip(perg, 0, 255).astype(np.uint8)).convert('RGBA')
    msk = Image.new('L', (W, H), 0)
    dm = ImageDraw.Draw(msk)
    p = H * 0.18
    dm.polygon([(p * 1.5, p), (W - p * 1.5, p), (W - p * 0.4, H / 2), (W - p * 1.5, H - p), (p * 1.5, H - p),
                (p * 0.4, H / 2)], fill=255)
    im.paste(corpo, (0, 0), msk)
    d.polygon([(p * 1.5, p), (W - p * 1.5, p), (W - p * 0.4, H / 2), (W - p * 1.5, H - p), (p * 1.5, H - p),
               (p * 0.4, H / 2)], outline=TINTA + (255,), width=SUPER * 3)
    d.line([(p * 2.2, p * 1.6), (W - p * 2.2, p * 1.6)], fill=TINTA_CLARA + (255,), width=SUPER)
    d.line([(p * 2.2, H - p * 1.6), (W - p * 2.2, H - p * 1.6)], fill=TINTA_CLARA + (255,), width=SUPER)
    f = fontes.obter('negrito', H * 0.38)
    texto_espacado(d, W / 2, H / 2, tr('mod.nome', idioma), f, (120, 30, 20, 255), H * 0.03)
    plano = im.resize((wc * CEL_W, hc * CEL_H), Image.LANCZOS)
    pw, ph = plano.size
    atlas = Image.new('RGBA', (pw, ph * ESTANDARTE_QUADROS), (0, 0, 0, 0))
    arr = np.array(plano)
    for q in range(ESTANDARTE_QUADROS):
        quadro = np.zeros_like(arr)
        fase = 2 * math.pi * q / ESTANDARTE_QUADROS
        for x in range(pw):
            ang = 2 * math.pi * x / pw * 1.5 - fase
            amp = 3.0 * (0.25 + 0.75 * x / pw)   # presa à esquerda, solta à direita
            dy = int(round(amp * math.sin(ang)))
            col = np.roll(arr[:, x], dy, axis=0)
            if dy > 0:
                col[:dy] = 0
            elif dy < 0:
                col[dy:] = 0
            luz = 1 + 0.10 * math.cos(ang)   # dobra do pano: lado claro e lado escuro
            col = col.astype(np.float32)
            col[:, :3] = np.clip(col[:, :3] * luz, 0, 255)
            quadro[:, x] = col.astype(np.uint8)
        atlas.paste(Image.fromarray(quadro), (0, q * ph))
    salvar(atlas, f'estandarte_{idioma}')
    return wc, hc


# ----------------------------------------------------------------------------- saída Lua

def escrever_lua(regioes, mascaras, marcadores, brasoes, estandarte):
    linhas = ['--@ module = true',
              '-- GERADO por ferramentas/gerar_arte.py — não edite à mão.',
              '-- Metadados da arte do mapa (PURO): tamanhos, posições e máscara de regiões por célula.',
              '',
              f'CELULA_PX = {{w = {CEL_W}, h = {CEL_H}}}',
              'TAMANHOS = {']
    for nome, t in TAMANHOS.items():
        arqs = ', '.join(f"{i} = '{ARQUIVOS[f'mapa_{nome}_{i}']}'" for i in IDIOMAS)
        linhas.append(f"    {nome} = {{w = {t['w']}, h = {t['h']}, mx = {t['mx']}, my = {t['my']}, "
                      f"arquivos = {{{arqs}}}}},")
    linhas.append('}')
    linhas.append('-- ordem das letras da máscara (A = primeira região)')
    linhas.append('ORDEM_REGIOES = {' + ', '.join(f"'{r['id']}'" for r in regioes) + '}')
    linhas.append('MASCARAS = {')
    for nome, lin in mascaras.items():
        linhas.append(f'    {nome} = {{')
        for l in lin:
            linhas.append(f"        '{l}',")
        linhas.append('    },')
    linhas.append('}')
    linhas.append('MARCADORES = {' + ', '.join(f"'{m}'" for m in marcadores) + '}')
    linhas.append(f"ARQUIVO_MARCADORES = '{ARQUIVOS['marcadores']}'")
    linhas.append('BRASOES = {' + ', '.join(f"'{b}'" for b in brasoes) + '}')
    linhas.append(f"ARQUIVO_BRASOES = '{ARQUIVOS['brasoes']}'")
    linhas.append('BRASAO_CELULAS = {w = 6, h = 4}')
    linhas.append(f'BRASAO_QUADROS = {BRASAO_QUADROS}   -- linhas do atlas: quadro 0 parado, os outros = brilho')
    arqs = ', '.join(f"{i} = '{ARQUIVOS[f'estandarte_{i}']}'" for i in IDIOMAS)
    linhas.append(f"ESTANDARTE = {{arquivos = {{{arqs}}}, w = {estandarte[0]}, h = {estandarte[1]}, "
                  f"quadros = {ESTANDARTE_QUADROS}}}")
    linhas.append(f"ARQUIVO_MOLDURA = '{ARQUIVOS['moldura']}'")
    linhas += [
        '',
        '-- célula (0-based, dentro do desenho) de uma coordenada do quadro 0..100',
        'function celula(tam, x, y)',
        '    local t = TAMANHOS[tam]',
        '    return math.floor(t.mx + x / 100 * (t.w - 2 * t.mx)), math.floor(t.my + y / 100 * (t.h - 2 * t.my))',
        'end',
        '',
        '-- id da região dona da célula (ou nil no mar/fora do alcance)',
        'function regiao_da_celula(tam, cx, cy)',
        '    local linha = MASCARAS[tam][cy + 1]',
        '    if not linha then return nil end',
        '    local c = linha:sub(cx + 1, cx + 1)',
        "    if c == '' or c == '.' then return nil end",
        "    return ORDEM_REGIOES[c:byte() - 64]",
        'end',
        '',
        '-- maior tamanho que cabe na área disponível (em células)',
        'function escolher_tamanho(w, h)',
        "    for _, nome in ipairs({'grande', 'pequeno'}) do",
        '        local t = TAMANHOS[nome]',
        '        if t.w <= w and t.h <= h then return nome end',
        '    end',
        "    return 'pequeno'",
        'end',
    ]
    open(SAIDA_LUA, 'w', encoding='utf-8').write('\n'.join(linhas) + '\n')


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--fontes', default='/mnt/c/Windows/Fonts')
    ap.add_argument('--so', help='gerar só: mapa, ui')
    args = ap.parse_args()
    os.makedirs(SAIDA_ARTE, exist_ok=True)
    fontes = Fontes(args.fontes)
    regioes, _ = ler_regioes()
    mascaras = {}
    for nome, t in TAMANHOS.items():
        for idioma in IDIOMAS:
            mascaras[nome] = gerar_mapa(nome, t, regioes, fontes, idioma)   # a máscara não depende do idioma
            print('mapa', nome, idioma, 'ok')
    gerar_moldura()
    marcadores = gerar_marcadores()
    brasoes = gerar_brasoes()
    for idioma in IDIOMAS:
        est = gerar_estandarte(fontes, idioma)
    escrever_lua(regioes, mascaras, marcadores, brasoes, est)
    print('arte gerada em', SAIDA_ARTE)


if __name__ == '__main__':
    main()
