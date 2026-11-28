# 04 — Economia e sobrevivência

## Objetivo
Recursos, produção, consumo e necessidades dos reinos, ligando a economia real do DF (fortalezas humanas) ao
modelo estratégico (todos os reinos, inclusive IA), com comércio entre reinos.

## Estado atual
- Censo diário da fortaleza: população por função, militares, estoques por categoria, riqueza (`censo.lua`). ✅
- Índices estratégicos com modificadores do reino; histórico mensal de 24 meses. ✅
- Abastecimento (comida/bebida em dias) no painel. ✅
- Caravanas com itens reais e trocas com depósito em garantia (v0.4). ✅
- Mercado publicado (80 itens mais valiosos). ✅
- IA: não tem economia própria; só aceita/recusa propostas. ❌

## Requisitos
| ID | Requisito | Estado | Versão |
|---|---|---|---|
| ECO-01 | Censo da fortaleza → recursos estratégicos do reino | ✅ | 0.1 |
| ECO-02 | **Modelo estratégico de reino** comum a humanos e IA: estoques por categoria, população, produção, consumo, riqueza | ✅ (v0.7: `simulacao.lua`; humano = censo) | 0.7 |
| ECO-03 | Simulação da economia dos reinos da IA com as mesmas taxas e custos (sem recursos infinitos) | ✅ (v0.7) | 0.7 |
| ECO-04 | Comércio entre quaisquer reinos (humano↔humano, humano↔IA, IA↔IA) | ✅ (v0.7: todos os pares) | 0.7 |
| ECO-05 | Comida, bebida e itens em recipientes comercializáveis | ✅ (v0.7: barril com bebida, sacos etc.) | 0.7 |
| ECO-06 | Validação dos itens enviados (hoje por confiança no cliente) | ✅ pela internet: formato, artefatos fora, quantidade/valor/pilha contra o estoque declarado, pagamentos contra o censo (D-49, L-21); na LAN só o formato | 0.16 |
| ECO-07 | Necessidades por raça influenciam produtividade/moral (ver 02) | ✅ produtividade na produção da IA e na renda de território; moral na batalha; humor no DF | 0.10 |
| ECO-08 | Território controlado gera renda/recursos (minas, florestas, campos da região) | ✅ (v0.7: renda mensal em itens) | 0.7 |
| ECO-09 | Saque e captura de recursos na guerra | ✅ | 0.9 |
| ECO-10 | Abastecimento dos exércitos (comida/bebida consumidas na marcha) | ✅ | 0.9 |

## Regras de negócio
- Recurso estratégico de reino humano = valor medido no DF (nunca inventado). Ações estratégicas que custam
  recursos (exército, tecnologia, estrutura) **consomem itens reais** da fortaleza.
- Reino da IA: estoques iniciais equivalentes ao embarque de um humano; produção por dia = f(população por
  função, território, tecnologias, modificadores do reino, dificuldade). As taxas são **calibradas pelo censo de
  fortalezas humanas reais** (média por função) para manter a paridade.
- Recursos de territórios: cada região do mapa tem tipo (montanha, floresta, campo, pântano…) que define bônus.

## Reusar / adaptar / criar
| Necessidade | Do DF | Como |
|---|---|---|
| Produção, estoques, necessidades | **Reusar** toda a economia da fortaleza | censo lê, adaptador aplica |
| Caravanas | **Adaptar**: itens reais criados/retirados pelo adaptador | feito (v0.4) |
| Economia da IA | **Criar** (não existe fortaleza) | `simulacao.lua` puro e testado |

## Limitações
- **L-03 IA sem fortaleza.** Rodar uma fortaleza do DF por reino da IA é impossível (um DF por processo, um
  mapa por vez). A economia da IA é simulada na camada estratégica com as mesmas regras e custos; a fidelidade
  é garantida por calibragem com dados reais e por testes de paridade (humano parado × IA na mesma situação).
- Itens dentro de recipientes e comida ainda não são retirados com segurança (v0.4).

## Dependências
Censo (feito) → modelo estratégico (0.7) → IA (05), guerra (07), tecnologias (12), pontuação (13).
