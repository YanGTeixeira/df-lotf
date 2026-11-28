#!/usr/bin/env python3
"""Gera mod/objects/entity_terra_media.txt: uma entidade RAW por reino (TM_EREBOR, TM_GONDOR, TM_LOTHLORIEN,
TM_MORDOR), todas jogáveis em modo fortaleza (SITE_CONTROLLABLE).

Como (pesquisa P-03/P-04):
- a BASE é a entidade anã do DF (MOUNTAIN): é ela que tem tudo o que o modo fortaleza precisa (picareta,
  oficinas, reações, profissões, cargos como líder da expedição/prefeito/gerente);
- da entidade original de cada povo vêm a criatura, a língua, os biomas, os tipos de local, a ética, os valores,
  a religião, a cor e o equipamento (armas/armaduras), além das marcas de cultura (madeira, animais bons/maus...);
- o mod controla a guerra (D-19, GUE-*): as marcas de agressão nativa do DF (cerco, roubo de crianças/itens,
  emboscada) são retiradas, senão um reino atacaria outro sozinho;
- MAX_STARTING_CIV_NUMBER:1 — cada reino é UMA civilização no mundo.

Lê os RAWs da instalação do DF (não copiamos o arquivo do jogo à mão). Uso:
    python3 ferramentas/gerar_entidades.py [--df "/mnt/e/Games/Dwarf Fortress"]
"""
import argparse
import os
import re
import sys

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SAIDA = os.path.join(RAIZ, 'mod', 'objects', 'entity_terra_media.txt')

# reino -> (entidade do mod, entidade original do povo)
REINOS = [
    ('TM_EREBOR', 'MOUNTAIN'),
    ('TM_GONDOR', 'PLAINS'),
    ('TM_LOTHLORIEN', 'FOREST'),
    ('TM_MORDOR', 'EVIL'),
]

# fichas que vêm da entidade do povo (substituem as da base)
DO_POVO = {
    'CREATURE', 'TRANSLATION',
    'WEAPON', 'AMMO', 'ARMOR', 'HELM', 'GLOVES', 'SHOES', 'PANTS', 'SHIELD',
    'DEFAULT_SITE_TYPE', 'LIKES_SITE', 'TOLERATES_SITE', 'START_BIOME', 'EXCLUSIVE_START_BIOME',
    'SETTLEMENT_BIOME', 'BIOME_SUPPORT',
    'ETHIC', 'VALUE', 'RELIGION', 'RELIGION_SPHERE', 'FRIENDLY_COLOR', 'ACTIVE_SEASON',
    'SPHERE_ALIGNMENT', 'ART_FACET_MODIFIER', 'ART_IMAGE_ELEMENT_MODIFIER', 'ITEM_IMPROVEMENT_MODIFIER',
    'WOOD_WEAPONS', 'WOOD_ARMOR', 'USE_GOOD_ANIMALS', 'USE_GOOD_PLANTS', 'USE_GOOD_WOOD', 'USE_EVIL_ANIMALS',
    'USE_EVIL_PLANTS', 'USE_EVIL_WOOD', 'USE_ANY_PET_RACE', 'USE_NON_EXOTIC_PET_RACE', 'IMPROVED_BOWS',
    'AT_PEACE_WITH_WILDLIFE', 'ABUSE_BODIES', 'RIVER_PRODUCTS', 'OCEAN_PRODUCTS', 'OUTDOOR_ORCHARDS',
    'OUTDOOR_FARMING', 'TREE_CAP_DIPLOMACY', 'MERCHANT_NOBILITY',
    # cultivo: o gerador rejeita o mundo (BAD_FARMER) se um povo "agricultor" nascer sem plantas cultiváveis
    'INDOOR_FARMING', 'OUTDOOR_GARDENS', 'INDOOR_GARDENS', 'INDOOR_ORCHARDS',
}
# fichas retiradas de todas as entidades do mod
RETIRAR = {'SIEGER', 'SIEGE_SKILLED_MINERS', 'BABYSNATCHER', 'ITEM_THIEF', 'AMBUSHER', 'MAX_STARTING_CIV_NUMBER',
           'EXCLUSIVE_START_BIOME'}
# v0.13 (ITE-02, ITE-05): equipamentos e receitas do mod de cada povo (item_/reaction_terra_media.txt);
# v0.15 (ART-03): a oficina do povo (building_terra_media.txt, gerado por gerar_graficos.py)
EXTRAS = {
    'TM_EREBOR': ['[PERMITTED_BUILDING:TM_OFICINA_EREBOR]', '[WEAPON:ITEM_WEAPON_TM_MACHADO_ANAO]', '[PERMITTED_REACTION:TM_BALSAMO_ATHELAS]'],
    'TM_GONDOR': ['[PERMITTED_BUILDING:TM_OFICINA_GONDOR]', '[ARMOR:ITEM_ARMOR_TM_COURACA_GONDOR:COMMON]', '[HELM:ITEM_HELM_TM_ELMO_ROHAN:COMMON]',
                  '[PERMITTED_REACTION:TM_PRATA_FINA]', '[PERMITTED_REACTION:TM_BALSAMO_ATHELAS]'],
    'TM_LOTHLORIEN': ['[PERMITTED_BUILDING:TM_OFICINA_LOTHLORIEN]', '[WEAPON:ITEM_WEAPON_TM_ESPADA_ELFICA]', '[WEAPON:ITEM_WEAPON_TM_ARCO_ELFICO]',
                      '\t[AMMO:ITEM_AMMO_ARROWS]', '[PERMITTED_REACTION:TM_PRATA_FINA]',
                      '[PERMITTED_REACTION:TM_LEMBAS]', '[PERMITTED_REACTION:TM_BALSAMO_ATHELAS]'],
    'TM_MORDOR': ['[PERMITTED_BUILDING:TM_OFICINA_MORDOR]', '[WEAPON:ITEM_WEAPON_TM_CIMITARRA_ORC]', '[PERMITTED_REACTION:TM_FERRO_NEGRO]'],
}
# fichas que só existem uma vez (as outras repetem: WEAPON, ETHIC...)
UNICAS = {'CREATURE', 'TRANSLATION', 'DEFAULT_SITE_TYPE', 'FRIENDLY_COLOR', 'RELIGION'}

FICHA = re.compile(r'\[([A-Z0-9_]+)(?::[^\]]*)?\]')


def ler_entidades(caminho):
    """{id: [linhas]} — cada linha guarda o texto original (com tabulação)."""
    entidades, atual = {}, None
    with open(caminho, encoding='latin-1') as f:
        for linha in f:
            linha = linha.rstrip('\r\n')
            m = re.match(r'\s*\[ENTITY:([A-Z0-9_]+)\]', linha)
            if m:
                atual = m.group(1)
                entidades[atual] = []
                continue
            if atual and linha.strip():
                entidades[atual].append(linha)
    return entidades


def nome_ficha(linha):
    m = FICHA.search(linha)
    return m.group(1) if m else None


def grupos(linhas):
    """Agrupa cada ficha com as linhas mais recuadas logo abaixo dela (ex.: WEAPON + AMMO; POSITION + filhos)."""
    res = []
    for linha in linhas:
        recuo = len(linha) - len(linha.lstrip('\t'))
        if res and recuo > 1 and res[-1]['recuo'] < recuo:
            res[-1]['linhas'].append(linha)
        else:
            res.append({'nome': nome_ficha(linha), 'recuo': recuo, 'linhas': [linha]})
    return res


def compor(base, povo, id_mod):
    gb, gp = grupos(base), grupos(povo)
    saida = []
    inseridos = False
    do_povo = []
    for g in gp:
        if g['nome'] == 'EXCLUSIVE_START_BIOME':
            # "exclusivo" brigaria com a civilização original do mesmo povo: vira bioma inicial comum
            g = {'nome': 'START_BIOME', 'recuo': g['recuo'],
                 'linhas': [l.replace('EXCLUSIVE_START_BIOME', 'START_BIOME') for l in g['linhas']]}
        if g['nome'] in DO_POVO and g['nome'] not in RETIRAR:
            do_povo.append(g)
    for g in gb:
        n = g['nome']
        if n in RETIRAR:
            continue
        if n in DO_POVO:
            # no lugar da primeira ficha "do povo" da base, entram todas as do povo, na ordem original
            if not inseridos:
                saida.extend(do_povo)
                inseridos = True
            continue
        saida.append(g)
    if not inseridos:
        saida.extend(do_povo)
    # garante as marcas de fortaleza e uma civilização só por reino
    linhas = ['[ENTITY:%s]' % id_mod]
    vistos = set()
    for g in saida:
        if g['nome'] in UNICAS:
            if g['nome'] in vistos:
                continue
            vistos.add(g['nome'])
        linhas.extend(g['linhas'])
    nomes = {nome_ficha(l) for l in linhas}
    extra = []
    if 'SITE_CONTROLLABLE' not in nomes:
        extra.append('\t[SITE_CONTROLLABLE]')
    if 'ALL_MAIN_POPS_CONTROLLABLE' not in nomes:
        extra.append('\t[ALL_MAIN_POPS_CONTROLLABLE]')
    extra.append('\t[MAX_STARTING_CIV_NUMBER:1]')
    extra.extend('\t' + l for l in EXTRAS.get(id_mod, []))
    # Sem reserva "qualquer terra": o bioma de cada povo é garantido pelos mínimos de terreno do gerador
    # (condutor: parâmetros do mundo da Terra-média), senão o DF reclama de civilização agrícola sem colheitas.
    return linhas[:1] + extra + linhas[1:]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--df', default='/mnt/e/Games/Dwarf Fortress')
    a = ap.parse_args()
    origem = os.path.join(a.df, 'data', 'vanilla', 'vanilla_entities', 'objects', 'entity_default.txt')
    if not os.path.exists(origem):
        sys.exit('não achei %s (use --df)' % origem)
    ent = ler_entidades(origem)
    base = ent['MOUNTAIN']
    blocos = ['entity_terra_media', '',
              '[OBJECT:ENTITY]', '',
              'GERADO por ferramentas/gerar_entidades.py a partir dos RAWs do DF instalado. Não edite à mão.',
              'Uma entidade por reino: mecânica de fortaleza da entidade anã + raça, biomas e cultura do povo.', '']
    for id_mod, id_povo in REINOS:
        blocos.extend(compor(base, ent[id_povo], id_mod))
        blocos.append('')
    with open(SAIDA, 'w', encoding='latin-1', newline='\n') as f:
        f.write('\n'.join(blocos))
    print('gerado', SAIDA)
    for id_mod, _ in REINOS:
        print(' ', id_mod)


if __name__ == '__main__':
    main()
