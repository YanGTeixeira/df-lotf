# 14 — Identidade visual e arte

## Objetivo
Cada civilização reconhecível à primeira vista (personagens, unidades, construções, equipamentos, símbolos,
cores, animações, ambientação), respeitando a direção de arte do DF.

## Estado atual
- Mapa ilustrado original, moldura, brasões dos 4 reinos, estandarte, marcadores — gerados por
  `ferramentas/gerar_arte.py` (nada copiado de mapas oficiais). ✅
- Povos dos reinos com insígnia (cinto + emblema; Árvore Branca na couraça de Gondor), itens do mod com sprite
  próprio e desenhados no boneco, uma oficina por povo, e animações nas telas do mod — `ferramentas/gerar_graficos.py`
  e `gerar_arte.py` (v0.15). ✅
- Móveis/construções do DF e as cores das roupas continuam as do DF (L-19).

## Requisitos
| ID | Requisito | Estado | Versão |
|---|---|---|---|
| ART-01 | Símbolos e cores por reino (brasões, estandarte, tinta no mapa) | ✅ | 0.4.1 |
| ART-02 | Sprites de criaturas por raça (corpo, roupa, armadura, armas) — anões de Khazad-dûm, elfos de Lórien/Valfenda, homens de Gondor/Rohan, orcs | ✅ insígnia do reino por povo sobre os sprites do DF (D-45, D-46) | 0.15 |
| ART-03 | Construções/móveis com estilo por raça (pedra anã, madeira élfica, alvenaria de Gondor, estruturas orc improvisadas) | ✅ parcial: oficina própria de cada povo nesse estilo (D-47); móveis do DF não (L-19) | 0.15 |
| ART-04 | Itens novos (mithril, armas lendárias) com sprites próprios | ✅ 7 itens do mod com sprite (comum e artefato) e vestidos/empunhados no boneco | 0.15 |
| ART-05 | Estruturas procedurais do mapa com ícones/variações (ver MUN-07) | ✅ 33 ícones (11 tipos × 3 variações) no atlas de marcadores | 0.13 |
| ART-06 | Animações onde o DF permite | ✅ nas telas do mod: estandarte, brilho dos brasões, flâmula do exército e rota no mapa (D-48) | 0.15 |

## Reusar / adaptar / criar
- **Reusar** o sistema de gráficos do DF Premium (`graphics/*.txt` + PNG por criatura, camadas por equipamento).
- **Criar** a arte de forma **procedural** (D-21), com `ferramentas/gerar_arte.py` e o mesmo estilo da arte atual
  (pergaminho, bronze e ouro, brasões). Para sprites de criaturas: camadas novas (insígnia) e os itens do mod sobre
  os sprites do DF Premium do próprio jogador, sem redistribuí-los (D-45).

## Como foi feito (v0.15)
- `ferramentas/gerar_graficos.py` lê os gráficos do DF instalado e escreve `mod/graphics/`:
  `graphics_terra_media_criaturas.txt` (camadas dos 4 povos + insígnia + itens do mod nas condições do item do DF
  mais parecido), `graphics_terra_media_itens.txt` (página TM_ITENS), `graphics_terra_media_oficinas.txt`
  (TM_OFICINAS, estágios 1–3), `tile_page_terra_media.txt` e `images/` (arte nossa + cópias das paletas).
  Também gera `mod/objects/building_terra_media.txt`. `--previa PASTA` monta imagens de conferência.
- Os pixels dos itens usam a **rampa-chave** do DF (contorno + 8 tons): o DF recolore pelo material (ferro, mithril…).
- `df_adaptador.priorizar_graficos()` roda ao carregar o mapa (D-45).
- Animações: quadros em `mod/arte` (estandarte 6, brasões 8, flâmula 2 por reino, rota acesa), tempo em
  `animacao.lua`.

## Limitações
- **L-10 Arte de qualidade**: sem artista, a arte é procedural (D-21); o resultado tem limite de detalhe. Licença: nada de arte oficial
  dos filmes/editoras.
- O DF só anima os golpes do combate; as animações do mod ficam nas telas do mod (L-19, D-48).
- Identidade por povo, não por reino: as camadas não têm condição por civilização (L-19).
