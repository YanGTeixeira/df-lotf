# 07 — Guerras e conflitos territoriais

## Objetivo
Exércitos montados numa interface militar marcham pelo mapa (distância, terreno, clima, suprimentos, eventos) e,
ao chegar, travam batalhas com consequências reais: cercos, invasões, defesa, conquista de territórios,
destruição, saque e efeitos políticos e econômicos.

## Estado atual
- Mapa com tempos de marcha (Dijkstra por terreno), rotas evitando inimigos. ✅
- **v0.9:** tela do exército (`terra-media/exercito`): inimigo, região, objetivo, postura, recuo, suprimentos e
  **quais** soldados vão; os soldados saem do mapa (D-26) e marcham dia a dia pelo mapa estratégico com eventos,
  fome, estação e passagem; batalha estratégica em rodadas (`guerra.lua`, puro e determinístico); conquista,
  saque, devastação, eliminação pela capital; volta com sobreviventes, cadáveres e saque; relatórios. ✅
- Guarnição mínima: pelo menos um adulto fica (D-27). ✅
- IA forma exércitos pela mesma API quando a vantagem compensa. ✅
- Batalha dentro do DF do defensor: v0.12 (criar unidades segue quebrado no DF 53). ❌

## Requisitos
| ID | Requisito | Estado | Versão |
|---|---|---|---|
| GUE-01 | Interface militar: escolher reino inimigo, quantidade de soldados, **quais** unidades, equipamentos e suprimentos | ✅ | 0.9 |
| GUE-02 | Soldados enviados **saem** da fortaleza do atacante (com os itens que levam) | ✅ | 0.9 |
| GUE-03 | Exército percorre o mapa: tempo por terreno, clima/estação, consumo de suprimentos | ✅ | 0.9 |
| GUE-04 | Eventos de jornada: emboscadas, criaturas, perda de suprimentos, deserções, atrasos | ✅ | 0.9 |
| GUE-05 | Ordens antes de partir: objetivo (saquear, sitiar, conquistar, destruir) e condição de recuo | ✅ | 0.9 |
| GUE-06 | Batalha considerando quantidade, qualidade, equipamento, habilidades, tecnologias, moral, terreno, fortificações e estratégia | 🟡 estratégica (com tecnologias e moral, v0.11) | 0.9 / 0.12 (no DF) |
| GUE-07 | **Batalha real no DF do defensor humano**: os atacantes aparecem como um cerco e lutam com as unidades dele | 🔬 | 0.12 |
| GUE-08 | Cercos, invasões, defesa de fortaleza | 🔬 | 0.12 |
| GUE-09 | Conquista de territórios no mapa estratégico (ocupação de região) | ✅ | 0.9 |
| GUE-10 | Destruição de estruturas e captura de recursos (saque real: itens saem do defensor e voltam ao atacante) | 🟡 saque real e região devastada (0.9); estruturas no DF (0.12) | 0.9 / 0.12 |
| GUE-11 | Sobreviventes e saque voltam com a marcha de volta; relatório ao atacante | ✅ | 0.9 |
| GUE-12 | Defesa automática: reino reage a ameaças (inclusive IA) — guarnição, reforço de aliados | ✅ (v0.11: defender/guarnição, reação da IA) | 0.11 |
| GUE-13 | Consequências: reputação, economia (perdas), território, eliminação de reino (capital perdida) | ✅ | 0.9 |
| GUE-14 | Passagem diplomática afeta rotas | ✅ | 0.9 |

## Modelo de batalha
- **Resolução estratégica (0.10)**: usada quando o defensor é IA, está ausente, ou o combate é em campo aberto
  numa região. Força = Σ por soldado (habilidades reais lidas do DF, qualidade/material do equipamento, ferimentos)
  × moral × terreno × fortificação × tecnologia × estratégia escolhida, em rodadas com aleatoriedade controlada.
  **As baixas são reais**: soldados humanos mortos/feridos são mortos/feridos no DF quando o exército volta;
  itens saqueados são removidos do defensor humano e entregues ao atacante.
- **Batalha no DF (0.13)**: quando o defensor é humano e está jogando, o exército chega como **cerco** no mapa
  dele, com unidades criadas pelo mod a partir dos soldados reais do atacante (atributos, habilidades,
  equipamento). O resultado (quem morreu, o que foi pego) é medido no DF do defensor e devolvido ao atacante.

## Reusar / adaptar / criar
| Necessidade | Do DF | Como |
|---|---|---|
| Combate tático | **Reusar** (batalha no DF) | unidades criadas pelo mod entram como invasores |
| Criar unidades | ⚠️ `modtools/create-unit` quebrado no 53 | **criador próprio** (pesquisa P-02) |
| Tirar soldados da fortaleza | **Adaptar**: descarga da unidade (inativa, fora da lista ativa) e volta pelo mesmo caminho | D-26 (v0.9) |
| Marcha, eventos, resolução | **Criar** | `guerra.lua` puro |

## Limitações
- **L-14 Fortaleza vazia.** Se todos os cidadãos saem do mapa, o DF para o tempo e encerra a fortaleza. Por isso
  pelo menos um adulto sempre fica (D-27); a tela e o cliente recusam mandar todos.
- **L-05 Criador de unidades.** `create-unit` usa `world.arena_spawn`, que mudou no DF 53. Sem criador próprio
  não há batalha no DF do defensor. **Alternativa** enquanto P-02 não for resolvida: resolução estratégica com
  baixas e saques reais aplicados aos dois lados (as consequências continuam reais; só o combate não é visto).
- Missões de *raid* nativas do DF mandam esquadrões para sites do mundo; interceptar isso para virar ataque
  a outro jogador está na pesquisa P-02.
- Os relógios dos jogadores diferem: a batalha acontece na data do defensor; a janela de sincronia do par em
  guerra limita a diferença ao tempo de marcha.

## Dependências
Economia (04: suprimentos, saque), Diplomacia (06), IA (05), Tecnologias (12: bônus), Itens (11: equipamento).
