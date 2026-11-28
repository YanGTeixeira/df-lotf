#!/usr/bin/env python3
"""Gera os GRÁFICOS do mod para o DF com o pacote de gráficos (v0.15, ART-02..04, D-45).

O que sai em mod/graphics/ (o DF lê ao carregar o mundo):
- graphics_terra_media_criaturas.txt — CREATURE_GRAPHICS de DWARF, HUMAN, ELF e GOBLIN (os povos dos 4 reinos)
  montados a partir dos arquivos do próprio DF do jogador, com duas mudanças:
    1. insígnia do reino nos adultos vestidos: cinto nas cores do brasão (aparece abaixo da barba dos anões) e
       o emblema no peito (em Gondor, a Árvore Branca grande na couraça do reino);
    2. os itens do mod aparecem vestidos/empunhados (usam o desenho do item do DF mais parecido).
  O DF junta conjuntos de camadas da mesma criatura e usa o PRIMEIRO; df_adaptador.priorizar_graficos() põe os
  do mod na frente ao carregar o mapa (D-45). As cores das roupas continuam as do material/tinta.
- graphics_terra_media_itens.txt — sprites próprios dos 7 itens do mod (no chão, nos estoques, nas listas).
- graphics_terra_media_oficinas.txt — a oficina de cada povo (3x3) em 3 estágios de construção.
- tile_page_terra_media.txt + images/*.png — páginas de sprites (arte nossa) e cópias das paletas do DF (o
  caminho da paleta é relativo à pasta do mod).

Os SPRITES do DF não são copiados: as camadas continuam apontando para as páginas do DF (DWARF_BODY,
WIELDABLES...) pelo nome. Do DF derivamos só o texto das camadas e as tabelas de cor (paletas), como já fazemos
com as entidades (gerar_entidades.py). Toda a pintura nova (insígnias, itens, oficinas) é desenhada aqui.

Uso:  python3 ferramentas/gerar_graficos.py [--df "/mnt/e/Games/Dwarf Fortress"] [--previa PASTA]
"""
import argparse
import os
import re
import sys

from PIL import Image, ImageDraw

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SAIDA = os.path.join(RAIZ, 'mod', 'graphics')
SAIDA_IMG = os.path.join(SAIDA, 'images')
SAIDA_OBJ = os.path.join(RAIZ, 'mod', 'objects')

# povo (criatura do DF) -> reino. A mesma tabela está em reinos.lua (campo `criatura`).
POVOS = [('DWARF', 'erebor'), ('HUMAN', 'gondor'), ('ELF', 'lothlorien'), ('GOBLIN', 'mordor')]

# cores do brasão (as mesmas de gerar_arte.CORES_REINO): campo e metal
BRASAO = {
    'erebor': ((150, 40, 30), (230, 180, 60)),
    'gondor': ((25, 25, 35), (235, 235, 240)),
    'lothlorien': ((40, 110, 70), (235, 210, 110)),
    'mordor': ((30, 20, 18), (220, 50, 20)),
}

# item do mod -> item do DF com o desenho mais parecido (vestido/empunhado)
BASE_ITEM = {
    'ITEM_WEAPON_TM_ESPADA_ELFICA': 'ITEM_WEAPON_SWORD_LONG',
    'ITEM_WEAPON_TM_ARCO_ELFICO': 'ITEM_WEAPON_BOW',
    'ITEM_WEAPON_TM_MACHADO_ANAO': 'ITEM_WEAPON_AXE_BATTLE',
    'ITEM_WEAPON_TM_CIMITARRA_ORC': 'ITEM_WEAPON_SCIMITAR',
    'ITEM_ARMOR_TM_COURACA_GONDOR': 'ITEM_ARMOR_BREASTPLATE',
    'ITEM_HELM_TM_ELMO_ROHAN': 'ITEM_HELM_HELM',
}

# peças do tronco sobre as quais a insígnia é costurada/pintada
TRONCO = ['ITEM_ARMOR_COAT', 'ITEM_ARMOR_SHIRT', 'ITEM_ARMOR_TUNIC', 'ITEM_ARMOR_TOGA', 'ITEM_ARMOR_DRESS',
          'ITEM_ARMOR_ROBE', 'ITEM_ARMOR_VEST', 'ITEM_ARMOR_LEATHER', 'ITEM_ARMOR_MAIL_SHIRT',
          'ITEM_ARMOR_BREASTPLATE', 'ITEM_ARMOR_TM_COURACA_GONDOR']

# oficina de cada povo (building_terra_media.txt) e as receitas do mod que ela também faz
OFICINAS = [
    ('TM_OFICINA_EREBOR', 'erebor', 'Erebor forge-hall', ['TM_BALSAMO_ATHELAS']),
    ('TM_OFICINA_GONDOR', 'gondor', 'Gondorian guildhall', ['TM_PRATA_FINA', 'TM_BALSAMO_ATHELAS']),
    ('TM_OFICINA_LOTHLORIEN', 'lothlorien', 'Elven talan workshop',
     ['TM_PRATA_FINA', 'TM_LEMBAS', 'TM_BALSAMO_ATHELAS']),
    ('TM_OFICINA_MORDOR', 'mordor', 'Orc war-pit', ['TM_FERRO_NEGRO']),
]

T = 32   # pixels por tile dos sprites do DF


# ----------------------------------------------------------------------------- utilidades

def caminho_vanilla(df, *partes):
    return os.path.join(df, 'data', 'vanilla', *partes)


def ler_txt(caminho):
    with open(caminho, encoding='latin-1') as f:
        return f.read()


def gravar_txt(caminho, texto):
    with open(caminho, 'w', encoding='latin-1', newline='\n') as f:
        f.write(texto.replace('—', '-'))


# ----------------------------------------------------------------------------- paletas e camadas das criaturas

def transformar_criatura(texto, povo, reino, arq_paletas):
    """Texto do CREATURE_GRAPHICS do DF -> versão do reino."""
    p = povo.lower()
    # 1. paletas: caminhos para as cópias do mod (relativos à pasta graphics/ do mod)
    for tipo, arq in arq_paletas.items():
        texto = texto.replace(f'[LS_PALETTE_FILE:images/{p}/{p}_{tipo}_palettes.png]', f'[LS_PALETTE_FILE:images/{arq}]')
    # 2. itens do mod usam o desenho do item do DF mais parecido
    for nosso, base in BASE_ITEM.items():
        texto = re.sub(rf'(?<=:){base}(?=[:\]])', f'{base}:{nosso}', texto)
    # 3. insígnia do reino (cinto + emblema) (só adultos: conjunto DEFAULT), antes do ombro esquerdo
    ini = texto.index('[LAYER_SET:DEFAULT]')
    pos = texto.index('\tleft shoulder', ini)
    texto = texto[:pos] + camadas_insignia(povo, reino) + texto[pos:]
    return texto


def camadas_insignia(povo, reino):
    tronco = ':'.join(TRONCO)
    linhas = ['\tinsígnia do reino (Terra-média)', '', '\t\t[LAYER_GROUP]']
    for col, casta in ((0, 'MALE'), (1, 'FEMALE')):
        if reino == 'gondor':   # Árvore Branca grande na couraça de Gondor
            linhas += [f'\t\t[LAYER:TM_INSIGNIA_COURACA_{casta[0]}:TM_INSIGNIAS:{col}:{linha_insignia(povo, True)}]',
                       '\t\t\t[CONDITION_ITEM_WORN:BY_CATEGORY:BODY_UPPER:ARMOR:ITEM_ARMOR_TM_COURACA_GONDOR]',
                       f'\t\t\t[CONDITION_CASTE:{casta}]']
        linhas += [f'\t\t[LAYER:TM_INSIGNIA_{casta[0]}:TM_INSIGNIAS:{col}:{linha_insignia(povo)}]',
                   f'\t\t\t[CONDITION_ITEM_WORN:BY_CATEGORY:BODY_UPPER:ARMOR:{tronco}]',
                   f'\t\t\t[CONDITION_CASTE:{casta}]']
    linhas += ['\t\t[END_LAYER_GROUP]', '', '']
    return '\n'.join(linhas)


def linha_insignia(povo, couraca=False):
    i = [p for p, _ in POVOS].index(povo)
    return 4 if couraca else i


# ----------------------------------------------------------------------------- desenho (pixel a pixel, 1x)

class Pixel:
    """Desenho direto em 1x (sem suavização): as cores-chave precisam sair exatas para o DF recolorir."""

    def __init__(self, im, ox=0, oy=0):
        self.im, self.ox, self.oy = im, ox, oy

    def p(self, x, y, c):
        x, y = int(x) + self.ox, int(y) + self.oy
        if 0 <= x - self.ox < T * 4 and 0 <= x < self.im.width and 0 <= y < self.im.height:
            self.im.putpixel((x, y), tuple(c) + ((255,) if len(c) == 3 else ()))

    def linha(self, x0, y0, x1, y1, c):
        x0, y0, x1, y1 = int(x0), int(y0), int(x1), int(y1)
        dx, dy = abs(x1 - x0), -abs(y1 - y0)
        sx, sy = (1 if x0 < x1 else -1), (1 if y0 < y1 else -1)
        e = dx + dy
        while True:
            self.p(x0, y0, c)
            if x0 == x1 and y0 == y1:
                break
            e2 = 2 * e
            if e2 >= dy:
                e += dy
                x0 += sx
            if e2 <= dx:
                e += dx
                y0 += sy

    def ret(self, x0, y0, x1, y1, c):
        for y in range(int(y0), int(y1) + 1):
            for x in range(int(x0), int(x1) + 1):
                self.p(x, y, c)

    def mapa(self, x0, y0, linhas, cores):
        for dy, l in enumerate(linhas):
            for dx, ch in enumerate(l):
                if ch in cores:
                    self.p(x0 + dx, y0 + dy, cores[ch])


def chave_metal(df):
    """Rampa-chave do DF (contorno + 8 tons): pixels nessas cores são recoloridos pelo material do item."""
    im = Image.open(caminho_vanilla(df, 'vanilla_creatures_graphics', 'graphics', 'images', 'dwarf',
                                    'dwarf_clothes_palettes.png')).convert('RGB')
    return [im.getpixel((x, 0)) for x in range(9, 18)]


def troncos(df, povo):
    """Máscara (alfa) do tronco de cada casta no sprite do DF (tile 4,1 = macho; 4,2 = fêmea)."""
    p = povo.lower()
    im = Image.open(caminho_vanilla(df, 'vanilla_creatures_graphics', 'graphics', 'images', p,
                                    f'{p}_body.png')).convert('RGBA')
    return [im.crop((4 * T, linha * T, 5 * T, (linha + 1) * T)).getchannel('A') for linha in (1, 2)]


CONTORNO = (47, 48, 56)


def desenhar_emblema(px, cx, cy, reino, grande=False):
    """Emblema do reino em pixels, centrado em (cx, cy): escudo pequeno com o símbolo do brasão."""
    campo, metal = BRASAO[reino]
    o = CONTORNO
    if grande and reino == 'gondor':
        # sobreveste negra com a Árvore Branca e as estrelas sobre a couraça (a guarda da Cidadela)
        px.mapa(cx - 4, cy - 5, [
            'ooooooooo',
            'oFsFsFsFo',
            'oFFFFFFFo',
            'oFwFwFwFo',
            'oFFwwwFFo',
            'oFFFwFFFo',
            'oFFFwFFFo',
            'oFFwFwFFo',
            'oFFFFFFFo',
            '.oFFFFFo.',
            '..ooooo..',
        ], {'o': o, 'F': campo, 's': metal, 'w': metal})
        return
    esc = [
        'ooooooo',
        'oFFFFFo',
        'oFFFFFo',
        'oFFFFFo',
        'oFFFFFo',
        '.oFFFo.',
        '..oFo..',
        '...o...',
    ]
    px.mapa(cx - 3, cy - 4, esc, {'o': o, 'F': campo})
    simbolos = {
        'erebor': ['.m.m.', '.mmm.', '..m..', '.mmm.', 'mmmmm'],    # coroa sobre a montanha
        'gondor': ['m.m.m', '..m..', '.mmm.', '..m..', '..m..'],    # estrelas e árvore
        'lothlorien': ['..m..', '.mmm.', '.mFm.', '.mmm.', '..m..'],  # folha (nervura)
        'mordor': ['.....', '.mmm.', 'mmkmm', '.mmm.', '.....'],    # olho
    }
    px.mapa(cx - 2, cy - 3, simbolos[reino], {'m': metal, 'F': campo, 'k': (12, 6, 6)})


def desenhar_cinto(px, mascara, reino):
    """Cinto de 2 pixels na cintura (fim do tronco), na cor do campo do brasão, com fivela de metal."""
    campo, metal = BRASAO[reino]
    x0, y0, x1, y1 = mascara.getbbox()
    yb = y1 - 3
    xs = [x for x in range(T) if any(mascara.getpixel((x, y)) > 0 for y in (yb, yb + 1))]
    a, b = min(xs) - 1, max(xs) + 1   # a roupa passa 1 pixel do corpo
    for y in (yb, yb + 1):
        px.linha(a, y, b, y, campo)
    px.p(a, yb, CONTORNO); px.p(a, yb + 1, CONTORNO); px.p(b, yb, CONTORNO); px.p(b, yb + 1, CONTORNO)
    cx = (a + b) // 2
    px.ret(cx - 1, yb, cx, yb + 1, metal)
    return yb


def gerar_insignias(df):
    """Página TM_INSIGNIAS: coluna 0 = macho, 1 = fêmea; linhas 0..3 = povos; linha 4 = couraça de Gondor."""
    im = Image.new('RGBA', (2 * T, 5 * T), (0, 0, 0, 0))
    for i, (povo, reino) in enumerate(POVOS):
        for col, mascara in enumerate(troncos(df, povo)):
            x0, y0, x1, y1 = mascara.getbbox()
            cx = (x0 + x1) // 2
            px = Pixel(im, col * T, i * T)
            yb = desenhar_cinto(px, mascara, reino)
            # emblema no peito, acima do cinto (nos anões barbudos a barba cobre; o cinto continua à vista)
            desenhar_emblema(px, cx, min(y0 + (y1 - y0) * 45 // 100, yb - 5), reino)
            if povo == 'HUMAN':
                pg = Pixel(im, col * T, 4 * T)
                desenhar_cinto(pg, mascara, reino)
                desenhar_emblema(pg, cx, y0 + (y1 - y0) * 45 // 100, 'gondor', grande=True)
    return im


def gerar_itens(df):
    """Página TM_ITENS (32x32): linha = item; coluna 0 = comum, 1 = artefato (brilho dourado)."""
    K = chave_metal(df)   # K[0] contorno, K[1..8] escuro -> claro
    madeira = [(66, 44, 32), (98, 66, 44), (128, 90, 58), (160, 118, 76)]
    couro = [(60, 38, 30), (92, 58, 40)]
    ouro = [(120, 84, 20), (190, 146, 44), (238, 204, 96)]
    verde = [(36, 64, 30), (64, 104, 48), (108, 150, 70)]
    creme = [(150, 130, 90), (206, 190, 146), (236, 226, 192)]
    itens = ['ITEM_WEAPON_TM_ESPADA_ELFICA', 'ITEM_WEAPON_TM_ARCO_ELFICO', 'ITEM_WEAPON_TM_MACHADO_ANAO',
             'ITEM_WEAPON_TM_CIMITARRA_ORC', 'ITEM_ARMOR_TM_COURACA_GONDOR', 'ITEM_HELM_TM_ELMO_ROHAN',
             'ITEM_FOOD_TM_LEMBAS']
    im = Image.new('RGBA', (2 * T, len(itens) * T), (0, 0, 0, 0))

    def lamina(px, pts, larg=1):
        # lâmina diagonal: contorno, corpo e fio claro
        for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
            for d in range(-larg - 1, larg + 2):
                px.linha(x0 + d, y0, x1 + d, y1, K[0])
        for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
            for d in range(-larg, larg + 1):
                px.linha(x0 + d, y0, x1 + d, y1, K[4 + d])
            px.linha(x0 + larg, y0, x1 + larg, y1, K[7])

    for linha, item in enumerate(itens):
        for col in (0, 1):
            px = Pixel(im, col * T, linha * T)
            if item.endswith('ESPADA_ELFICA'):   # lâmina longa em folha, guarda curva, punho verde
                lamina(px, [(9, 22), (16, 15), (22, 9), (25, 6)])
                px.linha(6, 18, 12, 24, K[0]); px.linha(7, 18, 12, 23, K[6])
                px.linha(5, 26, 9, 22, verde[0]); px.linha(4, 27, 8, 23, verde[1]); px.p(3, 28, ouro[1])
            elif item.endswith('ARCO_ELFICO'):   # arco longo recurvo e corda
                for t in range(0, 23):
                    x = 8 + int(10 * (1 - ((t - 11) / 11) ** 2)); y = 4 + t
                    px.p(x - 1, y, K[0]); px.p(x, y, madeira[2]); px.p(x + 1, y, madeira[1])
                px.p(9, 3, K[0]); px.p(9, 27, K[0]); px.linha(9, 4, 9, 26, creme[2])
                px.ret(17, 14, 19, 16, verde[1])
            elif item.endswith('MACHADO_ANAO'):  # cabo curto, lâmina dupla larga
                px.linha(8, 26, 20, 10, K[0]); px.linha(9, 26, 21, 10, madeira[1]); px.linha(10, 26, 21, 11, madeira[2])
                cab = ['..oooo....', '.oMMMMo...', 'oMMLLMMo..', 'oMLLLLMMoo', 'oMMLLMMMMo',
                       '.oMMMMMMo.', '..ooMMMo..', '....ooo...']
                px.mapa(15, 3, cab, {'o': K[0], 'M': K[4], 'L': K[7]})
                px.ret(19, 9, 21, 11, ouro[1])
            elif item.endswith('CIMITARRA_ORC'):  # lâmina curva serrilhada, punho de couro
                pts = [(9, 23), (13, 17), (18, 12), (24, 9), (27, 9)]
                lamina(px, pts)
                for x, y in ((14, 18), (18, 14), (22, 11)):
                    px.p(x - 1, y + 1, K[0])
                px.linha(6, 20, 11, 25, K[0]); px.linha(4, 28, 8, 24, couro[1]); px.linha(5, 28, 9, 24, couro[0])
            elif item.endswith('COURACA_GONDOR'):  # placa de peito com a Árvore Branca
                peito = ['..oooooooooo..', '.oMMMMMMMMMMo.', 'oMMLLMMMMLLMMo', 'oMLLMMMMMMLLMo',
                         'oMMMMMMMMMMMMo', 'oMMMMMMMMMMMMo', '.oMMMMMMMMMMo.', '.oMMMMMMMMMMo.',
                         '.oMMMMMMMMMMo.', '..oMMMMMMMMo..', '..oMMMMMMMMo..', '...oooooooo...']
                px.mapa(9, 8, peito, {'o': K[0], 'M': K[4], 'L': K[6]})
                px.mapa(13, 10, ['s.s.s', '.....', '..w..', '.www.', '..w..', '..w..', '.w.w.'],
                        {'s': (240, 240, 244), 'w': (240, 240, 244)})
            elif item.endswith('ELMO_ROHAN'):   # elmo com nasal, proteção de nuca e crina
                elmo = ['....oooo....', '..ooMMMMoo..', '.oMMLLMMMMo.', 'oMMLLMMMMMMo', 'oMMMMMMMMMMo',
                        'oMMoMMMMMMMo', 'oMMoMMMMoMMo', '.oMoMMMoooMo', '.oMooMo..oMo', '..o..o....o.']
                px.mapa(9, 11, elmo, {'o': K[0], 'M': K[4], 'L': K[7]})
                for i in range(8):   # crina de cavalo branca caindo para trás
                    px.p(18 + i // 2, 9 + i, creme[2] if i % 2 else creme[1])
                px.ret(13, 10, 16, 11, ouro[1])
            else:   # lembas: bolo em folha de mallorn
                folha = ['....gggg....', '..gGGGGGGg..', '.gGGccccGGg.', 'gGGcCCCCcGGg', 'gGcCCCCCCcGg',
                         'gGcCCCCCCcGg', 'gGGcCCCCcGGg', '.gGGccccGGg.', '..gGGGGGGg..', '....gggg....']
                px.mapa(10, 11, folha, {'g': verde[0], 'G': verde[1], 'c': creme[0], 'C': creme[2]})
                px.linha(12, 16, 19, 16, creme[1])
            if col == 1:   # artefato: brilho dourado
                for x, y in ((4, 4), (27, 25), (25, 4)):
                    px.p(x, y, ouro[2]); px.p(x - 1, y, ouro[1]); px.p(x + 1, y, ouro[1])
                    px.p(x, y - 1, ouro[1]); px.p(x, y + 1, ouro[1])
    return im, itens


ESTILO_OFICINA = {
    # chão, parede/base, destaque, metal, extra
    'erebor': dict(chao=[(70, 66, 70), (88, 84, 88), (104, 100, 104)], parede=[(48, 44, 50), (96, 90, 96), (128, 122, 126)],
                   destaque=(230, 180, 60), fogo=[(160, 40, 20), (230, 120, 30), (250, 210, 90)]),
    'gondor': dict(chao=[(150, 146, 138), (178, 174, 164), (200, 196, 186)], parede=[(98, 96, 92), (196, 192, 182), (226, 224, 216)],
                   destaque=(30, 30, 40), fogo=[(150, 150, 160), (210, 210, 220), (245, 245, 250)]),
    'lothlorien': dict(chao=[(92, 70, 44), (118, 92, 58), (140, 112, 72)], parede=[(150, 140, 120), (190, 182, 160), (214, 208, 190)],
                       destaque=(232, 206, 104), fogo=[(40, 100, 60), (80, 150, 80), (150, 200, 110)]),
    'mordor': dict(chao=[(40, 32, 30), (56, 46, 42), (72, 60, 54)], parede=[(30, 26, 26), (70, 60, 56), (98, 86, 80)],
                   destaque=(200, 40, 20), fogo=[(140, 30, 10), (220, 90, 20), (250, 180, 60)]),
}


def desenhar_oficina(reino, estagio):
    """Oficina 3x3 (+ uma linha de cima para o que passa da borda): 96x128 px. Estágio 1..3."""
    e = ESTILO_OFICINA[reino]
    im = Image.new('RGBA', (3 * T, 4 * T), (0, 0, 0, 0))
    px = Pixel(im)
    O = (24, 20, 20)
    y0 = T   # a área 3x3 começa na 2ª linha
    # chão em lajotas
    for y in range(y0 + 2, 4 * T - 2):
        for x in range(2, 3 * T - 2):
            k = 1
            if reino in ('erebor', 'gondor'):
                if (y - y0) % 12 == 0 or (x + ((y - y0) // 12) * 6) % 16 == 0:
                    k = 0
                elif (x * 7 + y * 3) % 23 == 0:
                    k = 2
            elif reino == 'lothlorien':   # tábuas
                k = 0 if x % 10 == 0 else (2 if (x * 3 + y) % 31 == 0 else 1)
            else:   # terra batida e cinzas
                k = (x * 13 + y * 7) % 5 == 0 and 2 or ((x * 5 + y * 11) % 9 == 0 and 0 or 1)
            px.p(x, y, e['chao'][k])
    px.linha(1, y0 + 1, 3 * T - 2, y0 + 1, O); px.linha(1, 4 * T - 2, 3 * T - 2, 4 * T - 2, O)
    px.linha(1, y0 + 1, 1, 4 * T - 2, O); px.linha(3 * T - 2, y0 + 1, 3 * T - 2, 4 * T - 2, O)
    if estagio == 1:   # só a fundação e materiais empilhados
        for i in range(4):
            px.ret(60 + i * 6, y0 + 60 - i * 3, 64 + i * 6, y0 + 64 - i * 3, e['parede'][1])
        return im
    P = e['parede']
    if reino == 'erebor':
        # forja de pedra com fornalha e bigorna; runas douradas na parede do fundo
        px.ret(4, y0 - 10, 3 * T - 5, y0 + 14, P[1]); px.linha(4, y0 - 10, 3 * T - 5, y0 - 10, P[2])
        for x in range(4, 3 * T - 5, 8):
            px.linha(x, y0 - 10, x, y0 + 14, P[0])
        for x in range(10, 3 * T - 10, 14):
            px.mapa(x, y0 - 5, ['.d.', 'ddd', '.d.', 'd.d'], {'d': e['destaque']})
        px.ret(8, y0 + 18, 34, y0 + 44, P[0]); px.ret(12, y0 + 24, 30, y0 + 40, e['fogo'][0])
        if estagio == 3:
            px.ret(15, y0 + 28, 27, y0 + 38, e['fogo'][1]); px.ret(19, y0 + 32, 23, y0 + 37, e['fogo'][2])
        px.mapa(52, y0 + 40, ['oooooooooo', 'oMMMMMMMMo', '.ooMMMMoo.', '...oMMo...', '..oMMMMo..', '..oooooo..'],
                {'o': O, 'M': P[2]})
        px.ret(70, y0 + 66, 86, y0 + 80, P[1]); px.linha(70, y0 + 66, 86, y0 + 66, e['destaque'])
    elif reino == 'gondor':
        # casa de ofícios em alvenaria branca: colunas, mesa e estandarte negro com a Árvore
        px.ret(4, y0 - 12, 3 * T - 5, y0 + 12, P[1])
        for x in (6, 3 * T - 12):
            px.ret(x, y0 - 14, x + 5, y0 + 40, P[2]); px.linha(x, y0 - 14, x, y0 + 40, P[0])
        px.ret(38, y0 - 11, 52, y0 + 24, e['destaque']); px.linha(38, y0 + 24, 45, y0 + 28, e['destaque']); px.linha(52, y0 + 24, 45, y0 + 28, e['destaque'])
        if estagio == 3:
            px.mapa(41, y0 - 8, ['.s.s.s.s.', '..s...s..', '.........', 'w...w...w', '.w..w..w.',
                                 '..w.w.w..', '...www...', 'w...w...w', '.w..w..w.', '..wwwww..',
                                 '....w....', '....w....', '....w....', '...w.w...', '..w...w..'],
                    {'s': (240, 240, 244), 'w': (240, 240, 244)})
        px.ret(18, y0 + 50, 78, y0 + 62, (120, 90, 60)); px.linha(18, y0 + 50, 78, y0 + 50, (160, 124, 86))
        px.ret(20, y0 + 63, 22, y0 + 72, (80, 60, 40)); px.ret(74, y0 + 63, 76, y0 + 72, (80, 60, 40))
    elif reino == 'lothlorien':
        # talan: tronco claro de mallorn, folhas douradas e verdes, bancada curva
        px.ret(40, y0 - 30, 54, y0 + 40, P[1]); px.linha(40, y0 - 30, 40, y0 + 40, P[0])
        px.linha(54, y0 - 30, 54, y0 + 40, P[2])
        import random
        r = random.Random(7)
        n = 90 if estagio == 3 else 40
        for _ in range(n):
            x, y = r.randint(6, 3 * T - 8), r.randint(y0 - 30, y0 + 6)
            c = e['destaque'] if r.random() < 0.3 else e['fogo'][r.randint(0, 2)]
            px.ret(x, y, x + 2, y + 1, c)
        for t in range(40):
            x = 14 + t * 1.7; y = y0 + 66 - int(10 * (1 - ((t - 20) / 20) ** 2))
            px.ret(x, y, x + 1, y + 4, (150, 112, 70)); px.p(x, y - 1, (190, 150, 100))
    else:
        # fosso orc: paliçada de estacas, caldeirão no fogo e o Olho pintado
        for x in range(4, 3 * T - 6, 6):
            h = 14 + (x * 7) % 9
            px.ret(x, y0 + 12 - h, x + 3, y0 + 12, P[1]); px.p(x + 1, y0 + 11 - h, P[2]); px.linha(x, y0 + 12 - h, x, y0 + 12, P[0])
        px.ret(38, y0 - 6, 58, y0 + 6, P[0])
        px.mapa(42, y0 - 4, ['..ffffff..', '.ffffffff.', 'fffkkkkfff', '.ffffffff.', '..ffffff..'],
                {'f': e['destaque'], 'k': (10, 5, 5)})
        px.ret(14, y0 + 48, 40, y0 + 70, P[0]); px.ret(17, y0 + 50, 37, y0 + 56, (60, 70, 40))
        if estagio == 3:
            for x in range(14, 41, 4):
                px.ret(x, y0 + 71, x + 2, y0 + 76, e['fogo'][(x // 4) % 3])
        for i in range(5):   # sucata e lanças
            px.linha(60 + i * 5, y0 + 80, 68 + i * 5, y0 + 50, (90, 80, 74))
            px.p(68 + i * 5, y0 + 49, (200, 200, 205))
    if estagio == 2:   # meio construído: tira um pedaço
        for y in range(0, 4 * T):
            for x in range(3 * T // 2, 3 * T):
                if (x + y) % 3 == 0 and y < y0 + 40:
                    im.putpixel((x, y), (0, 0, 0, 0))
    return im


def gerar_oficinas():
    im = Image.new('RGBA', (3 * 3 * T, len(OFICINAS) * 4 * T), (0, 0, 0, 0))
    for i, (_, reino, _, _) in enumerate(OFICINAS):
        for j, estagio in enumerate((3, 2, 1)):
            im.paste(desenhar_oficina(reino, estagio), (j * 3 * T, i * 4 * T))
    return im


# ----------------------------------------------------------------------------- RAWs

def raw_tile_pages(paginas):
    linhas = ['tile_page_terra_media', '', '[OBJECT:TILE_PAGE]', '',
              'GERADO por ferramentas/gerar_graficos.py — não edite à mão.', '']
    for nome, arq, im in paginas:
        linhas += [f'[TILE_PAGE:{nome}]', f'\t[FILE:images/{arq}]', '\t[TILE_DIM:32:32]',
                   f'\t[PAGE_DIM_PIXELS:{im.width}:{im.height}]', '']
    return '\n'.join(linhas)


def raw_itens(itens):
    linhas = ['graphics_terra_media_itens', '', '[OBJECT:GRAPHICS]', '',
              'GERADO por ferramentas/gerar_graficos.py — sprites dos itens do mod (página TM_ITENS).', '']
    for y, item in enumerate(itens):
        if item.startswith('ITEM_WEAPON'):
            linhas.append(f'[WEAPON_GRAPHICS:{item}]')
            for v in ('DEFAULT', 'MATERIAL', 'WOOD_GROWN', 'WOOD', 'STONE', 'SPECIAL_MAT'):
                linhas.append(f'\t[WEAPON_GRAPHICS_{v}:TM_ITENS:0:{y}]')
            linhas.append(f'\t[WEAPON_GRAPHICS_ARTIFACT:TM_ITENS:1:{y}]')
        elif item.startswith('ITEM_ARMOR'):
            linhas.append(f'[ARMOR_GRAPHICS:TM_ITENS:0:{y}:{item}]')
        elif item.startswith('ITEM_HELM'):
            linhas.append(f'[HELM_GRAPHICS:TM_ITENS:0:{y}:{item}]')
        elif item.startswith('ITEM_FOOD'):
            linhas.append(f'[FOOD_GRAPHICS:TM_ITENS:0:{y}:{item}]')
    return '\n'.join(linhas) + '\n'


def raw_oficinas():
    linhas = ['graphics_terra_media_oficinas', '', '[OBJECT:GRAPHICS]', '',
              'GERADO por ferramentas/gerar_graficos.py — oficinas dos povos (página TM_OFICINAS).',
              'Estágio 3 = pronta, 2 e 1 = em construção (o 0 o DF monta sozinho).', '']
    for i, (token, _, _, _) in enumerate(OFICINAS):
        for j, estagio in enumerate((3, 2, 1)):
            for dy in range(4):
                for dx in range(3):
                    linhas.append(f'[TILE_GRAPHICS:TM_OFICINAS:{j * 3 + dx}:{i * 4 + dy}:WORKSHOP_CUSTOM:{token}:'
                                  f'{estagio}:{dx}:{dy}]')
        linhas.append('')
    return '\n'.join(linhas)


# símbolos e cores do modo sem gráficos (CP437) para cada oficina
ASCII_OFICINA = {
    'erebor': (["'#'", '15', "'#'"], ["'='", '30', "'+'"], ["'#'", "'_'", "'#'"], 6),   # 15 = ☼ fornalha
    'gondor': (["'|'", '30', "'|'"], ['91', "'T'", '93'], ["'|'", "'='", "'|'"], 7),
    'lothlorien': (["'*'", '6', "'*'"], ["'('", '5', "')'"], ["'~'", "'='", "'~'"], 2),
    'mordor': (["'^'", '9', "'^'"], ["'/'", "'O'", '92'], ["'^'", "'%'", "'^'"], 4),
}


def raw_edificios():
    linhas = ['building_terra_media', '', '[OBJECT:BUILDING]', '',
              'GERADO por ferramentas/gerar_graficos.py — oficina de cada povo (ART-03, v0.15). Só a entidade do',
              'reino pode construir a sua (gerar_entidades.py). Faz as receitas do mod do povo; o gráfico está em',
              'graphics/graphics_terra_media_oficinas.txt.', '']
    for token, reino, nome, _ in OFICINAS:
        linhas += [f'[BUILDING_WORKSHOP:{token}]', f'\t[NAME:{nome}]', '\t[NAME_COLOR:7:0:1]', '\t[DIM:3:3]',
                   '\t[WORK_LOCATION:2:2]', '\t[BLOCK:1:0:0:0]', '\t[BLOCK:2:0:0:0]', '\t[BLOCK:3:0:0:0]']
        linhas_ascii = ASCII_OFICINA[reino]
        cor = linhas_ascii[3]
        for estagio in (1, 2, 3):
            for y, lin in enumerate(linhas_ascii[:3]):
                linhas.append(f'\t[TILE:{estagio}:{y + 1}:' + ':'.join(lin) + ']')
                linhas.append(f'\t[COLOR:{estagio}:{y + 1}:' + ':'.join([f'{cor}:0:{1 if estagio == 3 else 0}'] * 3) + ']')
        linhas += ['\t[BUILD_ITEM:1:NONE:NONE:NONE:NONE][BUILDMAT][CAN_USE_ARTIFACT]', '']
    return '\n'.join(linhas)


# ----------------------------------------------------------------------------- prévia (só para conferir)

def previa(df, pasta, paginas):
    """Monta bonecos com o sprite do DF + insígnia (NÃO vai para o mod: usa os sprites do jogador)."""
    os.makedirs(pasta, exist_ok=True)
    ins = paginas['TM_INSIGNIAS']
    tela = Image.new('RGBA', (8 * T, 3 * T), (60, 60, 60, 255))
    for i, (povo, reino) in enumerate(POVOS):
        p = povo.lower()
        base = caminho_vanilla(df, 'vanilla_creatures_graphics', 'graphics', 'images', p)
        corpo = Image.open(os.path.join(base, f'{p}_body.png')).convert('RGBA')
        roupa = Image.open(os.path.join(base, f'{p}_wearables.png')).convert('RGBA')
        for col, linha in ((0, 1), (1, 2)):
            b = Image.new('RGBA', (T, T))
            b.alpha_composite(corpo.crop((4 * T, linha * T, 5 * T, (linha + 1) * T)))
            b.alpha_composite(roupa.crop((T, 13 * T, 2 * T, 14 * T)))   # túnica simples
            b.alpha_composite(ins.crop((col * T, i * T, (col + 1) * T, (i + 1) * T)))
            tela.alpha_composite(b, ((i * 2 + col) * T, 0))
            if povo == 'HUMAN':
                c = Image.new('RGBA', (T, T))
                c.alpha_composite(corpo.crop((4 * T, linha * T, 5 * T, (linha + 1) * T)))
                c.alpha_composite(roupa.crop((2 * T, 6 * T, 3 * T, 7 * T)))
                c.alpha_composite(ins.crop((col * T, 4 * T, (col + 1) * T, 5 * T)))
                tela.alpha_composite(c, ((i * 2 + col) * T, T))
    tela.resize((tela.width * 4, tela.height * 4), Image.NEAREST).save(os.path.join(pasta, 'previa_insignias.png'))
    for nome in ('TM_ITENS', 'TM_OFICINAS'):
        im = paginas[nome]
        f = Image.new('RGBA', im.size, (60, 60, 60, 255))
        f.alpha_composite(im)
        f.resize((im.width * (4 if nome == 'TM_ITENS' else 2), im.height * (4 if nome == 'TM_ITENS' else 2)),
                 Image.NEAREST).save(os.path.join(pasta, f'previa_{nome.lower()}.png'))
    print('prévias em', pasta)


# ----------------------------------------------------------------------------- principal

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--df', default='/mnt/e/Games/Dwarf Fortress')
    ap.add_argument('--previa', help='pasta onde montar imagens de conferência (com os sprites do DF)')
    args = ap.parse_args()
    graf = caminho_vanilla(args.df, 'vanilla_creatures_graphics', 'graphics')
    if not os.path.isdir(graf):
        sys.exit(f'gráficos do DF não encontrados em {graf} (use --df)')
    os.makedirs(SAIDA_IMG, exist_ok=True)

    # criaturas
    blocos = ['graphics_terra_media_criaturas', '', '[OBJECT:GRAPHICS]', '',
              'GERADO por ferramentas/gerar_graficos.py a partir dos gráficos do DF — não edite à mão.',
              'Povos dos reinos com uniformes nas cores do reino, insígnia e os itens do mod (ART-02, ART-04).', '']
    for povo, reino in POVOS:
        p = povo.lower()
        texto = ler_txt(os.path.join(graf, f'graphics_creatures_{p}.txt'))
        texto = texto[texto.index('[CREATURE_GRAPHICS:'):]
        arqs = {}
        for tipo in ('body', 'hair'):
            orig = os.path.join(graf, 'images', p, f'{p}_{tipo}_palettes.png')
            if os.path.exists(orig):
                arqs[tipo] = f'tm_{p}_{tipo}_palettes.png'
                Image.open(orig).save(os.path.join(SAIDA_IMG, arqs[tipo]))
        orig = os.path.join(graf, 'images', p, f'{p}_clothes_palettes.png')
        arqs['clothes'] = f'tm_{p}_clothes_palettes.png'
        Image.open(orig).save(os.path.join(SAIDA_IMG, arqs['clothes']))
        texto = transformar_criatura(texto, povo, reino, arqs)
        restantes = re.findall(r'\[LS_PALETTE_FILE:images/(?!tm_)[^\]]*\]', texto)
        if restantes:
            sys.exit(f'{povo}: paleta sem cópia no mod: {restantes[:3]}')
        blocos.append(texto.rstrip() + '\n')
    gravar_txt(os.path.join(SAIDA, 'graphics_terra_media_criaturas.txt'), '\n'.join(blocos))

    # páginas de arte nossa
    insignias = gerar_insignias(args.df)
    itens_im, itens = gerar_itens(args.df)
    oficinas = gerar_oficinas()
    paginas = [('TM_INSIGNIAS', 'tm_insignias.png', insignias), ('TM_ITENS', 'tm_itens.png', itens_im),
               ('TM_OFICINAS', 'tm_oficinas.png', oficinas)]
    for _, arq, im in paginas:
        im.save(os.path.join(SAIDA_IMG, arq))
    gravar_txt(os.path.join(SAIDA, 'tile_page_terra_media.txt'), raw_tile_pages(paginas))
    gravar_txt(os.path.join(SAIDA, 'graphics_terra_media_itens.txt'), raw_itens(itens))
    gravar_txt(os.path.join(SAIDA, 'graphics_terra_media_oficinas.txt'), raw_oficinas())
    gravar_txt(os.path.join(SAIDA_OBJ, 'building_terra_media.txt'), raw_edificios())
    if args.previa:
        previa(args.df, args.previa, {n: im for n, _, im in paginas})
    print('gráficos gerados em', SAIDA)


if __name__ == '__main__':
    main()
