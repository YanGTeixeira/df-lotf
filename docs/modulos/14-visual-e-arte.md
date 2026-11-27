# 14 — Identidade visual e arte

## Objetivo
Cada civilização reconhecível à primeira vista (personagens, unidades, construções, equipamentos, símbolos,
cores, animações, ambientação), respeitando a direção de arte do DF.

## Estado atual
- Mapa ilustrado original, moldura, brasões dos 4 reinos, estandarte, marcadores — gerados por
  `ferramentas/gerar_arte.py` (nada copiado de mapas oficiais). ✅
- Criaturas/construções usam a arte padrão do DF. ❌

## Requisitos
| ID | Requisito | Estado | Versão |
|---|---|---|---|
| ART-01 | Símbolos e cores por reino (brasões, estandarte, tinta no mapa) | ✅ | 0.4.1 |
| ART-02 | Sprites de criaturas por raça (corpo, roupa, armadura, armas) — anões de Khazad-dûm, elfos de Lórien/Valfenda, homens de Gondor/Rohan, orcs | ⏳ | 0.16 |
| ART-03 | Construções/móveis com estilo por raça (pedra anã, madeira élfica, alvenaria de Gondor, estruturas orc improvisadas) | ⏳ | 0.16 |
| ART-04 | Itens novos (mithril, armas lendárias) com sprites próprios | ⏳ | 0.16 |
| ART-05 | Estruturas procedurais do mapa com ícones/variações (ver MUN-07) | ⏳ | 0.14 |
| ART-06 | Animações onde o DF permite | ⏳ | 0.16 |

## Reusar / adaptar / criar
- **Reusar** o sistema de gráficos do DF Premium (`graphics/*.txt` + PNG por criatura, camadas por equipamento).
- **Criar** a arte: geração procedural serve para ícones e mapa; **sprites de criaturas exigem pixel art feita
  à mão** ou pacotes com licença livre compatível.

## Limitações
- **L-10 Arte de qualidade** depende de artista (humano) — decisão pendente D-P2. Licença: nada de arte oficial
  dos filmes/editoras.
- O DF tem animação limitada (poucos quadros); "animações" ficam restritas ao que o sistema de gráficos suporta.
