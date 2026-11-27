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
| MP-01 | Sala com regras: nº de reinos, limite de jogadores, dificuldade e agressividade da IA, duração (anos), condições de vitória | ✅ (v0.7; condição "conquista" chega na v0.9) | 0.7 |
| MP-02 | **Modo offline**: mesma sala, local, sem rede; demais reinos da IA | ✅ (v0.7: sala em memória, sem rede) | 0.7 |
| MP-03 | Offline sem pausa por "só 1 jogador" (regra de ausência vale só online) | ✅ (v0.7) | 0.7 |
| MP-04 | **Código de convite** único gerado ao criar a sala; tela "Entrar com código" | ⏳ | 0.16 |
| MP-05 | Funciona pela internet **sem abrir porta no roteador** | 🔬 | 0.16 |
| MP-06 | Infraestrutura gratuita: PC do host + UPnP/túnel gratuito (D-20) | 🔬 | 0.16 |
| MP-07 | Sala sobrevive à queda do host: **migração de host** a partir da cópia do estado nos clientes (D-20) | ⏳ | 0.16 |
| MP-08 | Sincronização de eventos, recursos, guerras, movimentos e decisões | 🟡 | contínuo |
| MP-09 | Reconexão, abandono (IA assume), prevenção de ações duplicadas, validação no servidor | 🟡 | 0.16 |
| MP-10 | IAs preenchem reinos livres em partidas mistas | ✅ (v0.7) | 0.7 |
| MP-11 | Anfitrião inicia quando todos estão prontos | ✅ | 0.2 |

> **Ordem (D-23):** offline e rede local (LAN) na v0.7; internet de verdade só na v0.16.

## Arquitetura-alvo (D-20: sem servidor pago)
```
  DF do jogador B ──┐                            ┌── DF do jogador C
  (cliente do mod)  │     TCP (JSON por linha)   │   (cliente do mod)
                    └──►  endereço público  ◄────┘
                          (porta aberta por UPnP, túnel TCP gratuito
                           ou porta manual)
                                   │
                          DF do HOST: sala + IAs + estado oficial
                          (cópia do estado vai para todos os clientes)
```
- A sala continua no DF do host (como hoje). O que muda é **como os outros chegam até ela**:
  1. **UPnP**: o mod pede ao roteador para abrir a porta (se a P-05 mostrar que dá para fazer a partir do DFHack);
  2. **túnel TCP gratuito** rodando no PC do host (serviço que dá um endereço público e repassa para a porta local);
  3. **porta aberta à mão** (como hoje) — sempre disponível.
- **Código de convite**: codifica o endereço público + porta (ex.: `ERED-4K7Q-...`); "Entrar com código" decodifica.
- **Não depender só do host (MP-07)**: todo cliente guarda uma cópia do estado da camada estratégica (já recebe
  sincronia e eventos). Se o host cair por mais de N minutos, os jogadores podem eleger um **novo host**, que
  sobe a sala a partir da cópia mais recente e gera um código novo; ao voltar, o antigo host entra como jogador.
- **Offline** = a mesma sala rodando dentro do DF, sem abrir porta, com 1 humano e as IAs.

## Limitações
- **L-06 Internet sem servidor.** O plugin `luasocket` do DFHack só tem TCP, sem TLS e sem UDP hole punching;
  dois PCs atrás de NAT não se conectam sem porta aberta ou um intermediário. Um relay em nuvem resolveria, mas
  exige servidor mantido por alguém. **Decidido (D-20):** sem servidor pago — a sala fica no PC do host; NAT
  resolvido por UPnP (se o DFHack permitir), por um túnel TCP gratuito no PC do host, ou por porta aberta à mão;
  migração de host para a partida não depender só dele. A pesquisa P-05 escolhe o caminho.
- `connect()` do plugin é bloqueante (2–21 s quando falha): reconexão com espera crescente; ideal é contribuir um
  connect não bloqueante ao DFHack.
- Relógios independentes por jogador: resolvido com a janela de sincronia por par.

## Dependências
Regras da partida (13), IA (05), Localização (10: mensagens viajam como chaves).
