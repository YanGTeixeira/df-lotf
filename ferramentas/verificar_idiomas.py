#!/usr/bin/env python3
"""Confere a localização do mod (roda fora do jogo, sem dependências).

1. pt.lua e en.lua têm as mesmas chaves e os mesmos parâmetros ({nome}) em cada texto;
2. toda chave citada literalmente no código existe no catálogo PT;
3. "lint": textos visíveis escritos direto no código das telas (devem virar chaves).

Uso: python3 ferramentas/verificar_idiomas.py   (sai com código 1 se houver problema)
"""
import os
import re
import sys

RAIZ = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'mod')
IDIOMAS = os.path.join(RAIZ, 'scripts_modinstalled', 'internal', 'terra-media', 'idiomas')
PREFIXOS = ('mod', 'idioma', 'geral', 'botao', 'console', 'reino', 'regiao', 'terreno', 'arte', 'tipo_regiao',
            'painel', 'pop', 'recurso', 'indice', 'modificador', 'barra', 'mapa', 'titulo', 'sala', 'sinc', 'aviso',
            'motivo', 'rede', 'mundo', 'evento', 'devolucao', 'embarque', 'proposta', 'tratado', 'relacao',
            'noticia', 'ia', 'diplo', 'carga', 'erro', 'regras', 'placar', 'mercadoria',
            # v0.9..v0.11
            'guerra', 'exercito', 'relatorio', 'acontecimento', 'raca', 'povo', 'historico', 'tecnologia',
            'estrutura', 'tec', 'feito', 'ocupar', 'vitoria')
# telas e widgets: onde texto visível não pode estar escrito direto
TELAS = [
    os.path.join(RAIZ, 'scripts_modactive', 'terra-media', 'painel.lua'),
    os.path.join(RAIZ, 'scripts_modactive', 'terra-media', 'mapa.lua'),
    os.path.join(RAIZ, 'scripts_modactive', 'terra-media', 'diplomacia.lua'),
    os.path.join(RAIZ, 'scripts_modactive', 'terra-media', 'tecnologias.lua'),
    os.path.join(RAIZ, 'scripts_modactive', 'terra-media', 'exercito.lua'),
    os.path.join(RAIZ, 'scripts_modactive', 'terra-media.lua'),
    os.path.join(RAIZ, 'scripts_modinstalled', 'terra-media', 'sala.lua'),
    os.path.join(RAIZ, 'scripts_modinstalled', 'terra-media', 'nova-partida.lua'),
    os.path.join(RAIZ, 'scripts_modinstalled', 'terra-media', 'placar.lua'),
    os.path.join(RAIZ, 'scripts_modinstalled', 'internal', 'terra-media', 'tema.lua'),
    os.path.join(RAIZ, 'scripts_modinstalled', 'internal', 'terra-media', 'multiplayer.lua'),
    os.path.join(RAIZ, 'scripts_modinstalled', 'internal', 'terra-media', 'sala.lua'),
    os.path.join(RAIZ, 'scripts_modinstalled', 'internal', 'terra-media', 'diplomacia.lua'),
    os.path.join(RAIZ, 'scripts_modinstalled', 'internal', 'terra-media', 'mundo.lua'),
    os.path.join(RAIZ, 'scripts_modinstalled', 'internal', 'terra-media', 'ia.lua'),
    os.path.join(RAIZ, 'scripts_modinstalled', 'internal', 'terra-media', 'partida.lua'),
    os.path.join(RAIZ, 'scripts_modinstalled', 'internal', 'terra-media', 'regras.lua'),
]
# literais permitidos nas telas (não são texto para o jogador)
PERMITIDOS = {'Enter', 'Tab', 'Jogador ', 'aliança'}   # 'aliança': conserto de notícias antigas

RE_INICIO = re.compile(r"^\s*\[\s*'([^']+)'\s*\]\s*=", re.M)
RE_PARAM = re.compile(r'\{([A-Za-z_0-9]+)\}')


def ler_catalogo(idioma):
    texto = open(os.path.join(IDIOMAS, idioma + '.lua'), encoding='utf-8').read()
    texto = texto[texto.index('TEXTOS = {'):]
    cat = {}
    # cada entrada vai do seu "['chave'] =" até o início da próxima
    partes = RE_INICIO.split(texto)[1:]
    for chave, valor in zip(partes[0::2], partes[1::2]):
        valor = '\n'.join(l for l in valor.split('\n') if not l.strip().startswith('--'))
        if chave in cat:
            print(f'[{idioma}] chave repetida: {chave}')
        # parâmetros de todas as variantes (plural: um/varios)
        params = set(RE_PARAM.findall(re.sub(r'\b(um|varios)\s*=', '', valor)))
        cat[chave] = params
    return cat


def sem_comentarios(linha):
    # remove comentário de linha (ignora '--' dentro de strings de forma simples)
    fora, aspas = [], None
    i = 0
    while i < len(linha):
        c = linha[i]
        if aspas:
            fora.append(c)
            if c == '\\':
                fora.append(linha[i + 1:i + 2])
                i += 1
            elif c == aspas:
                aspas = None
        elif c in '\'"':
            aspas = c
            fora.append(c)
        elif linha.startswith('--', i):
            break
        else:
            fora.append(c)
        i += 1
    return ''.join(fora)


def arquivos_lua():
    for base, _, nomes in os.walk(RAIZ):
        for n in nomes:
            if n.endswith('.lua') and 'idiomas' not in base and n != 'testes.lua' and n != 'mapa_arte.lua':
                yield os.path.join(base, n)


def main():
    problemas = 0
    pt, en = ler_catalogo('pt'), ler_catalogo('en')
    for k in sorted(set(pt) - set(en)):
        print(f'falta em en.lua: {k}'); problemas += 1
    for k in sorted(set(en) - set(pt)):
        print(f'falta em pt.lua: {k}'); problemas += 1
    for k in sorted(set(pt) & set(en)):
        if pt[k] != en[k]:
            print(f'parâmetros diferentes em {k}: pt={sorted(pt[k])} en={sorted(en[k])}'); problemas += 1

    re_chave = re.compile(r"'@?((?:%s)\.[A-Za-z_0-9.]+)'" % '|'.join(PREFIXOS))
    usadas = set()
    for caminho in arquivos_lua():
        for n, linha in enumerate(open(caminho, encoding='utf-8'), 1):
            for m in re_chave.finditer(sem_comentarios(linha)):
                chave = m.group(1)
                if chave.endswith('.') or chave.endswith('.json'):
                    continue   # prefixo de chave dinâmica ('reino.' .. id) ou nome de arquivo
                usadas.add(chave)
                if chave not in pt:
                    print(f'{os.path.relpath(caminho, RAIZ)}:{n}: chave inexistente {chave}'); problemas += 1

    re_literal = re.compile(r"'((?:[^'\\]|\\.)*)'")
    for caminho in TELAS:
        for n, linha in enumerate(open(caminho, encoding='utf-8'), 1):
            limpa = sem_comentarios(linha)
            if (re.search(r'^\s*(desc|focus_path|view_id|viewscreens)\s*=', limpa) or 'reqscript(' in limpa
                    or 'require(' in limpa or 'printerr(' in limpa):
                continue
            for m in re_literal.finditer(limpa):
                s = m.group(1)
                if s in PERMITIDOS or re_chave.fullmatch("'" + s + "'"):
                    continue
                # texto para pessoas: tem uma palavra com 3+ letras começando em maiúscula, ou acento, ou 2+ palavras
                if re.search(r'[À-ÿ]', s) or re.search(r'\b[A-Z][a-z]{2,}', s) or re.search(r'[a-z]{3,} [a-z]{3,}', s):
                    print(f'{os.path.relpath(caminho, RAIZ)}:{n}: texto fixo: {s!r}'); problemas += 1

    print(f'{len(pt)} chaves em pt, {len(en)} em en, {len(usadas)} citadas no código; {problemas} problema(s)')
    return 1 if problemas else 0


if __name__ == '__main__':
    sys.exit(main())
