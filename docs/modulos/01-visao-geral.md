# 01 — Visão geral

## O que é
**Terra-média: Reinos** (*Middle-earth: Realms of Dwarf Fortress*) é um mod de fãs, sem fins lucrativos, que
transforma o Dwarf Fortress (DF) num jogo de estratégia entre reinos da Terra-média: cada reino é construído,
administrado e defendido como uma fortaleza do DF, e os reinos competem entre si por território, recursos,
tecnologia e poder, em partidas **multiplayer online**, **offline contra IA** ou **mistas**.

O mod preserva o núcleo do DF (simulação, construção, gerenciamento) e acrescenta por cima uma **camada
estratégica** própria: mapa da Terra-média, diplomacia, comércio, exércitos em marcha, tecnologias, eventos,
pontuação e fim de partida.

## Pilares (requisitos de alto nível)
| ID | Pilar | Módulo |
|---|---|---|
| VIS-01 | Começar a partida escolhendo um reino, sem as etapas tradicionais de embarque | [03](03-geracao-do-mundo.md) |
| VIS-02 | Raças com regras, necessidades e estilos de jogo realmente diferentes | [02](02-racas-e-reinos.md) |
| VIS-03 | Economia, comércio e diplomacia entre reinos | [04](04-economia-e-sobrevivencia.md), [06](06-diplomacia.md) |
| VIS-04 | Guerras com exércitos que marcham pelo mapa e batalhas com consequências reais | [07](07-guerras.md) |
| VIS-05 | IA que joga como um jogador completo, com as mesmas regras | [05](05-ia.md) |
| VIS-06 | Offline contra IA e multiplayer online real com código de convite | [08](08-multiplayer-e-offline.md) |
| VIS-07 | Progressão tecnológica e eventos que mudam a partida | [12](12-progressao-e-eventos.md) |
| VIS-08 | Conteúdo da Terra-média: materiais, itens, artefatos lendários | [11](11-itens-e-tecnologias.md) |
| VIS-09 | Fim de partida por tempo, conquista ou pontuação | [13](13-condicoes-de-vitoria.md) |
| VIS-10 | Interface coesa, temática e em PT/EN | [09](09-interface.md), [10](10-localizacao.md), [14](14-visual-e-arte.md) |

## Arquitetura em uma página

```
            ┌──────────────── CAMADA ESTRATÉGICA (mod, Lua) ────────────────┐
            │ reinos • territórios • diplomacia • caravanas • exércitos     │
            │ tecnologias • eventos • pontuação • regras da partida          │
            │ estado oficial: servidor da sala (host hoje; relay online depois)│
            └──────▲───────────────────────▲─────────────────────▲──────────┘
       censo/ações │                       │ mesmas regras        │ mesmas regras
            ┌──────┴───────┐        ┌──────┴───────┐       ┌──────┴────────┐
            │ Reino humano │        │ Reino humano │       │ Reino da IA   │
            │ = fortaleza  │        │ = fortaleza  │       │ = simulação   │
            │ real no DF   │        │ real no DF   │       │ estratégica   │
            └──────────────┘        └──────────────┘       └───────────────┘
```

- **Camada local (DF)**: cada jogador humano roda o próprio DF; a fortaleza dele **é** o reino. Tudo o que o DF
  já simula (anões, produção, combate, necessidades) é reaproveitado.
- **Camada estratégica (mod)**: dados de todos os reinos e as regras entre eles. Para reinos humanos, os números
  vêm da fortaleza (censo diário) e as decisões estratégicas viram efeitos reais nela (itens, unidades, eventos).
  Para reinos da IA, que não têm fortaleza rodando em lugar nenhum, o mesmo modelo é avançado por uma simulação
  com **as mesmas regras e custos** (ver [05](05-ia.md) e a limitação L-03).
- **Sala**: guarda o estado oficial, sincroniza relógios (janela por par de reinos) e entrega eventos datados.

Detalhes técnicos em [15 — Requisitos técnicos](15-requisitos-tecnicos.md).

## Público e escopo
- 1 a 4 reinos humanos por partida (offline = 1 humano + IAs; online = 2–4 humanos + IAs nos reinos livres).
- Reinos iniciais: **Erebor** (anões), **Gondor** (homens), **Lothlórien** (elfos), **Mordor** (orcs).
  Expansão prevista: Rohan, Valfenda, Isengard, Condado etc. (ver [02](02-racas-e-reinos.md)).
- Período: Terceira Era (~3018).
- Idiomas: português (padrão) e inglês.

## Princípios de desenvolvimento
1. **Reaproveitar o DF** antes de criar do zero (tabela "reusar/adaptar/criar" em cada módulo).
2. **Nada de fachada**: uma funcionalidade só está pronta quando funciona de ponta a ponta e tem teste.
3. **Limitação da engine = documentar + alternativa** (lista consolidada em [15](15-requisitos-tecnicos.md#limitações)).
4. **Módulos puros e testáveis**; só o adaptador toca em `df.*`.
5. **Versões pequenas e jogáveis** (ver [roadmap](../roadmap.md)); cada uma com testes e docs atualizados.

## Legenda de estado usada nos módulos
✅ feito e testado · 🟡 parcial · ⏳ planejado · 🔬 depende de pesquisa técnica · ⚠️ limitado pela engine (há alternativa)
