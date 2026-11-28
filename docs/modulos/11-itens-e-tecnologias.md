# 11 — Itens, materiais e conteúdo

## Objetivo
Novos minerais, materiais, recursos, equipamentos, receitas, técnicas e artefatos lendários da Terra-média,
integrados à economia e à progressão (nada decorativo sem função).

## Estado atual
- ✅ v0.13 (2026-11-28): materiais, equipamentos, artefatos, receitas e distribuição regional.
  - RAWs: `inorganic_terra_media.txt` (mithril, mithril nativo — minério só em rochas profundas —, ferro negro,
    prata fina), `item_terra_media.txt` (espada e arco élficos, machado anão, couraça de Gondor, elmo de Rohan,
    cimitarra orc, lembas), `plant_terra_media.txt` (athelas: miruvor e bálsamo), `reaction_terra_media.txt`
    (ferro negro, prata fina, lembas, bálsamo). Cada povo só tem os seus (gerar_entidades.py, `EXTRAS`).
  - `itens.lua` (puro): força do kit pelo material (mithril 1,6 … cobre 0,7) e bônus dos equipamentos do povo
    (multiplica a força do soldado na batalha); receitas por categoria, povo e tecnologia; renda regional (mithril
    em Moria/Erebor com Mineração profunda ou Túneis, ferro, ouro, gemas…); artefatos (registro na partida +
    peça obra-prima na fortaleza do humano); nomes dos itens do mod no idioma do jogador.
  - Tecnologias novas: **Alquimia** (bálsamo de athelas) e **Culinária de viagem** (lembas); Forja Negra libera o
    ferro negro e Ligas a prata fina.
  - Tela **Tesouros** (painel, tecla U): artefatos (dono, onde estão, efeitos, história, como obter) e o que o
    povo sabe fazer (equipamentos, receitas liberadas/bloqueadas, materiais).

## Requisitos
| ID | Requisito | Estado | Versão |
|---|---|---|---|
| ITE-01 | Materiais: mithril (raríssimo, leve e muito resistente), ferro negro, cobre, prata de alta qualidade, ouro, gemas, materiais regionais | ✅ | 0.13 |
| ITE-02 | Equipamentos: espadas e arcos élficos, machados anões, armaduras de Gondor, elmos de Rohan, armas orcs | ✅ | 0.13 |
| ITE-03 | Artefatos únicos: Um Anel, Palantíri, Silmarils, Frasco de Galadriel, Andúril, Glamdring — com efeitos, história e condição de obtenção | ✅ | 0.13 |
| ITE-04 | Novas categorias: forja avançada, alquimia, agricultura, culinária (lembas, miruvor), mineração, construção | ✅ | 0.13 |
| ITE-05 | Receitas ligadas a tecnologias (desbloqueio) e raças | ✅ receitas vanilla (v0.11) e do mod (v0.13) pela árvore e pelo povo | 0.11 / 0.13 |
| ITE-06 | Itens com uso econômico/militar real (valor, comércio, bônus de batalha, pontuação) | ✅ | 0.13 |
| ITE-07 | Distribuição regional (mithril só em Moria/Erebor profundos etc.) | ✅ | 0.13 |

## Reusar / adaptar / criar
| Necessidade | Do DF | Como |
|---|---|---|
| Materiais/minérios | **Reusar** sistema de inorgânicos | RAW `inorganic_*` |
| Armas/armaduras | **Reusar** itens RAW | `item_*` + entidade permite |
| Receitas | **Reusar** reações/oficinas | `reaction_*`, `building_*` |
| Efeitos de artefatos | **Adaptar**: síndromes, atributos, pensamentos por script | DFHack (`eventful`, síndromes) |
| Artefato único no mundo | **Criar** registro na camada estratégica (quem possui, onde está) | sala |

## Limitações
- RAWs só valem em mundos novos; o dfint pode traduzir tokens em RAW (cuidado — testar com e sem dfint).
- Efeitos "mágicos" (invisibilidade do Anel, visão do Palantír) precisam de tradução em mecânicas do DF/mod:
  ex.: Palantír = ver o estado de outro reino no mapa estratégico; Anel = poder + corrupção (estresse crescente).
