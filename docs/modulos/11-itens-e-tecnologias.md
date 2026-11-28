# 11 — Itens, materiais e conteúdo

## Objetivo
Novos minerais, materiais, recursos, equipamentos, receitas, técnicas e artefatos lendários da Terra-média,
integrados à economia e à progressão (nada decorativo sem função).

## Estado atual
- `MITHRIL` em RAW (teste de carregamento da Fase 0). 🟡

## Requisitos
| ID | Requisito | Estado | Versão |
|---|---|---|---|
| ITE-01 | Materiais: mithril (raríssimo, leve e muito resistente), ferro negro, cobre, prata de alta qualidade, ouro, gemas, materiais regionais | 🟡 | 0.13 |
| ITE-02 | Equipamentos: espadas e arcos élficos, machados anões, armaduras de Gondor, elmos de Rohan, armas orcs | ⏳ | 0.13 |
| ITE-03 | Artefatos únicos: Um Anel, Palantíri, Silmarils, Frasco de Galadriel, Andúril, Glamdring — com efeitos, história e condição de obtenção | ⏳ | 0.13 |
| ITE-04 | Novas categorias: forja avançada, alquimia, agricultura, culinária (lembas, miruvor), mineração, construção | ⏳ | 0.13 |
| ITE-05 | Receitas ligadas a tecnologias (desbloqueio) e raças | 🟡 receitas vanilla liberadas pela árvore (v0.11); itens do mod na 0.13 | 0.11 / 0.13 |
| ITE-06 | Itens com uso econômico/militar real (valor, comércio, bônus de batalha, pontuação) | ⏳ | 0.13 |
| ITE-07 | Distribuição regional (mithril só em Moria/Erebor profundos etc.) | ⏳ | 0.13 |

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
