# Acompanhamento do desenvolvimento

> Atualizado a cada etapa. Última atualização: 2026-11-28.

## Onde estamos
- **Versão estável:** v1.0 — Lançamento (README, site do mod, pacote `terra-media.zip`, licença MIT).
- **Próxima:** pós-1.0 — partida real entre 2 PCs, geografia da Terra-média (MUN-09), novos reinos (RAC-09).
- **Ordem (D-23):** offline + rede local primeiro; internet real na v0.16.

## Estado dos módulos
| Módulo | Estado | Observação |
|---|---|---|
| 01 Visão geral | ✅ documentado | |
| 02 Raças e reinos | 🟡 | ficha completa (RAC-01); cada reino joga com a própria raça (RAC-02, v0.8); regras e necessidades por povo (RAC-03..07, v0.10); personalidade da IA por povo (RAC-08, v0.11); tropas no DF na v0.12 |
| 03 Geração do mundo / início | 🟡 | início direto offline e LAN (v0.8); estruturas do mapa: exploração, conquista, reconstrução e eventos (v0.13); geografia fiel pós-1.0 |
| 04 Economia | 🟡 | modelo estratégico comum, economia da IA, comércio, recipientes, renda de território; saque e abastecimento dos exércitos (v0.9); bem-estar muda produtividade e moral (ECO-07, v0.10) |
| 05 IA | ✅ (v0.11) | economia, diplomacia, guerra (v0.9); personalidade, objetivos, obras, pesquisa, reação a ameaças, reforço, recuo, colonização e ambição de conquista (v0.11) |
| 06 Diplomacia | ✅ base (v0.4) + acordos (v0.7) + tratados de guerra (v0.9) | ultimato, tributo, vassalagem, cessão, chamado |
| 07 Guerras | ✅ (v0.12) | exércitos, marcha, batalha estratégica, conquista, saque (v0.9); reforço e recuo (v0.11); batalha e cerco dentro do DF do defensor humano, oficinas destruídas (v0.12) |
| 08 Multiplayer / offline | ✅ (v0.16) | offline e LAN (v0.7); internet com código de convite, UPnP/túnel/porta à mão, validação estrita e migração de host (v0.16); falta jogar entre 2 PCs em redes diferentes |
| 09 Interface | ✅ (v0.14) | tema completo no mod, seletor de idioma; verificador de layout nas resoluções-alvo (automático); inventário das telas do DF e dicionário complementar do dfint (tela Tradução do DF); abas do DF em inglês (L-17) |
| 10 Localização | ✅ (v0.13) | PT/EN, 1531 chaves; itens do mod com nome traduzido nas telas do mod (LOC-09) |
| 11 Itens | ✅ (v0.13) | materiais, equipamentos por povo, 6 artefatos, receitas por tecnologia e povo, renda regional, tela Tesouros |
| 12 Progressão e eventos | ✅ (v0.11) | 9 eventos aleatórios + 7 da Terceira Era (v0.10); árvore de 30 tecnologias (Alquimia e Culinária de viagem na v0.13), especialização, estruturas (v0.11) |
| 13 Vitória | ✅ (v0.11) | tempo, conquista, dominação, econômica e tecnológica; 10 categorias com perfis de peso; feitos; placar com abas |
| 14 Arte | ✅ (v0.15) | mapa, brasões, moldura, ícones das estruturas (v0.13); insígnia do reino nos 4 povos, sprites dos itens do mod, oficina de cada povo, animações nas telas do mod (v0.15); móveis do DF e cores das roupas seguem o DF (L-19) |
| 15 Requisitos técnicos | ✅ documentado | 20 limitações (L-19: camadas sem condição por civilização, DF sem animação fora do combate; L-20: o DF usa o primeiro conjunto de camadas) |
| 16 Testes | 🟡 | 132 testes automáticos (layout de todas as telas em 5 grades × PT/EN, fumaça, simulações de 10 anos, partida offline acelerada) + jogador falso + `verificar_idiomas.py` + `auditar_dfint.py` + simulador de balanceamento (v0.17) |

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

## v0.8 — progresso
- [x] Entidades RAW por reino (`TM_EREBOR/GONDOR/LOTHLORIEN/MORDOR`), geradas dos RAWs do DF: base de fortaleza
      anã + raça, cultura, biomas e cultivo do povo; sem agressão nativa (cerco, roubo); uma civilização por reino
- [x] Mundo procedural com o terreno dos reinos garantido (mínimos de montanha, floresta, planície e terra maligna
      no gerador); descarta e gera outro (até 3) se faltar a civilização de algum reino (MUN-02)
- [x] Locais escolhidos **juntos** para os 4 reinos (melhor soma de afinidades, distância mínima, Erebor ao lado
      da montanha); mesmo resultado em todos os computadores (MUN-03)
- [x] Condutor de telas (título → mundo → fortaleza → civilização → local → avisos → "Jogar agora") por baixo de
      uma tela de progresso, com plano B na mensagem de erro (MUN-05)
- [x] Expedição do reino: complemento por reino, essenciais que faltam (bebida, sementes, picareta) e limite de
      linha; aplicada uma vez por fortaleza (MUN-04)
- [x] Ficha do reino: raça, cultura, vantagens, desvantagens, tecnologias, unidades, estruturas, bioma (RAC-01)
- [x] Quadrado do DF ↔ região do mapa estratégico, guardado no save e mostrado no painel (MUN-06)
- [x] Sala: "Ir para a fortaleza", início da partida leva à fortaleza, "Gerar mundo" (host LAN) (MUN-01)
- [x] Mundo baixado depois que o DF abriu é achado sem reiniciar (L-01)
- [x] Roteiro (2026-11-27), sem salvar nenhuma fortaleza:
  1. `terra-media/inicio lothlorien`: mundo 65x65 com os 4 reinos, 7 elfos, retângulo exato, complemento.
  2. Offline pela sala (Erebor): 7 anões na borda da montanha, região "erebor", ~30 s.
  3. Rede local: host "Gerar mundo" → jogador falso (Mordor) baixa → Iniciar → host em Gondor (7 humanos).
  4. Mundo copiado para uma pasta nova com o DF aberto: a lista é remontada e a fortaleza de Gondor abre.
  5. `terra-media/inicio mordor`: 7 goblins TM_MORDOR com o equipamento do reino.
- [x] Correções do roteiro: rejeição BAD_FARMER (cultivo vinha da base anã); preset detalhado sobrescrevia os
      parâmetros; Erebor faltava (poucas civilizações no mundo); a tela de progresso travava a exportação do
      mundo; elfos sem bebida/sementes; o "pronto" do gerador sobrava da geração anterior e o clique de volta ao
      menu podia se perder.

## v0.9 — progresso
- [x] `guerra.lua` (puro, determinístico): força por soldado (habilidade, arma, armadura, ferimento), defesa da
      região (guarnição, civis na capital, terreno, fortificação), rota com passagem (GUE-14, DIP-08), marcha
      diária com estação, fome e eventos de jornada (GUE-03/04, ECO-10), batalha em rodadas com postura e recuo
      (GUE-05/06), saque pela capacidade (ECO-09), conquista, devastação, capital tomada elimina o reino (GUE-09/13),
      volta com sobreviventes e saque (GUE-11), revoltas e aliados que abandonam quem tem má fama (DIP-10)
- [x] Partida/sala: exércitos de humanos e da IA pela mesma API (`formar_exercito`), baixas reais (IA no modelo,
      humano no censo e no DF), relatórios, batedores avisam o defensor, renda só de regiões produtivas,
      conquista total encerra a partida (VIT-02)
- [x] Cliente e DF: soldados saem do mapa por descarga e voltam (D-26); mortos voltam como cadáveres; suprimentos
      saem da fortaleza; guarnição mínima de um adulto (D-27); o que estava fora volta se o jogador sai da sala
- [x] Telas: exército (ordens, estimativa dos batedores, quem marcha, exércitos em campo), relatórios, exércitos no
      mapa, botão no painel
- [x] IA: ataca quando a vantagem compensa, mobiliza em guerra, chama aliados, faz ultimato a vizinho muito mais
      fraco e avalia tratados pela razão de forças
- [x] Tratados de guerra (D-28): ultimato com prazo (DIP-05), tributo, vassalagem e cessão (DIP-06), chamado de
      aliados (DIP-07); tela `terra-media/tratados` aberta pela diplomacia
- [x] Testes: 85 automáticos (marcha, batalha, conquista, fome, saque, sala humano×IA, IA ataca, conquista total
      + save, tratados de guerra puros, IA nos tratados, ultimato/prazo/cessão/tributo na sala)
- [x] Roteiro no DF (2026-11-27, offline Gondor × Mordor, mundo novo, sem salvar nenhuma fortaleza): guerra
      declarada → tela do exército → 6 de 7 marcham (o 7º é barrado pela guarnição mínima) → 14 dias de marcha
      com eventos → batalha em Gorgoroth (capital, 7 defensores) perdida, recuo a 50% → volta com 1 sobrevivente;
      os 5 mortos aparecem como cadáveres na fortaleza; relatório completo; tela de tratados aberta em guerra.
- [x] Correções do roteiro: mandar **todos** os cidadãos encerrava a fortaleza (L-14 → guarnição mínima, D-27);
      volta sem ninguém no mapa não achava onde pôr os soldados (ponto de saída guardado); a bebida em barril não
      saía como suprimento (o DF marca o conteúdo como `in_inventory`) e o exército marchava com sede; a tela de
      tratados pedia layout antes de existir (pego pelo teste de fumaça).

## v0.10 — progresso
- [x] `racas.lua`: 5 necessidades com peso por povo → felicidade, moral, produtividade; mesmo cálculo para humano
      (censo com camas e árvores derrubadas) e IA (modelo com moradia e cortes) (RAC-07, D-29)
- [x] Regras próprias com efeito medido: anões (bebida essencial, amor ao ouro, rancor), elfos (desmatamento,
      beleza, vida longa, talans), homens (adaptáveis, comércio, expansão), orcs (hierarquia, sede de conquista,
      força e armas) (RAC-03..06)
- [x] Efeitos: produtividade na produção da IA e na renda de território; moral na batalha; no DF, estresse diário
      e pensamento triste dos elfos a cada árvore derrubada (`eventful`) (ECO-07)
- [x] `eventos.lua`: 9 eventos aleatórios com o mesmo efeito na IA (modelo) e no humano (DF: itens, síndrome
      `TM_PESTE`, mortes, migrantes, perdas, pensamentos) (PRO-06, PRO-07, D-30)
- [x] 7 eventos da Terceira Era em momentos fixos da partida (PRO-08); regras "Eventos aleatórios" e "Eventos da
      Terceira Era" na Nova partida e no lobby
- [x] Tela Povo (`terra-media/povo`, botão no painel): necessidades, regras da raça, efeitos, acontecimentos
- [x] Testes: 97 automáticos
- [x] Roteiro no DF (2026-11-27, `terra-media/inicio lothlorien`, mundo novo apagado depois, nada salvo):
  1. Árvore marcada e derrubada pelos elfos: `eventful` disparou, pensamento `ArtDefacement`, estresse +6000 por elfo.
  2. Pelo handler do cliente: veio de mithril (21 itens), febre negra em 3 elfos, espada obra-prima de prata,
     inundação (comida destruída), disputa (estresse), onda de migrantes agendada; avisos em PT no DF.
  3. Sala offline (1 ano, eventos frequentes): dia 20 "A Sombra em Dol Guldur" para todos e efeito em Lothlórien
     aplicado no DF; dia 56 wargs atacam Gondor (IA) e Mordor forja uma arma lendária; tela Povo em PT e EN.
- [x] Correções do roteiro: invasões exterminavam um reino recém-criado (bando do tamanho da defesa, baixas até
      25%, 2 meses sem eventos); textos longos cortados na tela Povo; tokens de pensamento inexistentes no DF 53.

## v0.11 — progresso
- [x] `tecnologias.lua`: 28 tecnologias (12 comuns + 4 por povo, legado = vitória tecnológica), requisitos
      (tecnologias, estruturas, especialistas, adultos), custo em itens, efeitos, receitas e treino (PRO-01..03, PRO-05)
- [x] Especialização econômica/militar/cultural/científica (PRO-04, D-31); 9 estruturas (humano: prédios do DF no
      censo; IA: obras do modelo) (D-32)
- [x] DF: receitas da entidade bloqueadas/liberadas pela árvore (P-04), reaplicadas a cada carga e ao sair da sala;
      treino de habilidade; pagamento com itens da fortaleza por categoria; contagem de prédios e artefatos
- [x] IA: personalidade por povo e situação, objetivo do mês, obras, pesquisa, especialização, percepção de exércitos
      inimigos (convoca, chama de volta), reforço de aliados, recuo, colonização, ambição de conquista
      (IA-04..10, RAC-08, D-34)
- [x] Guerra: objetivo "defender" (guarnição de 2 meses, luta junto e divide as baixas), chamar de volta (GUE-12, D-33)
- [x] Vitória: dominação, econômica e tecnológica, cada condição ligável; 10 categorias com perfis de peso;
      estatísticas e 11 feitos; placar com abas (VIT-03..06, D-35)
- [x] Telas: Tecnologias (botão no painel), Colonizar no mapa, defender/chamar de volta no Exército, regras novas
      na Nova partida (tecnologias, pesos, condições), placar com 5 abas
- [x] Testes: 106 automáticos (com fortaleza)
- [x] Roteiro no DF (2026-11-27, `terra-media/inicio erebor region3` → civ de Gondor, mundo de teste, nada salvo):
  1. Receitas: 126 permitidas; com tudo bloqueado 95 (sem aço, ligas, papel); com metalurgia avançada 99 (aço
     volta); restaurado 126.
  2. Treino: mineiro com MINING 5 → 6. Pagamento: 3 de carne e 2 de bebida retirados por categoria; madeira e
     pedra recusadas (a fortaleza recém-chegada não tem) sem tirar nada.
  3. Contagem: `world.event.constructions` existe no DF 53; prédios por tipo.
  4. Sala offline na própria fortaleza (Gondor, 33 dias de partida): receitas bloqueadas na hora (95), pesquisa de
     Festivais pelo `multiplayer.pesquisar` (bebida e comida saíram da fortaleza, 84 dias); placar com as 4 abas,
     decisões da IA (constrói, pesquisa, estrutura pronta, objetivo); ao sair da sala as 126 receitas voltam.
  5. Telas em PT e EN: Tecnologias, Nova partida (tecnologias, pesos, condições), mapa (Colonizar), Exército.
- [x] Correções do roteiro: título "Estruturas do reino" desenhado no topo da tela; linha de pesos cortada com 10
      categorias (agora quebra em 2 linhas); acentos virando "?" no placar (texto convertido duas vezes); botões
      "Chamar de volta" e "Fechar" sobrepostos no Exército.

## v0.12 — progresso
- [x] P-02 refeita: `dfhack.units.create` + flags de invasor e de criatura agitada + destino de caminho (pesquisa.md)
- [x] `batalha_df.lua` (montar, avaliar, validar), `tropas.lua` (RAC-10), fase `batalha_df` na guerra com plano B,
      cerco no DF e luta prévia dos reforços; `partida.resultado_batalha_df`; ação `resultado_batalha` na sala
- [x] DF: criar, armar, guiar, medir e retirar invasores; kit e habilidade reais dos soldados que marcham; mortos
      no DF voltam sem equipamento; destruição de oficinas
- [x] Telas: regra na Nova partida, batalha em curso no painel, tropas e relatório no Exército
- [x] Testes: 111 automáticos (com fortaleza)
- [x] Roteiro no DF (2026-11-27, `terra-media/inicio gondor region3`, nada salvo): sala offline com Gondor; Mordor
      (IA, com Forja Negra) declara guerra e manda 6 soldados contra Minas Tirith; 14 dias de marcha; a invasão
      aparece no mapa ("6 agitated animals", alerta do DF) como 5 "Orc de Mordor" e 1 "Uruk-hai" com cimitarras e
      armadura; matam 6 dos 7 cidadãos (a fortaleza recém-chegada não tem militares) → "defesa quebrada"; o
      resultado volta à sala, Mordor saqueia 28 itens de verdade, relatório da defesa "no DF", invasores saem do
      mapa e o exército volta. Correção do roteiro: linha da tropa bloqueada cortada no Exército.
- Cuidado: durante o roteiro o DF gravou o autosave no slot `autosave 1` (restaurado do backup feito antes).

## v0.13 — progresso
- [x] RAWs: mithril nativo (minério profundo), ferro negro, prata fina; 6 equipamentos por povo + lembas; athelas
      (miruvor, bálsamo); 4 reações; entidades com os itens e reações do próprio povo
- [x] `itens.lua`: força do kit pelo material e equipamento (entra na força do soldado), receitas, renda regional,
      artefatos (efeitos, corrupção do Anel, visão do Palantír, Glamdring contra Mordor, fragmentos de Narsil →
      Andúril com Metalurgia avançada), nomes traduzidos (LOC-09)
- [x] `estruturas.lua`: 7 históricas + tesouro escondido + 9 procedurais por partida; exploração, domínio,
      reconstrução, saqueadores, reocupação; ícones no mapa (ART-05)
- [x] Partida/sala: expedição = exército com objetivo `expedicao` (soldados de verdade saem e voltam com o saque e
      o artefato); ação `reconstruir`; artefato muda de dono no saque da capital e na eliminação; IA explora e
      reconstrói (uma decisão por mês); pontuação (estruturas, artefatos) e feito "Explorador"
- [x] Telas: Mapa (estrutura da região, Expedição, Reconstruir, recursos raros), Exército (alvo = estrutura,
      guardiões), **Tesouros** (nova); tecnologias Alquimia e Culinária de viagem
- [x] Testes: 113 automáticos (com fortaleza)
- [x] Roteiro no DF (2026-11-28, `terra-media/inicio lothlorien`, mundo novo region4 apagado depois, nada salvo):
      errorlog sem erro dos RAWs do mod; matérias, planta, 4 reações e 7 itens carregados; Lothlórien com as
      suas 3 reações, bloqueadas pela árvore ao iniciar a partida (129 → 95 reações); artefatos criados como
      obra-prima e fora do comércio; Frasco de Galadriel chega por evento e some quando Mordor o toma; mapa com
      os ícones e o painel de Amon Sûl; tela Tesouros. **Correções do roteiro:** o mapa e o Exército liam a
      partida no lugar errado (`estado().partida` em vez de `estado().sala.partida`) — exércitos em marcha também
      não apareciam no mapa desde a v0.9; a sala não validava a estrutura da expedição humana; a notícia da vitória
      da expedição não chegava; artefatos apareciam como mercadoria; textos longos cortados no mapa e no Tesouros.

## v0.14 — progresso
- [x] INT-06 inventário: `docs/inventario/` (21 problemas, prints antes/depois) e auditoria automática do dicionário
      (`ferramentas/auditar_dfint.py`: sem tradução, espaços, pontuação, marcas de cor, maiúsculas, largura)
- [x] INT-07 dicionário complementar: `mod/dfint/complemento_pt.csv` (data, barra do topo, cabeçalhos, nobres,
      mundo, diálogos, 31 nomes de itens do mod) + regras automáticas (espaços, marcas de cor, dois-pontos);
      `dfint.lua` (puro) + tela/comando **Tradução do DF** (título e sala): instalar/remover com cópia e registro
      por entrada, ligar/desligar a tradução do dfint (D-42, D-44)
- [x] INT-02/INT-08: `layout.lua` + `terra-media/verificar-telas`: 180 combinações (telas, itens de lista, abas,
      objetivos do exército, relatórios, carga, overlays × 5 grades × PT/EN), também sem modo gráfico; vira teste
- [x] Correções das telas do mod achadas pelo verificador: regras da Sala cortadas (quebram a linha), rótulo
      "Ataque à fortaleza de um jogador" cortado (Nova partida), resumo e lista de soldados cortados (Exército),
      botão de idioma empurrado por cima de Exército/Placar (Painel: 72 colunas para 89; janela 94), área
      clicável do "Ramo" (80 colunas) por cima de Especializar/Fechar (Tecnologias); barra de atalhos com o buraco
      da Diplomacia no meio; legenda das letras do mapa sem gráficos; RAW da peste com nome em PT
- [x] Testes: 121 automáticos (117 sem fortaleza)
- [x] Roteiro no DF (2026-11-28; mundos de teste apagados; nada salvo; prefs e dicionário do jogador restaurados —
      o dicionário volta idêntico byte a byte depois de instalar/remover):
  1. 2560×1080 tela cheia, gráficos (grade 256×67): inventário das telas do DF em PT; telas do mod conferidas.
  2. 1366×768 janela, **ASCII** (grade 170×64): início direto completo (o condutor funcionou nessa resolução),
     "Início de Primavera" e "Arena de objetos" com o dicionário; painel, mapa, exército, tecnologias sem cortes.
  3. 1920×1080 janela, gráficos (grade 192×67): fortaleza aberta no mundo da partida depois de reiniciar o DF;
     nobres "VAGO/NOVO/Xerife", mundo "Centralizar/Notícias/Desaparecidos", estoques "Armas/Bebidas".
  4. 2560×1080 de novo, mundo gerado com o dicionário instalado: barra do topo "Alim. Bebida Grãos Carne" em
     colunas, cargos do RAW traduzidos ("Comandante militar", "Martelador", "Gerente", "Corretor").
- [x] Correções do roteiro: depois de reiniciar o DF, "Ir para a fortaleza" offline esquecia o mundo da partida,
      gerava outro e a sala o recusava ("desconectado") — a pasta agora fica na config salva; o dfint tem chaves
      repetidas ("fat", "cat"...) e remover trocava os valores entre elas — registro com a ocorrência; espaço do
      fim/começo nas colunas do topo não separa nada (largura = rótulo em inglês + 2) — rótulos curtos.

## v0.15 — progresso
- [x] Pesquisa no DF: camadas por criatura (`CREATURE_GRAPHICS`), condições disponíveis (sem condição por civilização),
      oficinas com gráfico próprio (`WORKSHOP_CUSTOM`), itens com rampa-chave recolorida pelo material; o DF junta os
      conjuntos de camadas de vários mods e usa o primeiro (L-20)
- [x] `ferramentas/gerar_graficos.py` → `mod/graphics/` (D-45): camadas dos 4 povos lidas do DF do jogador, sem copiar
      sprites; `df_adaptador.priorizar_graficos()` ao carregar o mapa
- [x] ART-02 insígnia (D-46): cinto nas cores do brasão + emblema no peito; sobreveste negra com a Árvore Branca na
      couraça de Gondor. Uniformes por profissão descartados (o DF não usa essa paleta nos colonos)
- [x] ART-04: sprites dos 7 itens do mod (comum e artefato, metal recolorido pelo material) e os itens vestidos /
      empunhados no boneco (antes ficavam invisíveis)
- [x] ART-03 (D-47): oficina de cada povo, 3 estágios + símbolos sem gráficos, só para o reino, faz as receitas do
      povo, conta como oficina nas tecnologias; nome em PT no dicionário complementar
- [x] ART-06 (D-48): estandarte tremulando, brilho dos brasões, flâmula do exército e ponto aceso na rota (mapa);
      `animacao.lua` puro; legenda do mapa com a flâmula
- [x] Testes: 125 (animação, quadros/marcadores, gráficos/itens/oficinas nos arquivos do mod, gráficos do mod na frente)
- [x] Roteiro no DF (2026-11-28; mundos de teste apagados; nada salvo; `init.txt` e saves automáticos conferidos):
  1. Erebor, gráficos: itens do mod no chão com sprite próprio (ferro); conjuntos do DF na frente → sem insígnia;
     reordenados → insígnia aparece; espada élfica e machado anão empunhados, couraça e elmo de Rohan vestidos.
  2. Gondor, gráficos: cinto negro, fivela de prata e a Árvore no peito; oficina de Gondor construída (gráfico,
     receitas de prata fina e bálsamo ligadas, conta como oficina); tropas criadas de Erebor, Lórien e Mordor:
     elfos com cinto verde e folha, orcs com o Olho, arco élfico e cimitarra orc na mão; painel com o brasão.
  3. Erebor de novo (gráficos finais): cinto vermelho e fivela de ouro visíveis em todos os anões, inclusive os
     barbudos; Salão-forja de Erebor; Guarda da Cidadela com a sobreveste; flâmulas no mapa alternando; 125 testes.
  4. Mordor em ASCII: Fosso de guerra orc com os símbolos `^☼^ /O\ ^%^`; 125 testes.
- [x] Correções do roteiro: colchete literal no símbolo ASCII da oficina de Gondor quebrava o RAW (agora código 91/93,
      e o teste procura isso); emblema escondido pela barba dos anões (cinto); Árvore branca sumia na couraça clara
      (sobreveste negra); brilho do brasão fraco no escudo negro (mais forte).

## v0.16 — progresso
- [x] MP-04 código de convite (`convite.lua`, D-51): base 31 + conferência; campo único "Código ou endereço" na sala
      (aceita `TM-...`, `IP[:porta]`, `bore.pub:NNNNN`) e botão "Colar"
- [x] MP-05/06 alcance sem servidor pago (D-50): tela **Conexão** (Shift+C) com UPnP (`rede/abrir_porta.ps1`), túnel
      bore (`rede/tunel.ps1`) e porta à mão + "descobrir meu IP público"; o mod lê o resultado dos scripts e monta o
      convite; o IP local da LAN aparece na sala quando o script do roteador roda (L-13)
- [x] MP-09 / ECO-06 validação no servidor (`validacao.lua`, D-49): modo `internet` estrito (estoque declarado antes de
      cada ação com itens, pagamentos contra o censo, tropas contra população e equipamento, artefatos fora, ações
      numeradas), limite de mensagens por conexão; carga recusada volta à fortaleza
- [x] MP-07 migração de host (D-52): cópia da sala a cada 20 s (tokens em MD5, sem log da IA), "Assumir a sala"
      depois de 60 s sem host, geração da sala, sala antiga recusa quem já está na nova, antigo host entra no código
      novo como jogador
- [x] Correção achada no roteiro: o resumo de mercadorias não somava o tamanho das pilhas (carga honesta com pilha
      seria recusada no modo estrito) — agora leva `pilhas`
- [x] Verificador de layout: novo problema `texto_sobreposto` (texto quebrado que cresce por cima do vizinho) — achou
      e a versão corrigiu as regras da sala (cobriam o painel de baixo, desde a v0.11) e duas caixas da Conexão
- [x] Testes: 4 novos (convite; validação; sala pela internet com ações repetidas, carga, pagamento, exército e
      mensagens demais; migração de host) — 129 com fortaleza carregada; `verificar-telas` 190 combinações sem problema
- [x] Roteiro de rede (2026-11-28; WSL ↔ Windows, conexões TCP de verdade pelo endereço do host):
  1. Sala pela internet no DF, convite `TM-RK3D-MQAP-HCQ` (porta à mão); jogador falso entra **pelo código**,
     escolhe Gondor, partida começa; cópia da sala chega (6,3 KB, sem tokens); caravana sem estoque declarado é
     recusada (`sem_estoque`).
  2. Host "cai" (servidor fechado); o DF assume a sala a partir da cópia na porta 27017 (geração 1, código novo
     `TM-RK3D-MQAP-HEC`); o jogador falso entra no código novo com o próprio token e volta a Gondor, com a numeração
     das ações preservada (ação 1 repetida recusada, ação 2 aceita); alguém de fora é recusado.
  3. "Descobrir meu IP público" responde em ~1 s pelo luasocket (nome resolvido, HTTP simples).
  4. Fortaleza de Erebor (mundo de teste, nada salvo; saves automáticos conferidos): sala pela internet aberta de
     dentro da fortaleza; caravana real para o jogador falso com uma pilha de 10 (coque) e 2 picaretas — estoque
     declarado e carga aceitos e descontados; pesquisa "culinária de viagem" paga com itens e conferida com o censo.
- [ ] Partida entre 2 PCs em redes diferentes (precisa de um segundo PC/jogador); UPnP de verdade no roteador e túnel
      bore de verdade (abrem a porta do PC para a internet — só com autorização do autor)

## v0.17 — progresso
- [x] Simulador de balanceamento: `balanco.lua` (puro) + `ferramentas/balanceamento.sh` (Lua 5.3 fora do DF; ~1,5 s por
      partida de 10 anos) + `terra-media/balanceamento` (no DF); relatório com vitórias, motivos do fim, pontos por
      categoria e trajetória ano a ano de uma partida
- [x] Paridade: goblins não comem nem bebem também no modelo da IA, nas necessidades e no abastecimento (a IA de
      Mordor passava fome, não recebia migrantes e ficava com metade da população); painel mostra "não precisa"
- [x] D-53 Fronteiras: limite de regiões por povo + tecnologias, penalidade por região a mais, revoltas no império
      sobre-estendido, IA coloniza dentro do limite; regra visível na tela Povo
- [x] D-54 ritmo das tecnologias (dias × 4, legado de 168 dias sem desconto e depois da árvore inteira, tecnologias
      do povo com a mesma duração)
- [x] D-55 reação a quem vai vencer (dominação, riqueza, legado anunciado); dominação por 3 meses
- [x] D-56 pontuação por capacidade (estoque útil nos índices; colonizar não conta como conquista); orcs "sob o
      chicote"; Lórien começa com o Vale do Anduin; ajustes de Gondor, Cantaria, Lórien e da IA
- [x] Testes: 3 novos (regras do balanceamento; IA, coalizão e revoltas; partidas só com IAs equilibradas) e 3
      ajustados — 132 no DF (fortaleza de Mordor, mundo de teste, nada salvo; saves automáticos conferidos);
      `verificar-telas` 190 combinações sem problema
- [x] Resultado (40 partidas por cenário, só IAs, % de vitórias E/G/L/M):

      | cenário | Erebor | Gondor | Lórien | Mordor | fim |
      |---|---|---|---|---|---|
      | 5 anos, pacífico | 18 | 48 | 21 | 14 | tempo |
      | 5 anos, normal | 12 | 32 | 18 | 38 | tempo |
      | 5 anos, agressivo | 12 | 35 | 38 | 15 | tempo (1 dominação) |
      | 10 anos, normal | 22 | 45 | 30 | 2 | tecnologia (~5 anos) |

      Antes da v0.17 (20 partidas, 10 anos, normal): Gondor 90%, Lórien 10%, Erebor e Mordor 0%; fim por dominação
      em 85% das partidas (Gondor colonizava 13 regiões sem lutar)
- [ ] Partida real entre 2 PCs em redes diferentes (pendente desde a v0.16; precisa de um segundo jogador)

## v1.0 — progresso
- [x] Versão 1.0.0 (`info.txt` com autor e descrição, `VERSAO_MOD` do protocolo); "(v0.10)" tirado de um texto
      exibido
- [x] Licença MIT (D-57)
- [x] `ferramentas/empacotar.sh` → `dist/terra-media.zip` (7,8 MB, 96 arquivos, gráficos incluídos)
- [x] README em PT e EN
- [x] Site (`site/` + `ferramentas/gerar_site.py`, 10 páginas PT/EN, links conferidos pelo gerador; claro/escuro;
      sem rolagem lateral a 390 px) e workflow `.github/workflows/site.yml`
- [x] Notas da versão (`docs/lancamento-v1.0.md`)
- [ ] Publicar: push, tag `v1.0.0`, Release com o zip, ligar o GitHub Pages (precisa do autor)

## Problemas conhecidos
- Balanceamento (v0.17): no modo agressivo Gondor é favorito e Mordor vira alvo de todos (perde a capital em ~5–8%
  das partidas só com IAs); em partidas de 10 anos a vitória tecnológica chega por volta do 5º ano e Mordor quase
  nunca a alcança primeiro. As médias de pontos ficam a ~5 pontos umas das outras, então pequenas diferenças viram
  % de vitórias grandes; humanos jogam no DF de verdade, e o simulador mede só IA × IA.
- Internet: a sala confere por coerência com o que cada cliente declara (L-21); o código novo depois de uma migração
  vai pelos jogadores (L-22); tráfego sem criptografia (L-23).
- Insígnia é por povo: anões de outras civilizações do mundo também usam a de Erebor (L-19). Escudos grandes e
  barbas cobrem parte do emblema no peito; o cinto continua visível.
- Retratos (tela da unidade) seguem os do DF, sem insígnia.
- A onda de migrantes forçada pode trazer ninguém (o DF decide) — L-15.
- (resolvido na v0.17) Mordor (IA) ficava pequeno: o modelo cobrava comida e bebida de quem não come.
- Reações do mod (lembas, bálsamo) foram validadas no carregamento, mas não fabricadas numa oficina no roteiro.
- Gemas não têm qualidade no DF: Silmaril e Palantír chegam como gema lapidada sem "obra-prima".
- O local de cada reino segue o terreno, não a geografia da Terra-média (Mordor pode cair no "Harad" do mapa
  estratégico) — MUN-09, pós-1.0.
- O host de rede local precisa descobrir o próprio IP com `ipconfig` (L-13).
- Pesos da pontuação: na tela só os perfis prontos; o perfil "personalizado" vem só de regras salvas — v0.17.
- A IA só começa guerras depois que cresce (reinos começam com ~7 anões e passam o 1º ano crescendo); numa
  simulação de 10 anos com IA agressiva as primeiras batalhas vêm no 2º ano — balanceamento na v0.17.
- `terra-media/inicio <reino> <pasta>` num mundo sem a civilização do reino usa outra civ (avisa na tela).

- Telas do DF: abas das telas de informações em inglês e plurais por sufixo ("Armadilha para Animaiss") não
  passam pelo dfint (L-17); nomes do RAW só saem traduzidos em mundos gerados com o dicionário instalado (L-18).
- O dicionário complementar só tem PT; textos do DFHack (overlays dele) ficam em inglês.
- Início direto conferido em 2560×1080, 1920×1080 e 1366×768; outras resoluções/escalas não.

## Decisões pendentes do autor
Nenhuma. Respondidas em 2026-11-27: online no PC do host ou serviço gratuito (D-20), arte procedural (D-21), 4 reinos na 1.0 (D-22).
