# 02 — Raças e reinos

## Objetivo
Cada reino é uma civilização com raça, cultura, vantagens, desvantagens, tecnologias iniciais, unidades,
estruturas e condições de sobrevivência próprias. As diferenças devem mudar **como se joga** (para humanos e IA),
não só a aparência.

## Estado atual
- `reinos.lua`: 4 reinos com nome, título, povo, raças do DF e **modificadores** dos índices estratégicos
  (mineração, metalurgia, equipamento, agricultura, militar, comércio, recrutamento, floresta). ✅
- Escolha do reino no painel e na sala; sugestão pela raça da civilização do DF. ✅
- Ficha completa por reino (raça, cultura, vantagens, desvantagens, tecnologias, unidades, estruturas, bioma),
  mostrada no início direto. ✅
- Cada reino joga com a **própria raça** (entidades `TM_*`): anões, humanos, elfos e goblins (v0.8). ✅
- Regras próprias por raça (necessidades, desmatamento, hierarquia) ainda não — v0.10. ⏳

## Requisitos
| ID | Requisito | Estado | Versão |
|---|---|---|---|
| RAC-01 | Reino tem: raça, cultura, vantagens, desvantagens, tecnologias iniciais, unidades, estruturas, bioma preferido | ✅ (dados e ficha; efeitos na v0.10/0.11) | 0.8 |
| RAC-02 | A fortaleza de cada reino é jogada com a **raça certa** (elfos em Lothlórien, homens em Gondor, orcs em Mordor) | ✅ | 0.8 |
| RAC-03 | Anões: montanha/subterrâneo; mineração, metalurgia, gemas, grandes salões; **bebida** essencial para humor e moral | ⏳ | 0.10 |
| RAC-04 | Elfos: natureza, floresta, beleza, música, artesanato; **destruir natureza** reduz felicidade e produtividade | ⏳ | 0.10 |
| RAC-05 | Homens: adaptáveis a vários biomas; agricultura, comércio, expansão, diplomacia, poder militar | ⏳ | 0.10 |
| RAC-06 | Orcs: força, hierarquia, conquista, intimidação; valorizam comida, armas, saque e demonstrações de força | ⏳ | 0.10 |
| RAC-07 | Necessidades ajustadas por raça: comida, bebida, moradia, felicidade, moral, saúde, produtividade, organização social | ⏳ | 0.10 |
| RAC-08 | As diferenças pesam nas decisões da IA (personalidade por raça/cultura) | ⏳ | 0.11 |
| RAC-09 | Novos reinos (Rohan, Valfenda, Isengard, Condado, Dale…) sem mudar código, só dados — a 1.0 fica com os 4 atuais (D-22) | ⏳ | pós-1.0 |
| RAC-10 | Unidades próprias por reino (ex.: arqueiros de Lórien, Guarda da Cidadela, uruk-hai) | ⏳ | 0.12 |

## Regras de negócio
- Um reino por jogador; um jogador por reino. Reinos sem humano são da IA.
- Modificadores multiplicam índices estratégicos (1,0 = neutro). Ficam em dados (`reinos.lua`), nunca no código das telas.
- Cada reino terá um **bioma preferido** usado no embarque automático ([03](03-geracao-do-mundo.md)):
  Erebor = montanha rica em minério; Lothlórien = floresta temperada antiga; Gondor = planície/colina fértil com
  rio; Mordor = terreno maligno, árido, montanhoso.

## Reusar / adaptar / criar
| Necessidade | Do DF | Como |
|---|---|---|
| Raças jogáveis | **Adaptar**: entidades em RAW com `[SITE_CONTROLLABLE]` e criatura própria permitem fortaleza de outra raça | RAW `entity_*`/`creature_*` do mod (pesquisa P-03) |
| Preferências e necessidades | **Reusar**: personalidade, `[PREFSTRING]`, necessidades e pensamentos do DF | RAW + ajustes; efeitos extras por script |
| Bebida dos anões | **Reusar**: o DF já exige álcool para anões | só balancear |
| Penalidade por desmatamento (elfos) | **Criar**: escutar trabalhos de corte de árvore (`eventful`) e aplicar pensamento/estresse | script + adaptador |
| Hierarquia e saque (orcs) | **Adaptar**: nobres/posições da entidade em RAW; saque vem da guerra (07) | RAW + regra estratégica |

## Limitações
- **L-02 Raça da fortaleza.** O embarque do DF usa a civilização escolhida na tela de embarque; para jogar com
  elfos/homens/orcs é preciso que o mundo tenha civilizações dessas raças marcadas como controláveis (RAW) e que o
  embarque automático escolha a civ certa. Elfos e humanos do DF original não são `SITE_CONTROLLABLE`; o mod
  precisa de entidades próprias. **Alternativa** se a pesquisa P-03 falhar: manter anões como raça física da
  fortaleza e aplicar a cultura do reino por regras do mod (necessidades, pensamentos, receitas, unidades
  criadas) — pior, mas funcional. **Resolvida na v0.8**: entidades `TM_*` geradas dos RAWs (base de fortaleza
  anã + cultura do povo) e complemento da expedição em tempo de jogo (goblins não comem nem bebem; elfos vêm sem
  picareta, bebida e sementes).
- Mudanças em RAW só valem em **mundos novos** (o mundo compartilhado precisa ser gerado com o mod ativo).

## Dependências
Geração do mundo (03) para o embarque com a raça certa; Itens e tecnologias (11) para equipamentos de cada raça;
IA (05) para personalidades; Arte (14) para aparência.

## Melhorias futuras
Subculturas (Rohirrim, Dúnedain do Norte), nobres e governos por reino, heróis canônicos como unidades únicas.
