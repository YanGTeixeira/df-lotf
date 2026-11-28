#!/usr/bin/env python3
"""Auditoria do dicionário do dfint (INT-06).

Lê o dictionary.csv do dfint (cp850, uma entrada "original","tradução" por linha) e procura traduções que quebram
as telas do DF:
  sem_traducao   - frase em inglês copiada igual (ex.: "Early " -> "Early ", vira "Early Primavera")
  espaco_perdido - espaço do começo/fim perdido (palavras grudadas: "deMadeira")
  espaco_extra   - espaço acrescentado no começo/fim (espaço duplo, texto um caractere mais largo)
  pontuacao      - hífen/dois-pontos/vírgula do fim perdidos ("Mid-" -> "MID")
  marcas         - marcas de cor [C:x:y:z] ou de tecla diferentes do original
  numeros        - números/curingas (%s, %d) diferentes do original
  caixa          - tradução toda em maiúsculas quando o original não é (ou o contrário)
  larga          - texto curto de interface que cresce demais (risco de corte em largura fixa)
  complemento    - entradas que o dicionário complementar do mod corrige (e se já estão instaladas)

Uso: python3 ferramentas/auditar_dfint.py [dictionary.csv] [--md saida.md]
Sem caminho, usa o dfint da instalação do DF (variável DF_DIR ou /mnt/e/Games/Dwarf Fortress).
"""
import csv
import io
import os
import re
import sys
from collections import defaultdict

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
COMPLEMENTO = os.path.join(RAIZ, 'mod', 'dfint', 'complemento_pt.csv')

MARCA = re.compile(r'\[[A-Z]:[^\]]*\]')
NUMERO = re.compile(r'%[0-9.]*[sdif]|\d+')
PALAVRA = re.compile(r'[A-Za-z]{3,}')
# palavras que costumam ficar iguais em PT (nomes, siglas, termos do jogo)
IGUAIS_OK = {
    'ok', 'dwarf fortress', 'dfhack', 'fps', 'gps', 'id', 'x', 'esc', 'enter', 'tab', 'shift', 'ctrl', 'alt',
    'normal', 'total', 'menu', 'local', 'animal', 'metal', 'real', 'mineral', 'cobalt', 'hospital', 'bar',
    'legendary', 'ranger', 'zoom', 'status', 'item', 'mode', 'sol', 'fan', 'radar',
}


def ler_csv(caminho, codificacao='cp850'):
    with open(caminho, 'rb') as f:
        bruto = f.read()
    texto = bruto.decode(codificacao, errors='replace')
    linhas = []
    leitor = csv.reader(io.StringIO(texto), quotechar='"', escapechar=None, doublequote=True)
    for n, campos in enumerate(leitor, 1):
        if len(campos) >= 2:
            linhas.append((n, campos[0], campos[1]))
    return linhas


def eh_interface_curta(orig):
    return len(orig) <= 24 and '[' not in orig


def auditar(entradas):
    achados = defaultdict(list)
    for n, o, t in entradas:
        if not o:
            continue
        palavras = PALAVRA.findall(o)
        if o == t and palavras and o.strip().lower() not in IGUAIS_OK and not o.strip().isupper():
            achados['sem_traducao'].append((n, o, t))
        if (o[:1] == ' ' and t[:1] != ' ') or (o[-1:] == ' ' and t[-1:] != ' '):
            achados['espaco_perdido'].append((n, o, t))
        elif (t[:1] == ' ' and o[:1] != ' ') or (t[-1:] == ' ' and o[-1:] != ' '):
            achados['espaco_extra'].append((n, o, t))
        for p in '-:,.':
            if o.rstrip().endswith(p) and not t.rstrip().endswith(p) and len(o) < 40:
                achados['pontuacao'].append((n, o, t))
                break
        if sorted(MARCA.findall(o)) != sorted(MARCA.findall(t)):
            achados['marcas'].append((n, o, t))
        if sorted(NUMERO.findall(o)) != sorted(NUMERO.findall(t)):
            achados['numeros'].append((n, o, t))
        letras_o = [c for c in o if c.isalpha()]
        letras_t = [c for c in t if c.isalpha()]
        if len(letras_o) >= 3 and len(letras_t) >= 3:
            if t.isupper() and not o.isupper():
                achados['caixa'].append((n, o, t))
        if eh_interface_curta(o) and len(o.strip()) >= 3 and len(t) > max(len(o) * 1.6, len(o) + 6):
            achados['larga'].append((n, o, t))
    return achados


def comparar_complemento(entradas):
    if not os.path.exists(COMPLEMENTO):
        return []
    atual = {o: t for _, o, t in entradas}
    out = []
    for _, o, t in ler_csv(COMPLEMENTO, 'utf-8'):
        if o.startswith('#'):
            continue
        out.append((o, atual.get(o), t, atual.get(o) == t))
    return out


def main():
    args = [a for a in sys.argv[1:]]
    md = None
    if '--md' in args:
        i = args.index('--md')
        md = args[i + 1]
        del args[i:i + 2]
    df = os.environ.get('DF_DIR', '/mnt/e/Games/Dwarf Fortress')
    caminho = args[0] if args else os.path.join(df, 'dfint-data', 'dictionary.csv')
    entradas = ler_csv(caminho)
    achados = auditar(entradas)
    comp = comparar_complemento(entradas)
    linhas = [f'# Auditoria do dicionário do dfint', '',
              f'Arquivo: `{os.path.basename(caminho)}` — {len(entradas)} entradas.', '',
              '| Tipo | Entradas |', '|---|---|']
    for tipo in ('sem_traducao', 'espaco_perdido', 'espaco_extra', 'pontuacao', 'marcas', 'numeros', 'caixa', 'larga'):
        linhas.append(f'| {tipo} | {len(achados[tipo])} |')
    if comp:
        inst = sum(1 for c in comp if c[3])
        linhas.append(f'| complemento do mod | {len(comp)} ({inst} instaladas) |')
    for tipo in ('sem_traducao', 'espaco_perdido', 'espaco_extra', 'pontuacao', 'marcas', 'numeros', 'caixa', 'larga'):
        lista = achados[tipo]
        if not lista:
            continue
        linhas += ['', f'## {tipo} (primeiras 40 de {len(lista)})', '']
        for n, o, t in lista[:40]:
            linhas.append(f'- l.{n}: `{o!r}` → `{t!r}`')
    saida = '\n'.join(linhas) + '\n'
    if md:
        with open(md, 'w', encoding='utf-8') as f:
            f.write(saida)
        print(f'relatório -> {md}')
    else:
        print(saida)
    return 0


if __name__ == '__main__':
    sys.exit(main())
