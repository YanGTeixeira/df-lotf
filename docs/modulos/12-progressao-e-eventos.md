# 12 — Progressão tecnológica e eventos

## Objetivo
Árvores de tecnologia por raça (parcialmente compartilhadas), dependentes de recursos, infraestrutura,
conhecimento, população, especialistas e tempo; e eventos aleatórios/históricos que mudam a partida.

## Requisitos
| ID | Requisito | Estado | Versão |
|---|---|---|---|
| PRO-01 | Árvore de tecnologias em dados (por raça + ramo comum) | ⏳ | 0.12 |
| PRO-02 | Pesquisa consome recursos reais, exige infraestrutura (ex.: biblioteca/forja), especialistas (habilidade no DF) e tempo | ⏳ | 0.12 |
| PRO-03 | Tecnologia desbloqueia estruturas, equipamentos, habilidades, métodos de produção, bônus estratégicos | ⏳ | 0.12 |
| PRO-04 | Especializações: econômica, militar, cultural, científica | ⏳ | 0.12 |
| PRO-05 | Exemplos: metalurgia avançada (anões), saber e artesanato élfico, engenharia militar (homens), forja e combate orc | ⏳ | 0.12 |
| PRO-06 | Eventos: mina rara, epidemia, invasão de criaturas, disputa interna, migração, desastre, descoberta arqueológica, revolta, artefato lendário | ⏳ | 0.11 |
| PRO-07 | Eventos com efeito real no DF (humano) e no modelo (IA) | ⏳ | 0.11 |
| PRO-08 | Eventos históricos da Terceira Era (opcionais por regra da partida) | ⏳ | 0.11 |

## Reusar / adaptar / criar
| Necessidade | Do DF | Como |
|---|---|---|
| Bloquear/desbloquear receitas | **Adaptar** listas de reações/oficinas permitidas da entidade | pesquisa P-04 (mudar em tempo de jogo) |
| Migrações, invasões | **Reusar** `timed_events` (Migrants, ataques) | adaptador (testado na Fase 0) |
| Epidemia | **Adaptar** síndromes | script |
| Descoberta de minério | **Adaptar** criar veio/itens | adaptador |

## Limitações
- **L-09 Desbloqueio de receitas em tempo de jogo** ainda não testado. Alternativa: receitas sempre existem no
  RAW, mas exigem um **reagente-chave** (item "conhecimento de X") que só a tecnologia concede.
