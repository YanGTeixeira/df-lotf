# 12 — Progressão tecnológica e eventos

## Objetivo
Árvores de tecnologia por raça (parcialmente compartilhadas), dependentes de recursos, infraestrutura,
conhecimento, população, especialistas e tempo; e eventos aleatórios/históricos que mudam a partida.

## Requisitos
| ID | Requisito | Estado | Versão |
|---|---|---|---|
| PRO-01 | Árvore de tecnologias em dados (por raça + ramo comum) | ✅ (v0.11) | 0.11 |
| PRO-02 | Pesquisa consome recursos reais, exige infraestrutura (ex.: biblioteca/forja), especialistas (habilidade no DF) e tempo | ✅ (v0.11) | 0.11 |
| PRO-03 | Tecnologia desbloqueia estruturas, equipamentos, habilidades, métodos de produção, bônus estratégicos | ✅ (v0.11) | 0.11 |
| PRO-04 | Especializações: econômica, militar, cultural, científica | ✅ (v0.11) | 0.11 |
| PRO-05 | Exemplos: metalurgia avançada (anões), saber e artesanato élfico, engenharia militar (homens), forja e combate orc | ✅ (v0.11) | 0.11 |
| PRO-06 | Eventos: mina rara, epidemia, invasão de criaturas, disputa interna, migração, desastre, descoberta arqueológica, revolta, artefato lendário | ✅ os 9 (`eventos.lua`) | 0.10 |
| PRO-07 | Eventos com efeito real no DF (humano) e no modelo (IA) | ✅ | 0.10 |
| PRO-08 | Eventos históricos da Terceira Era (opcionais por regra da partida) | ✅ 7 eventos, regra "Eventos da Terceira Era" | 0.10 |

## Eventos (v0.10, `eventos.lua`)
Regra da partida **Eventos aleatórios**: nenhum / raros (15% por reino por mês) / normais (30%) / frequentes (50%);
nenhum evento nos 2 primeiros meses. O tipo é sorteado por pesos do reino; sorteio determinístico (semente da
partida, própria dos eventos). O mesmo evento vale para os dois lados:

| Evento | Peso favorecido por | IA (modelo) | Humano (DF) |
|---|---|---|---|
| Mina rara | montanha/colinas/cinzas; Erebor e Mordor | +minério, gemas (Erebor: mithril) | itens criados no depósito |
| Epidemia | população > 40, fome; elfos 30% | saúde −40, produtividade −15% por 56 dias | síndrome "febre negra" (RAW `TM_PESTE`) em 30% dos cidadãos |
| Invasão de criaturas | — (criatura pelo terreno da capital: wargs, trolls, aranhas, orcs) | batalha contra a guarnição; baixas | mortes reais (até 25% dos adultos); perderam: −25% da comida |
| Disputa interna | moral < 40 (×2), hierarquia orc fraca (×3) | moral −15, produtividade −10% por 84 dias | pensamento "Argument" + estresse em metade |
| Migração | comida ≥ 30 dias e espaço | +3–6 adultos | onda de migrantes do DF (`timed_events`) |
| Desastre | incêndio (madeira), desabamento (pedra, 1 morto), inundação/praga (comida) | perde a fração do estoque | itens destruídos de verdade |
| Descoberta | — | +ouro, gemas | itens + pensamento alegre |
| Revolta | só com moral < 30 | região conquistada fica livre, ou trabalho parado | idem + pensamento de raiva |
| Artefato lendário | raro | +arma, +3000 de tesouro | arma obra-prima (qualidade 5) do povo |

**Terceira Era** (regra "Eventos da Terceira Era", ligada por padrão), em frações da duração da partida: a Sombra
em Dol Guldur (6%), o Conselho Branco (18%), o retorno a Mordor (32%), o Monte da Perdição arde (46%), um
mensageiro em Erebor (60%), o Conselho de Elrond (72%), o cerco de Gondor (85%). Cada um é uma notícia para todos e
aplica efeitos (moral, migrantes, armas, invasões) nos reinos citados.

## Tecnologias (v0.11, `tecnologias.lua`)
- 28 tecnologias: 12 comuns (agricultura avançada, mineração aprimorada, ligas, metalurgia avançada, comércio
  organizado, treinamento militar, fortificações, logística, escrita, medicina, festivais, arquitetura) e 4 por
  povo; a última de cada povo é o **legado** (Legado de Durin, Árvore Branca, Espelho de Galadriel, Olho sem
  Pálpebra), que exige a árvore inteira do povo (17) e dá a vitória tecnológica (v0.17: eram 14; legado de 168
  dias, sem desconto da especialização; as três do povo duram 42 dias).
- Uma pesquisa por vez; custo em itens (humano retira da fortaleza; IA tira do modelo); requisitos de
  tecnologias, estruturas, especialistas e adultos; dias da tabela × 4 (`FATOR_DIAS`; v0.17, eram × 3), acelerados pelo bônus de
  pesquisa e pela produtividade do povo.
- Efeitos permanentes: bônus estratégicos (mesma conta para humano e IA), receitas do DF liberadas (P-04: aço,
  ligas, papel, sabão), +1 nível de habilidade nos especialistas.
- Especialização (uma vez): −25% de custo e dias no ramo + bônus do ramo.
- Estruturas: fazenda, oficina, fundição, forja, mercado, biblioteca, quartel, templo, muralha. No humano são
  prédios do DF contados pelo censo; na IA são obras com custo e dias.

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
