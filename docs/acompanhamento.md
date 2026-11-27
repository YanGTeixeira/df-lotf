# Acompanhamento do desenvolvimento

> Atualizado a cada etapa. Última atualização: 2026-11-27.

## Onde estamos
- **Versão estável:** v0.5 (fundação: documentação e localização PT/EN).
- **Em desenvolvimento:** v0.6 — Pesquisa técnica II (P-01..P-05).
- **Próxima:** v0.7 — Reino estratégico, regras da partida, modo offline, rede local e IA básica.
- **Ordem (D-23):** offline + rede local primeiro; internet real na v0.16.

## Estado dos módulos
| Módulo | Estado | Observação |
|---|---|---|
| 01 Visão geral | ✅ documentado | |
| 02 Raças e reinos | 🟡 | 4 reinos com modificadores; todos jogam como anões do DF (L-02) |
| 03 Geração do mundo / início | 🟡 | mundo compartilhado e sugestão de embarque; embarque ainda manual (L-01) |
| 04 Economia | 🟡 | censo, caravanas e trocas entre humanos; IA sem economia |
| 05 IA | 🟡 | só responde propostas |
| 06 Diplomacia | ✅ base (v0.4) | faltam ameaças, tributos, acordos recorrentes |
| 07 Guerras | ⏳ | só a declaração; exércitos a partir da v0.9 |
| 08 Multiplayer / offline | 🟡 | sala por IP:porta (serve para LAN); offline na v0.7; internet real na v0.16 |
| 09 Interface | 🟡 | tema completo no mod, seletor de idioma; telas do DF não revisadas |
| 10 Localização | ✅ (v0.5) | PT/EN, 462 chaves; falta só LOC-09 (itens do mod, v0.13) |
| 11 Itens | ⏳ | só mithril de teste |
| 12 Progressão e eventos | ⏳ | |
| 13 Vitória | ⏳ | |
| 14 Arte | 🟡 | mapa, brasões, moldura; sem sprites de criaturas |
| 15 Requisitos técnicos | ✅ documentado | 12 limitações e 5 pesquisas abertas |
| 16 Testes | 🟡 | 49 testes automáticos (inclui fumaça das telas nos 2 idiomas) + jogador falso + `verificar_idiomas.py` |

## v0.5 — progresso
- [x] Ler a especificação e a documentação existente
- [x] Especificação original salva (`docs/especificacao/`)
- [x] Documentação por módulos (`docs/modulos/01..16`)
- [x] Roadmap (`docs/roadmap.md`), decisões (`docs/decisoes.md`), histórico (`docs/historico.md`)
- [x] Sistema de localização (`idioma.lua` + catálogos)
- [x] Migrar textos de todas as telas e módulos para chaves
- [x] Mensagens da sala como chave + parâmetros
- [x] Seletor de idioma (título, sala, painel)
- [x] Testes de catálogo + lint de literais
- [x] Conferência visual PT e EN
- [x] Fechar versão (docs, histórico, commit)

## v0.6 — progresso
- [x] P-05 online sem servidor pago — sim, com ressalvas (convite, migração de host e cópia para a área de
      transferência testados; UPnP pelo Windows responde). Teste real de UPnP/túnel adiado para a v0.16 (D-23)
- [x] P-01 embarque automático — sim, com ressalvas (título → mundo → fortaleza → local → avisos → jogar,
      tudo por clique simulado; posições dependem do tamanho da janela)
- [x] P-03 raças jogáveis — sim, com ressalvas (fortaleza de elfos criada; entidade e expedição precisam ser
      completadas pelo mod: entidades RAW próprias por reino + complemento em tempo de jogo)
- [x] P-02 criador de unidades — não por ora (`create-unit` segue quebrado); plano B D-19; volta na v0.12
- [x] P-04 receitas e oficinas em tempo de jogo — sim (lista de reações da entidade muda o menu na hora;
      cada reino precisa da própria entidade RAW; reaplicar ao carregar)
- [ ] Atualizar limitações (L-xx) e roadmap conforme os resultados; fechar a versão

## Problemas conhecidos
- Nomes de itens/materiais vêm do DF (tradução dfint): aparecem misturados na tela de carga em EN — v0.13/v0.14.
- O menu do próprio DF segue a tradução dfint, não o seletor do mod — v0.14.
- Telas do DF com tradução quebrada (dfint) — v0.14.
- Após baixar o mundo é preciso reiniciar o DF (L-01/P-01).

## Decisões pendentes do autor
Nenhuma. Respondidas em 2026-11-27: online no PC do host ou serviço gratuito (D-20), arte procedural (D-21), 4 reinos na 1.0 (D-22).
