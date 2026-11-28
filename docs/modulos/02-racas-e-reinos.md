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
- Regras próprias por raça e necessidades → bem-estar (`racas.lua`, v0.10). ✅ O mesmo cálculo vale para humano
  (censo: camas, árvores derrubadas, estoques) e IA (modelo). Tela **Povo** (`terra-media/povo`, botão no painel).

## Requisitos
| ID | Requisito | Estado | Versão |
|---|---|---|---|
| RAC-01 | Reino tem: raça, cultura, vantagens, desvantagens, tecnologias iniciais, unidades, estruturas, bioma preferido | ✅ (dados e ficha; efeitos na v0.10/0.11) | 0.8 |
| RAC-02 | A fortaleza de cada reino é jogada com a **raça certa** (elfos em Lothlórien, homens em Gondor, orcs em Mordor) | ✅ | 0.8 |
| RAC-03 | Anões: montanha/subterrâneo; mineração, metalurgia, gemas, grandes salões; **bebida** essencial para humor e moral | ✅ bebida essencial, amor ao ouro, rancor | 0.10 |
| RAC-04 | Elfos: natureza, floresta, beleza, música, artesanato; **destruir natureza** reduz felicidade e produtividade | ✅ desmatamento (no DF: cada árvore derrubada = pensamento + estresse), beleza, vida longa, talans | 0.10 |
| RAC-05 | Homens: adaptáveis a vários biomas; agricultura, comércio, expansão, diplomacia, poder militar | ✅ adaptáveis (+15% renda), comércio, expansão | 0.10 |
| RAC-06 | Orcs: força, hierarquia, conquista, intimidação; valorizam comida, armas, saque e demonstrações de força | ✅ hierarquia, sede de conquista, força e armas | 0.10 |
| RAC-07 | Necessidades ajustadas por raça: comida, bebida, moradia, felicidade, moral, saúde, produtividade, organização social | ✅ 5 necessidades com peso por povo → felicidade, moral, produtividade | 0.10 |
| RAC-08 | As diferenças pesam nas decisões da IA (personalidade por raça/cultura) | ✅ (v0.11) | 0.11 |
| RAC-09 | Novos reinos (Rohan, Valfenda, Isengard, Condado, Dale…) sem mudar código, só dados — a 1.0 fica com os 4 atuais (D-22) | ⏳ | pós-1.0 |
| RAC-10 | Unidades próprias por reino (ex.: arqueiros de Lórien, Guarda da Cidadela, uruk-hai) | ✅ linha + elite por tecnologia (`tropas.lua`, D-37) | 0.12 |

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

## Regras de cada povo (v0.10, `racas.lua`)
Necessidades (0–100): comida e bebida (dias de estoque, 60 = plena), moradia (camas no DF / vagas construídas no
modelo), saúde (epidemias, fome), organização (nobres; para os orcs, chefes e guerreiros ≥ 20% dos adultos).
Felicidade = 20 + 60 × média ponderada pelos pesos do povo + regras + efeitos; moral = 0,6 × felicidade + 20 +
regras + efeitos; produtividade = 0,75 + 0,4 × felicidade/100 (0,5–1,25); orcs "sob o chicote": 0,82 + 0,33 ×
felicidade/100 (v0.17).

| Povo | Pesos (comida/bebida/moradia/saúde/organização) | Regras próprias |
|---|---|---|
| Anões (Erebor) | 1 / **2** / 1 / 1 / 0,5 | **Bebida essencial**: < 10 dias de bebida = felicidade −20, moral −15, produtividade −15% (+ estresse no DF). **Amor ao ouro**: ouro, gemas e mithril guardados até +15. **Rancor**: atacados, moral +15 e felicidade −5 por 168 dias |
| Elfos (Lothlórien) | 1 / 0,5 / 0 / 0,5 / 0,5 | **Desmatamento**: > 1 árvore/mês a cada 10 elfos tira até 40 de felicidade e 15% de produtividade; no DF cada árvore derrubada dá pensamento triste e estresse a todos os elfos. **Beleza e música**: artesãos, tecidos, roupas e gemas até +20. **Vida longa**: natalidade 40%, epidemias a 30%. **Talans**: moradia não pesa (e não gasta pedra) |
| Homens (Gondor) | 1,2 / 0,8 / 1,2 / 1 / 1 | **Adaptáveis**: renda de território +15%. **Comércio**: caravana nos últimos 84 dias = moral +10, felicidade +10. **Expansão**: moral +3 por região além da capital (até +15); natalidade 125% |
| Orcs (Mordor) | 0 / 0 / 0,5 / 0,5 / **2** (não comem nem bebem, v0.17) | **Hierarquia**: sem chefes/guerreiros a moral e a produtividade caem e disputas internas ficam 3× mais prováveis. **Sede de conquista**: vitória nos últimos 84 dias = moral +20; mais de 168 dias de paz = moral −15 e estresse. **Força e armas**: ½ arma por adulto = moral +10, menos = −5; natalidade 150% |

**Regra comum — Fronteiras** (v0.17, D-53): todo povo governa bem até 5 regiões (Gondor 6) + 1 por Logística e
por Arquitetura; cada região a mais dá felicidade −6, moral −4 e produtividade −4% (teto −30/−20/−20%), e as
regiões conquistadas do reino sobre-estendido continuam sujeitas a revolta.

Efeitos: produtividade multiplica a produção do modelo da IA e a renda de território de todos (ECO-07); moral
multiplica a força na batalha (0,8–1,2, ataque e defesa); no DF a felicidade vira estresse/alívio diário dos
cidadãos (felicidade < 35 piora, > 70 alivia).

## Dependências
Geração do mundo (03) para o embarque com a raça certa; Itens e tecnologias (11) para equipamentos de cada raça;
IA (05) para personalidades; Arte (14) para aparência.

## Melhorias futuras
Subculturas (Rohirrim, Dúnedain do Norte), nobres e governos por reino, heróis canônicos como unidades únicas.
