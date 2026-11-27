# Acompanhamento do desenvolvimento

> Atualizado a cada etapa. Última atualização: 2026-11-27.

## Onde estamos
- **Versão estável:** v0.7 — Reino estratégico, regras da partida, modo offline, rede local e IA básica.
- **Próxima:** v0.8 — Início direto.
- **Ordem (D-23):** offline + rede local primeiro; internet real na v0.16.

## Estado dos módulos
| Módulo | Estado | Observação |
|---|---|---|
| 01 Visão geral | ✅ documentado | |
| 02 Raças e reinos | 🟡 | 4 reinos com modificadores; todos jogam como anões do DF (L-02) |
| 03 Geração do mundo / início | 🟡 | mundo compartilhado e sugestão de embarque; embarque ainda manual (L-01) |
| 04 Economia | 🟡 | modelo estratégico comum, economia da IA, comércio entre todos, recipientes, renda de território; faltam guerra/saque (v0.9) |
| 05 IA | 🟡 | economia própria, propõe e avalia trocas/tratados/acordos, responde pelo ausente, log legível; sem guerra (v0.9) |
| 06 Diplomacia | ✅ base (v0.4) + acordos (v0.7) | faltam ameaças e tributos |
| 07 Guerras | ⏳ | só a declaração; exércitos a partir da v0.9 |
| 08 Multiplayer / offline | 🟡 | offline (sem rede) e LAN com regras e IAs (v0.7); internet real na v0.16 |
| 09 Interface | 🟡 | tema completo no mod, seletor de idioma; telas do DF não revisadas |
| 10 Localização | ✅ (v0.5) | PT/EN, 591 chaves; falta só LOC-09 (itens do mod, v0.13) |
| 11 Itens | ⏳ | só mithril de teste |
| 12 Progressão e eventos | ⏳ | |
| 13 Vitória | 🟡 | regras da partida, fim por tempo, placar e histórico mensal (v0.7); conquista na v0.9 |
| 14 Arte | 🟡 | mapa, brasões, moldura; sem sprites de criaturas |
| 15 Requisitos técnicos | ✅ documentado | 13 limitações (L-13: IP local) |
| 16 Testes | 🟡 | 63 testes automáticos (fumaça das telas nos 2 idiomas, simulação de 10 anos, partida offline acelerada) + jogador falso + `verificar_idiomas.py` |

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
- [x] Atualizar limitações (L-xx) e roadmap conforme os resultados; fechar a versão

## v0.7 — progresso
- [x] `regras.lua`: modo, duração, dificuldade, agressividade, reinos participantes, limite de jogadores, pesos
- [x] `simulacao.lua`: modelo de reino comum (ECO-02), economia da IA (ECO-03), renda de território (ECO-08)
- [x] Mercadorias da IA como itens de verdade, inclusive bebida em barril (ECO-05); valores calibrados no DF
- [x] `ia.lua` + `partida.lua`: IA pela mesma API (IA-01), economia (IA-02), diplomacia ativa (IA-03),
      responde pelo ausente (IA-11), log de decisões (IA-12), preenche reinos livres (MP-10, DIP-09)
- [x] Acordos comerciais recorrentes de 3/6/12 meses, parcelas automáticas (DIP-04)
- [x] Modo offline sem rede e sem pausa (MP-02, MP-03); tela "Nova partida" com as regras (MP-01, VIT-01)
- [x] Fim por tempo, pontuação simples e placar com evolução mensal (VIT-03 parcial, VIT-06 básica, VIT-07)
- [x] Testes: 63 automáticos; simulação de 10 anos só com IAs sem valores inválidos
- [x] Roteiro manual (2026-11-27), na fortaleza de teste `region2`, sem salvar:
  1. Título → Sala → "Jogar sozinho" → regras → lobby mostra as regras; Pronto/mundo escondidos; Iniciar.
  2. Carregar a fortaleza: a contagem começa; em 5 dias Gondor propõe troca pedindo barricas reais da fortaleza.
  3. Aceitar pela tela de diplomacia: 6 barricas saem; 30 dias depois chegam 3 camisas; bebida de Gondor sobe.
  4. Fim do 1º mês: placar e histórico; IAs trocam entre si; aba "decisões da IA" legível.
  5. Renda de território e parcela de acordo aplicadas na fortaleza (itens criados/retirados, avisos).
  6. Rede local: host + jogador falso (Gondor) + 2 IAs; IA recusa aliança com motivo, aceita passagem,
     renda chega ao falso, placar com os dois censos.
  7. Fim por tempo (início adiantado em 1 ano): "Fim da partida! Erebor venceu.", placar abre sozinho, o
     cliente recebe `fim`. Saída da sala e jogador falso encerrado.
- [x] Correções achadas no roteiro: riqueza do DF (`plotinfo.tasks.wealth`) defasada → soma de `getValue`;
      IA começava sem o equivalente aos bens da expedição; registro de eventos aplicados valia entre salas
      diferentes (evento de renda ignorado); placar sem os censos até o fim do 1º mês; chaves do catálogo
      (`PLANT_MAT:`) diferentes das dos itens reais (`PLANT:`); "1º" virava "1?" com o dfint; ações da IA
      sem tradução no placar.

## Problemas conhecidos
- Nomes de itens/materiais vêm do DF (tradução dfint): aparecem misturados na tela de carga em EN — v0.13/v0.14.
- O menu do próprio DF segue a tradução dfint, não o seletor do mod — v0.14.
- Telas do DF com tradução quebrada (dfint) — v0.14.
- Após baixar o mundo é preciso reiniciar o DF (L-01/P-01).
- O host de rede local precisa descobrir o próprio IP com `ipconfig` (L-13).
- Pesos da pontuação não são editáveis na tela (padrão fixo) — v0.12.

## Decisões pendentes do autor
Nenhuma. Respondidas em 2026-11-27: online no PC do host ou serviço gratuito (D-20), arte procedural (D-21), 4 reinos na 1.0 (D-22).
