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
- Modo offline e regras da partida configuráveis (v0.7). ✅
- **Internet (v0.16)**: código de convite, três caminhos para o host ser alcançado sem servidor pago (UPnP por
  script do Windows, túnel gratuito bore, porta à mão + IP público), validação estrita no servidor e migração de
  host a partir da cópia que cada cliente guarda. ✅

## Requisitos
| ID | Requisito | Estado | Versão |
|---|---|---|---|
| MP-01 | Sala com regras: nº de reinos, limite de jogadores, dificuldade e agressividade da IA, duração (anos), condições de vitória | ✅ (v0.7; condição "conquista" chega na v0.9) | 0.7 |
| MP-02 | **Modo offline**: mesma sala, local, sem rede; demais reinos da IA | ✅ (v0.7: sala em memória, sem rede) | 0.7 |
| MP-03 | Offline sem pausa por "só 1 jogador" (regra de ausência vale só online) | ✅ (v0.7) | 0.7 |
| MP-04 | **Código de convite** único gerado ao criar a sala; tela "Entrar com código" | ✅ (D-51: o campo "Código ou endereço" da sala) | 0.16 |
| MP-05 | Funciona pela internet **sem abrir porta no roteador** | ✅ (D-50: UPnP pelo script ou túnel bore; porta à mão continua) | 0.16 |
| MP-06 | Infraestrutura gratuita: PC do host + UPnP/túnel gratuito (D-20) | ✅ (D-50) | 0.16 |
| MP-07 | Sala sobrevive à queda do host: **migração de host** a partir da cópia do estado nos clientes (D-20) | ✅ (D-52) | 0.16 |
| MP-08 | Sincronização de eventos, recursos, guerras, movimentos e decisões | 🟡 | contínuo |
| MP-09 | Reconexão, abandono (IA assume), prevenção de ações duplicadas, validação no servidor | ✅ (D-49: ações numeradas, carga/pagamento/tropas conferidos no modo internet, limite de mensagens; L-21) | 0.16 |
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

## Como funciona pela internet (v0.16)
- **Criar**: "Criar partida pela internet" (modo `internet`). Na tela **Conexão** (Shift+C na sala) o host escolhe
  como os outros chegam: (1) *abrir a porta pelo roteador* — o mod copia um comando; Windows+R, Ctrl+V, Enter; o
  script `rede/abrir_porta.ps1` pede a porta ao roteador por UPnP e grava `upnp.json`; (2) *túnel* — o mod copia o
  comando de `rede/tunel.ps1`, que roda o `bore.exe` e grava `tunel.json` (ou o host cola o `bore.pub:NNNNN`);
  (3) *porta à mão* — "descobrir meu IP público" e "Usar". O código aparece na sala e em Conexão (botão copiar).
- **Entrar**: colar o código (`TM-XXXX-XXXX-X`) ou `IP[:porta]` / `bore.pub:NNNNN` no campo "Código ou endereço".
- **Validação**: veja D-49. Antes de uma ação com itens o cliente declara o estoque das chaves envolvidas
  (mensagem `estoque`) e manda o censo antes de pagamentos e exércitos; cada ação leva `acao` (número crescente).
- **Host caiu**: a sala avisa; em Conexão, "Assumir a sala" (depois de 60 s) e "Entrar no código novo" (D-52).
  Mensagens novas: `copia_sala` (servidor → clientes) e `estoque` (cliente → servidor); o `ola` leva a `geracao`.

## Limitações
- **L-21 Validação por coerência.** O servidor não vê a fortaleza dos clientes: confere o que sai contra o que o
  próprio cliente declarou (estoque, censo, equipamento). Um cliente modificado que declare estoque falso ainda
  consegue inventar itens dentro dos limites; a validação barra repetição, formatos, artefatos e excessos.
- **L-22 Código novo fora do jogo.** Sem servidor de encontro, quem assume a sala passa o código novo pelos
  amigos (mensagem, Discord); os clientes não acham o novo host sozinhos.
- **L-23 Rede sem criptografia.** O `luasocket` não tem TLS: o tráfego é texto puro. Não há senhas, mas o token
  de reconexão viaja em claro (alguém na rota poderia se passar pelo jogador). O `bore.pub` é um serviço gratuito
  de terceiros, sem garantia; com CGNAT só o túnel funciona.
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
