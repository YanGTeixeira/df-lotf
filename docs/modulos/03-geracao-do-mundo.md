# 03 — Geração do mundo e início da partida

## Objetivo
Ao iniciar uma partida com o mod, o jogador vai **direto para a seleção de reinos**: sem escolher local, sem
montar expedição, sem escolher equipamentos. O mod escolhe sozinho um local adequado ao reino e faz o embarque.
O mundo também ganha **estruturas procedurais** (ruínas, torres, minas esquecidas…) com uso estratégico.

## Estado atual
- ✅ v0.13 (2026-11-28): **estruturas do mapa estratégico** (`estruturas.lua`, gerado por partida com semente):
  7 históricas fixas (Campos de Lis, Amon Sûl, Fragmentos de Narsil, covil dos trolls, Salões de Khazad-dûm,
  Orthanc, Dol Guldur), o tesouro escondido (Silmaril, numa montanha/colina sorteada) e 9 procedurais (11 tipos ×
  3 variações, uma por região livre, nunca numa capital). Guardiões, saque e efeitos por tipo; exploradas por
  **expedição** (exército com objetivo "expedição"); conquistáveis (seguem o dono da região), reconstruíveis
  (obra com custo e dias), acampamentos orcs roubam renda dos vizinhos, estruturas vazias podem ser reocupadas.
- Mapa estratégico abstrato com 26 regiões da Terceira Era, fronteiras, terrenos e tempo de marcha (`mapa.lua`). ✅
- Mundo compartilhado: o host escolhe uma pasta de mundo e os jogadores baixam pela sala. ✅
- Sugestão de embarque por afinidade de terreno + botão "Ir para o local sugerido" na tela de embarque. ✅
- **Início direto (v0.8)**: o mod gera (ou acha) o mundo, escolhe juntos os locais dos 4 reinos e conduz as telas
  de embarque sozinho, por baixo de uma tela de progresso (`condutor.lua` + `terra-media/inicio`). ✅
- Mundo procedural com o terreno dos reinos garantido pelos mínimos do gerador (D-24). ✅

## Requisitos
| ID | Requisito | Estado | Versão |
|---|---|---|---|
| MUN-01 | Tela de seleção de reinos como primeira etapa da partida (offline e online) | ✅ | 0.8 |
| MUN-02 | Mundo da partida pronto automaticamente (gerar com preset do mod ou receber do host) | ✅ | 0.8 |
| MUN-03 | Local de embarque escolhido pelo jogo conforme o bioma preferido do reino | ✅ | 0.8 |
| MUN-04 | Expedição, itens e animais iniciais definidos pelo reino (sem tela de preparação) | ✅ (complemento + essenciais) | 0.8 |
| MUN-05 | Do clique em "Jogar" até a fortaleza rodando sem nenhuma tela do DF de embarque | ✅ (offline e LAN) | 0.8 |
| MUN-06 | Regiões do mapa estratégico ligadas a regiões reais do mundo do DF (onde cada reino está) | ✅ | 0.8 |
| MUN-07 | Estruturas procedurais: ruínas, fortalezas abandonadas, minas, torres, acampamentos, monumentos, cidades destruídas, florestas especiais, cavernas, passagens, locais históricos | ✅ | 0.13 |
| MUN-08 | Estruturas com variação de aparência, local, recursos e eventos; algumas exploráveis, conquistáveis, reconstruíveis ou usáveis como ponto estratégico | ✅ | 0.13 |
| MUN-09 | Geografia do DF parecida com a da Terra-média (montanhas, Mordor, florestas nos lugares certos) | 🔬 | pós-1.0 |

## Fluxo-alvo
```
Título do DF → [Terra-média: Jogar] → Offline | Criar sala | Entrar com código
   → Regras da partida (host/offline) → Seleção de reinos (cartões) → "Começar"
   → mod garante o mundo (gera ou baixa) → mod escolhe o local do reino → mod embarca com a expedição do reino
   → fortaleza carregada, painel do reino aberto
```

## Reusar / adaptar / criar
| Necessidade | Do DF | Como |
|---|---|---|
| Gerar mundo | **Reusar** gerador (preset do mod com parâmetros fixos) | `-gen` não carrega mods; via tela "Criar novo mundo" com mods ativados pelo DFHack (testado na Fase 0) |
| Mesmo mundo para todos | **Criar** transferência (feito na v0.3.1) | sala envia a pasta |
| Escolher local | **Adaptar** tela de embarque (`viewscreen_choose_start_sitest`) | posicionar `region_pos` automaticamente (já fazemos para a sugestão) |
| Expedição | **Adaptar** tela de preparação (`viewscreen_setupdwarfgamest`) | preencher com o perfil do reino e confirmar sozinho (pesquisa P-01) |
| Estruturas procedurais | **Reusar** sites do DF (ruínas, covis, torres já existem) + **criar** camada estratégica | marcar sites do DF como pontos estratégicos; gerar locais extras no mapa estratégico |

## Limitações
- **L-01 Pular o embarque.** O DF não tem API para criar uma fortaleza sem passar pelas telas de embarque, e
  `gui.simulateInput` não funcionou na tela de título (Fase 0). **Alternativa:** o mod conduz essas telas sozinho,
  por baixo de uma tela de carregamento própria (o jogador não interage com elas): define o local, aplica o perfil
  de expedição e confirma. Precisa da pesquisa **P-01** (teclas simuladas nessas telas, ou chamar as ações delas
  pelo DFHack). Se não for possível automatizar 100%, o plano B é deixar só **um** clique visível ("Embarcar")
  com tudo pré-preenchido. **Resolvida na v0.8** por clique simulado; as posições dos botões dependem do tamanho
  da janela (medidas em 2560x1080) — se uma tela não responder, o mod para e explica o plano B.
- **L-04 Geografia.** Pintar mapas de parâmetros pela memória não funcionou (pesquisa da v0.3). O caminho é o
  *world painter*/preset avançado — pesquisa pós-1.0. Até lá, o mapa estratégico é abstrato e cada reino embarca
  no lugar do mundo do DF que melhor combina com seu bioma.
- A história do mundo não é determinística entre máquinas → o mundo sempre é **transferido**, não regerado.
- Depois de baixar o mundo o DF precisa reiniciar (ele só lista mundos ao abrir). Pesquisa P-01 inclui tentar
  recarregar a lista de mundos.

## Dependências
Raças (02) para o perfil da expedição; Multiplayer (08) para o mundo compartilhado; Localização (10).
