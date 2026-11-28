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
| ART-02 | Sprites de criaturas por raça (corpo, roupa, armadura, armas) — anões de Khazad-dûm, elfos de Lórien/Valfenda, homens de Gondor/Rohan, orcs | ⏳ | 0.15 |
| ART-03 | Construções/móveis com estilo por raça (pedra anã, madeira élfica, alvenaria de Gondor, estruturas orc improvisadas) | ⏳ | 0.15 |
| ART-04 | Itens novos (mithril, armas lendárias) com sprites próprios | ⏳ | 0.15 |
| ART-05 | Estruturas procedurais do mapa com ícones/variações (ver MUN-07) | ✅ 33 ícones (11 tipos × 3 variações) no atlas de marcadores | 0.13 |
| ART-06 | Animações onde o DF permite | ⏳ | 0.15 |

## Reusar / adaptar / criar
- **Reusar** o sistema de gráficos do DF Premium (`graphics/*.txt` + PNG por criatura, camadas por equipamento).
- **Criar** a arte de forma **procedural** (D-21), com `ferramentas/gerar_arte.py` e o mesmo estilo da arte atual
  (pergaminho, bronze e ouro, brasões). Para sprites de criaturas: variações procedurais (paleta, equipamento,
  marcas da raça) sobre os sprites do DF Premium do próprio jogador, sem redistribuí-los.

## Limitações
- **L-10 Arte de qualidade**: sem artista, a arte é procedural (D-21); o resultado tem limite de detalhe. Licença: nada de arte oficial
  dos filmes/editoras.
- O DF tem animação limitada (poucos quadros); "animações" ficam restritas ao que o sistema de gráficos suporta.
