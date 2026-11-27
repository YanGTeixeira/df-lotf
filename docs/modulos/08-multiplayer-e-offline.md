# 08 — Multiplayer online e modo offline

## Objetivo
- **Offline**: 1 humano + IAs, sem rede, com as mesmas regras e sistemas do multiplayer.
- **Online real**: jogadores em computadores diferentes pela internet, sala com regras configuráveis,
  **código de convite**, início pelo anfitrião, IAs nos reinos livres, reconexão, validação e estabilidade
  sem depender só do PC do anfitrião.

## Estado atual (v0.2–v0.4.1)
- Servidor da sala em Lua dentro do DF do host (TCP, JSON por linha); host também é cliente. ✅
- Lobby: reino único, pronto, iniciar (≥ 2). ✅
- Sincronia por par de reinos (15 dias em paz; tempo de marcha em guerra/caravana). ✅
- Reconexão por token; sala persistida; ausência (IA assume; 1 conectado = pausa). ✅
- Mundo compartilhado transferido pela sala. ✅
- Eventos entregues até confirmação e aplicados uma única vez. ✅
- Conexão por **IP:porta** (exige porta aberta no roteador). 🟡
- Não há modo offline nem regras da partida configuráveis. ❌

## Requisitos
| ID | Requisito | Estado | Versão |
|---|---|---|---|
| MP-01 | Sala com regras: nº de reinos, limite de jogadores, dificuldade e agressividade da IA, duração (anos), condições de vitória | ⏳ | 0.7 |
| MP-02 | **Modo offline**: mesma sala, local, sem rede; demais reinos da IA | ⏳ | 0.7 |
| MP-03 | Offline sem pausa por "só 1 jogador" (regra de ausência vale só online) | ⏳ | 0.7 |
| MP-04 | **Código de convite** único gerado ao criar a sala; tela "Entrar com código" | ⏳ | 0.8 |
| MP-05 | Funciona pela internet **sem abrir porta no roteador** | 🔬 | 0.8 |
| MP-06 | Infraestrutura gratuita ou de custo mínimo, confiável | 🔬 | 0.8 |
| MP-07 | Estado oficial fora do PC do host (sala continua se o host cair) | ⏳ | 0.8 |
| MP-08 | Sincronização de eventos, recursos, guerras, movimentos e decisões | 🟡 | contínuo |
| MP-09 | Reconexão, abandono (IA assume), prevenção de ações duplicadas, validação no servidor | 🟡 | 0.8 |
| MP-10 | IAs preenchem reinos livres em partidas mistas | 🟡 | 0.7 |
| MP-11 | Anfitrião inicia quando todos estão prontos | ✅ | 0.2 |

## Arquitetura-alvo
```
  DF do jogador A ──┐                         ┌── DF do jogador B
  (cliente do mod)  │   TCP (JSON por linha)  │   (cliente do mod)
                    └──►  RELAY / SALA  ◄─────┘
                          (servidor público, sem estado de jogo do DF)
                          • código de convite → sala
                          • estado oficial da camada estratégica
                          • IAs rodam aqui (online) ou no PC (offline)
```
- A lógica da sala (`sala.lua`) já é **pura** e roda igual em qualquer Lua 5.3 com luasocket. A proposta é
  rodá-la também num processo Lua fora do DF (o *relay*), que mantém a partida viva mesmo se o host cair.
- **Offline** = a mesma sala rodando dentro do DF, sem abrir porta, com 1 humano e as IAs.
- O código de convite identifica a sala no relay (ex.: `ERED-4K7Q`). Sem relay, o código pode embutir IP:porta
  (funciona só com porta aberta) — mantido como alternativa sem servidor.

## Limitações
- **L-06 Internet sem servidor.** O plugin `luasocket` do DFHack só tem TCP, sem TLS e sem UDP hole punching;
  dois PCs atrás de NAT não se conectam sem porta aberta ou um intermediário. **Alternativa adotada como
  proposta:** relay próprio (código aberto, neste repositório) num servidor gratuito (ex.: VM *Always Free* de
  nuvem) ou barato. Serviços "serverless" gratuitos exigem WebSocket/TLS, que o DF não fala direto — só com um
  programa auxiliar, o que complica a instalação. **Decisão pendente do autor** (D-P1 em `decisoes.md`):
  quem hospeda o relay.
- `connect()` do plugin é bloqueante (2–21 s quando falha): reconexão com espera crescente; ideal é contribuir um
  connect não bloqueante ao DFHack.
- Relógios independentes por jogador: resolvido com a janela de sincronia por par.

## Dependências
Regras da partida (13), IA (05), Localização (10: mensagens viajam como chaves).
