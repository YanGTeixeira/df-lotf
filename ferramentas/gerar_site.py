#!/usr/bin/env python3
"""Gera o site do mod (GitHub Pages, v1.0) a partir de site/.

  site/modelo.html            moldura comum (cabeçalho, menu, rodapé)
  site/paginas/<idioma>/*.html conteúdo de cada página; a 1ª linha é <!--meta {json}--> com titulo e descricao
                               (e "sumario": true para montar o índice a partir dos <h2 id=...>)
  site/estilo.css, site/img/  copiados como estão

Marcadores aceitos no conteúdo e no modelo: {{versao}} {{baixar}} {{repo}} {{raiz}} {{site}}.
Saída: dist/site/ (ou a pasta passada como argumento). O workflow .github/workflows/site.yml publica essa pasta.

Uso: python3 ferramentas/gerar_site.py [saida]
"""
import html
import json
import os
import re
import shutil
import sys

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FONTE = os.path.join(RAIZ, 'site')
REPO = 'https://github.com/YanGTeixeira/df-lotf'
SITE = 'https://yangteixeira.github.io/df-lotf/'
BAIXAR = REPO + '/releases/latest/download/terra-media.zip'

# id da página -> arquivo em PT (raiz) e em EN (en/)
PAGINAS = [
    ('inicio', 'index.html', 'index.html'),
    ('instalar', 'instalar.html', 'install.html'),
    ('como-jogar', 'como-jogar.html', 'how-to-play.html'),
    ('multiplayer', 'multiplayer.html', 'multiplayer.html'),
    ('ajuda', 'ajuda.html', 'help.html'),
]
MENU = {
    'pt': {'inicio': 'Início', 'instalar': 'Instalar', 'como-jogar': 'Como jogar', 'multiplayer': 'Multiplayer',
           'ajuda': 'Ajuda'},
    'en': {'inicio': 'Home', 'instalar': 'Install', 'como-jogar': 'How to play', 'multiplayer': 'Multiplayer',
           'ajuda': 'Help'},
}
TEXTOS = {
    'pt': {'nome': 'Terra-média: Reinos', 'outro': 'English', 'outro_lang': 'en', 'baixar': 'Baixar',
           'sumario': 'Nesta página', 'menu': 'Menu', 'pular': 'Pular para o conteúdo',
           'rodape': 'Projeto de fã, sem fins lucrativos. Não é afiliado à Tolkien Estate, à Middle-earth '
                     'Enterprises nem à Bay 12 Games. Código e arte do mod sob a licença MIT — Yan Guilherme '
                     'Teixeira.',
           'codigo': 'Código no GitHub', 'problema': 'Relatar um problema'},
    'en': {'nome': 'Middle-earth: Realms', 'outro': 'Português', 'outro_lang': 'pt', 'baixar': 'Download',
           'sumario': 'On this page', 'menu': 'Menu', 'pular': 'Skip to content',
           'rodape': 'Non-profit fan project. Not affiliated with the Tolkien Estate, Middle-earth Enterprises '
                     'or Bay 12 Games. Mod code and art under the MIT license — Yan Guilherme Teixeira.',
           'codigo': 'Source on GitHub', 'problema': 'Report a problem'},
}


def versao():
    with open(os.path.join(RAIZ, 'mod', 'info.txt'), encoding='utf-8') as f:
        m = re.search(r'\[DISPLAYED_VERSION:([^\]]+)\]', f.read())
    return m.group(1)


def ler_pagina(lang, pid):
    with open(os.path.join(FONTE, 'paginas', lang, pid + '.html'), encoding='utf-8') as f:
        texto = f.read()
    m = re.match(r'<!--meta (\{.*?\})-->\n', texto, re.S)
    if not m:
        sys.exit(f'site/paginas/{lang}/{pid}.html: falta a 1ª linha <!--meta {{...}}-->')
    return json.loads(m.group(1)), texto[m.end():]


def sumario(corpo, titulo):
    itens = re.findall(r'<h2 id="([^"]+)">(.*?)</h2>', corpo, re.S)
    if not itens:
        return ''
    lis = ''.join(f'<li><a href="#{i}">{re.sub(r"<[^>]+>", "", t)}</a></li>' for i, t in itens)
    return f'<nav class="sumario" aria-label="{titulo}"><p>{titulo}</p><ol>{lis}</ol></nav>'


def main():
    saida = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else os.path.join(RAIZ, 'dist', 'site'))
    if os.path.isdir(saida):
        shutil.rmtree(saida)
    os.makedirs(os.path.join(saida, 'en'))
    shutil.copytree(os.path.join(FONTE, 'img'), os.path.join(saida, 'img'))
    shutil.copy(os.path.join(FONTE, 'estilo.css'), saida)
    with open(os.path.join(FONTE, 'modelo.html'), encoding='utf-8') as f:
        modelo = f.read()
    v = versao()
    ids_vistos = set()
    for lang in ('pt', 'en'):
        tx = TEXTOS[lang]
        raiz = '' if lang == 'pt' else '../'
        for pid, arq_pt, arq_en in PAGINAS:
            meta, corpo = ler_pagina(lang, pid)
            arq = arq_pt if lang == 'pt' else arq_en
            outro = ('en/' + arq_en) if lang == 'pt' else ('../' + arq_pt)
            menu = []
            for p2, a_pt, a_en in PAGINAS:
                alvo = a_pt if lang == 'pt' else a_en
                atual = ' aria-current="page"' if p2 == pid else ''
                menu.append(f'<li><a href="{alvo}"{atual}>{MENU[lang][p2]}</a></li>')
            for i in re.findall(r'<h2 id="([^"]+)">', corpo):
                if (lang, pid, i) in ids_vistos:
                    sys.exit(f'{lang}/{pid}: id repetido "{i}"')
                ids_vistos.add((lang, pid, i))
            subs = {
                'lang': 'pt-BR' if lang == 'pt' else 'en',
                'titulo': html.escape(meta['titulo']),
                'titulo_pagina': html.escape(meta['titulo'] if pid != 'inicio' else tx['nome']),
                'descricao': html.escape(meta['descricao']),
                'nome': tx['nome'],
                'menu': '\n          '.join(menu),
                'outro_idioma': outro, 'outro_nome': tx['outro'], 'outro_lang': tx['outro_lang'],
                'rotulo_baixar': tx['baixar'], 'rotulo_menu': tx['menu'], 'pular': tx['pular'],
                'rodape': tx['rodape'], 'rotulo_codigo': tx['codigo'], 'rotulo_problema': tx['problema'],
                'sumario': sumario(corpo, tx['sumario']) if meta.get('sumario') else '',
                'classe': 'pagina-' + pid,
                'canonico': SITE + ('' if lang == 'pt' else 'en/') + ('' if arq == 'index.html' else arq),
                'mapa': 'img/mapa-%s.jpg' % lang,
            }
            pagina = modelo.replace('{{conteudo}}', corpo)
            for k, val in subs.items():
                pagina = pagina.replace('{{%s}}' % k, val)
            for k, val in {'versao': v, 'baixar': BAIXAR, 'repo': REPO, 'raiz': raiz, 'site': SITE}.items():
                pagina = pagina.replace('{{%s}}' % k, val)
            sobra = re.findall(r'\{\{[a-z_]+\}\}', pagina)
            if sobra:
                sys.exit(f'{lang}/{pid}: marcador desconhecido {sobra}')
            destino = os.path.join(saida, arq if lang == 'pt' else os.path.join('en', arq))
            with open(destino, 'w', encoding='utf-8') as f:
                f.write(pagina)
    # links internos quebrados?
    problemas = []
    for raiz_dir, _, arquivos in os.walk(saida):
        for a in arquivos:
            if not a.endswith('.html'):
                continue
            caminho = os.path.join(raiz_dir, a)
            with open(caminho, encoding='utf-8') as f:
                conteudo = f.read()
            for href in re.findall(r'(?:href|src)="([^"#:]+)(?:#[^"]*)?"', conteudo):
                if not os.path.exists(os.path.normpath(os.path.join(raiz_dir, href))):
                    problemas.append(f'{os.path.relpath(caminho, saida)}: {href}')
            for ancora_arq, ancora in re.findall(r'href="([^"#:]*)#([^"]+)"', conteudo):
                alvo = os.path.normpath(os.path.join(raiz_dir, ancora_arq)) if ancora_arq else caminho
                with open(alvo, encoding='utf-8') as f:
                    if f'id="{ancora}"' not in f.read():
                        problemas.append(f'{os.path.relpath(caminho, saida)}: #{ancora} não existe em {ancora_arq or a}')
    if problemas:
        sys.exit('links quebrados:\n  ' + '\n  '.join(problemas))
    print(f'site gerado em {saida} (versão {v})')


if __name__ == '__main__':
    main()
