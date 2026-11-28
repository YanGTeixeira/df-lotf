# Roadmap

> Substitui as seções "v0.5–v1.0" do antigo plano (agora `historico.md`). Requisitos referenciados por ID
> (ver `docs/modulos/`). Cada versão é **jogável**, tem testes próprios e só fecha quando todos os critérios
> forem cumpridos. Resultado real de cada versão: `historico.md` e `acompanhamento.md`.

## Visão das dependências
> 2026-11-27 (D-23): foco em **offline + rede local** primeiro; a internet de verdade (código de convite, sem
> abrir porta, migração de host) fica para o fim, logo antes do balanceamento.
```
0.5 Fundação (docs + PT/EN)
 └─► 0.6 Pesquisa técnica II (P-01..P-05) ─────────────┬──────────────┬─────────────┐
      └─► 0.7 Reino estratégico + regras + OFFLINE + LAN│              │             │
           ├─► 0.8 Início direto ◄──────────── P-01, P-03              │             │
           └─► 0.9 Guerra I (exércitos, marcha, batalha estratégica)   │             │
                ├─► 0.10 Raças e eventos ◄─────────────────────────────┘ (P-03)      │
                │    └─► 0.11 Tecnologias + IA completa + vitória completa ◄── P-04  │
                └─► 0.12 Guerra II (batalha dentro do DF) ◄───────────────────────── P-02
0.13 Conteúdo e estruturas ─► 0.14 Interface do DF ─► 0.15 Arte ─► 0.16 Online real (P-05) ─► 0.17 Balanceamento ─► 1.0 Lançamento
```

## Versões concluídas
v0.1 núcleo · v0.2 multiplayer · v0.3 mapa · v0.3.1 mundo compartilhado · v0.4 diplomacia e comércio ·
v0.4.1 tema e UX · v0.5 fundação (docs + PT/EN) · v0.6 pesquisa técnica II · v0.7 reino estratégico, offline
e LAN · v0.8 início direto · v0.9 guerra I · v0.10 raças e eventos · v0.11 tecnologias, IA e vitória · v0.12 guerra II
(batalha no DF) · v0.13 conteúdo e estruturas · v0.14 interface do DF e resoluções · v0.15 arte das raças · v0.16 online
pela internet · v0.17 balanceamento · v1.0 lançamento — detalhes em
`historico.md`.

---

## v0.5 — Fundação: documentação e localização
**Objetivo:** base organizada para tudo o que vem depois: documentação modular, e todo texto do mod em PT/EN.
**Escopo:** LOC-01..08, LOC-10, INT-05, INT-02 (EN).
**Critérios de conclusão:**
- Documentação modular, roadmap, decisões e acompanhamento publicados em `docs/`.
- Nenhum texto exibido literal nas telas (lint passa).
- Catálogos PT e EN com as mesmas chaves e parâmetros (teste).
- Troca de idioma na tela de título, na sala e no painel; preferência salva; efeito sem reiniciar o DF.
- Avisos e notícias da sala chegam como chave + parâmetros e aparecem no idioma de cada jogador
  (testado com o jogador falso).
- Todas as telas conferidas em PT e EN sem cortes; todos os testes antigos passam.

## v0.6 — Pesquisa técnica II
**Objetivo:** responder às perguntas que decidem o desenho das próximas versões, com protótipos descartáveis.
**Escopo:** P-01 (embarque automático), P-02 (criador de unidades / saída de soldados), P-03 (raças jogáveis
por RAW), P-04 (receitas em tempo de jogo), P-05 (online sem servidor pago: UPnP, túnel gratuito, migração de host).
**Critérios:** cada pergunta com resposta "sim / não / sim com ressalvas" em `pesquisa.md`, protótipo em
`prototipos/fase2/`, e as limitações L-xx e o roadmap atualizados conforme o resultado.

## v0.7 — Reino estratégico, regras da partida, modo offline e rede local
**Objetivo:** primeira versão jogável **sozinho contra a IA**, e com amigos na **mesma rede (LAN)**.
**Escopo:** ECO-02..05, ECO-08, IA-01..03, IA-11, IA-12, MP-01..03, MP-10, VIT-01, VIT-03 (parcial: tempo +
pontuação simples), VIT-06 (básica), VIT-07, DIP-04, DIP-09.
**Entregas:** `regras.lua` (configuração da partida), `simulacao.lua` (economia dos reinos da IA), `ia.lua`
(agente econômico/diplomático), tela "Nova partida" (offline / rede local, regras; LAN pelo IP local do host, sem abrir porta), fim de partida por tempo com
ranking simples.
**Critérios:** partida offline completa (escolher reino → jogar → IAs crescem, comerciam e negociam → fim por
tempo → ranking); simulação de 10 anos só com IAs sem valores inválidos; regras visíveis no lobby; partida
em rede local com 2 jogadores + IAs (jogador falso na mesma máquina conta como teste automático).

> **Consequências da v0.6 para a v0.8:** condutor de telas por clique simulado com conferência de cada tela
> (plano B: um clique "Embarcar"); escolha de local que evita quadrado só de montanha/água; entidade RAW própria
> por reino (TM_*) com `SITE_CONTROLLABLE`, e complemento em tempo de jogo (reações, picareta, comida/bebida).

## v0.8 — Início direto ✅ (2026-11-27)
**Objetivo:** do título à fortaleza escolhendo só o reino.
**Escopo:** MUN-01..06, RAC-01, RAC-02. **Depende de:** P-01, P-03.
**Critérios:** offline e online: "Jogar" → reino → fortaleza rodando, sem telas de embarque do DF; cada reino
embarca no bioma certo com a expedição do reino (e a raça certa, se P-03 permitir).

## v0.9 — Guerra I: exércitos, marcha e batalha estratégica ✅ (2026-11-27)
**Escopo:** GUE-01..05, GUE-06 (estratégica), GUE-09..11, GUE-13, GUE-14, DIP-05..08, DIP-10, VIT-02,
ECO-09, ECO-10.
**Critérios:** humano monta exército, soldados saem da fortaleza, marcham com eventos, batalham, conquistam
região, voltam com saque; baixas aplicadas de verdade; IA também ataca e defende; conquista total encerra a partida.

## v0.10 — Raças e eventos ✅ (2026-11-27)
**Escopo:** RAC-03..07, ECO-07, PRO-06..08.
**Critérios:** cada raça tem pelo menos 3 regras próprias com efeito medido (ex.: elfos perdem humor ao
desmatar); eventos aleatórios afetam humano (no DF) e IA (no modelo).

## v0.11 — Tecnologias, IA completa e vitória completa ✅ (2026-11-27)
**Escopo:** PRO-01..05, IA-04..10, GUE-12, VIT-03..06, RAC-08. **Depende de:** P-04.
**Critérios:** árvore jogável por raça; IA pesquisa, constrói, arma e guerreia com personalidade e dificuldade;
todas as condições de vitória e a tela de encerramento completa.

## v0.12 — Guerra II: batalha dentro do DF ✅ (2026-11-27)
**Escopo:** GUE-07, GUE-08, GUE-10 (no DF), RAC-10. **Depende de:** P-02.
**Critérios:** exército de um humano aparece como cerco no DF do outro; resultado volta ao atacante.

## v0.13 — Conteúdo e estruturas do mapa ✅ (2026-11-28)
**Escopo:** ITE-01..07, MUN-07, MUN-08, ART-05, LOC-09.
**Critérios:** materiais, equipamentos e receitas do mod jogáveis por povo e tecnologia; artefatos com efeito;
estruturas do mapa exploráveis, conquistáveis e reconstruíveis por humano e IA.

## v0.14 — Interface do DF e resoluções ✅ (2026-11-28)
**Escopo:** INT-02, INT-06..08.
**Critérios:** inventário das telas do DF quebradas em PT com prints (`docs/inventario/`); dicionário complementar
do dfint instalável e removível pelo mod, sem perder o dicionário do jogador; nenhuma tela do mod com texto
cortado ou fora do lugar em PT e EN nas grades de 1366×768, 1920×1080 e 2560×1080 (teste automático) e conferidas
no DF com e sem gráficos.

## v0.15 — Arte das raças ✅ (2026-11-28)
**Escopo:** ART-02..04, ART-06. Arte procedural no estilo atual (D-21).
**Critérios:** cada povo reconhecível no DF com gráficos (insígnia do reino sobre os sprites do DF, sem copiá-los);
itens do mod com sprite próprio e visíveis no boneco; oficina própria de cada povo, com e sem gráficos; animações
onde o DF permite (telas do mod); conferido no DF com os 4 povos.

## v0.16 — Multiplayer online real (internet) ✅ (2026-11-28; falta a partida entre 2 PCs em redes diferentes)
**Objetivo:** jogar pela internet sem abrir portas, com código de convite.
**Escopo:** MP-04..07, MP-09, ECO-06. **Depende de:** P-05. Sala no PC do host, sem servidor pago (D-20).
**Critérios:** 2 PCs em redes diferentes jogam uma partida com código; host cai e a sala continua; ações
duplicadas/inválidas são rejeitadas no servidor (testes).
**Entregas:** `convite.lua` (código), `validacao.lua` (servidor), tela "Conexão" (`terra-media/conexao`), scripts
`rede/abrir_porta.ps1` (UPnP) e `rede/tunel.ps1` (bore), cópia da sala e "assumir a sala" (D-49..D-52).

## v0.17 — Balanceamento e testes completos → v1.0 ✅ (2026-11-28)
Partidas completas offline e online, equilíbrio entre raças, estabilidade, traduções, vitória. v1.0 = release
pública.
**Feito:** simulador de balanceamento; correções de paridade (Mordor não come), Fronteiras, ritmo das tecnologias,
reação a quem vai vencer, pontuação por capacidade (D-53..D-56). **Critério usado:** em 40 partidas só com IAs por
cenário (5 anos; pacífico, normal e agressivo), nenhum povo abaixo de ~10% nem acima de ~50% de vitórias.
**Fica para a 1.0 / depois:** partida real entre 2 PCs em redes diferentes (precisa de um segundo jogador); no modo
agressivo Gondor ainda é favorito e Mordor vira alvo de todos; em partidas de 10 anos Mordor raramente vence pela
tecnologia (é o povo da conquista).

## v1.0 — Lançamento ✅ (2026-11-28)
**Objetivo:** release pública: README de baixar e instalar, "Como jogar" com o que o mod acrescenta e altera, e o
mod publicado.
**Entregas (D-57):** `README.md` / `README.en.md`; site do mod no GitHub Pages (`site/`, PT + EN: início, instalar,
como jogar, multiplayer, ajuda) com botão de baixar; `ferramentas/empacotar.sh` → `dist/terra-media.zip` (com os
gráficos); licença MIT; versão 1.0.0.
**Publicar:** tag `v1.0.0`, Release no GitHub com o `terra-media.zip` e as notas de `docs/lancamento-v1.0.md`; ligar
o Pages (Settings > Pages > Source = GitHub Actions).
**Depois da 1.0:** partida real entre 2 PCs; geografia da Terra-média no gerador (MUN-09); novos reinos (RAC-09).