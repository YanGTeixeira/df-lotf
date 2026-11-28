# Desenvolvimento

## Estrutura do mod (`mod/`)
```
info.txt                                   metadados do mod (ID terra_media)
dfint/complemento_pt.csv                   dicionário complementar do dfint (UTF-8; ver docs/inventario)
rede/abrir_porta.ps1, rede/tunel.ps1       scripts do Windows que o host roda (UPnP, túnel bore); o mod os copia para
                                           dfhack-config/mods/terra_media/ e lê upnp.json / tunel.json (v0.16)
arte/                                      PNGs gerados por ferramentas/gerar_arte.py (não edite à mão)
graphics/                                  GERADO por ferramentas/gerar_graficos.py (v0.15): camadas dos povos com a
                                           insígnia, sprites dos itens e das oficinas, páginas e paletas
objects/                                   RAWs (entity_terra_media.txt é GERADO por ferramentas/gerar_entidades.py;
                                           building_terra_media.txt por ferramentas/gerar_graficos.py)
scripts_modinstalled/                      disponível sempre (tela de título e dentro do mundo)
  terra-media/sala.lua                     tela da sala + overlays: indicador (fortaleza), botão (título),
                                           sugestão de embarque (tela de escolha do local)
  terra-media/nova-partida.lua             tela "Nova partida": modo (sozinho / rede local) e regras; no lobby o
                                           host usa a mesma tela para alterar as regras
  terra-media/placar.lua                   placar com abas: classificação e motivo do fim, pontos por categoria,
                                           estatísticas e feitos, evolução mensal, decisões da IA (host)
  terra-media/inicio.lua                   início direto: tela de progresso + laço que executa o condutor
                                           (`terra-media/inicio <reino> [pasta]`, `gerar`, `parar`)
  terra-media/testes.lua                   testes automáticos (rodam dentro do DF)
  terra-media/verificar-telas.lua          layout das telas do mod nas grades das resoluções-alvo, PT/EN (v0.14)
  terra-media/traducao-df.lua              tela/comando "Tradução do DF": dicionário complementar do dfint (v0.14)
  terra-media/conexao.lua                  tela "Conexão" (v0.16): convite, UPnP/túnel/porta à mão, assumir a sala
  terra-media/balanceamento.lua            partidas só com IAs e resumo (ferramenta de desenvolvimento, v0.17)
  internal/terra-media/
    df_adaptador.lua                       ÚNICO arquivo que lê df.* (e arquivos) — tudo sai como tabela Lua simples
    censo.lua                              resumo da fortaleza (puro: população, recursos, índices)
    reinos.lua                             dados dos 4 reinos (balanceamento)
    estado.lua                             estado salvo no save (puro)
    texto.lua                              UTF-8 <-> fonte do DF (CP437 sem dfint, CP850 com dfint)
    idioma.lua                             localização: L(chave, params), M(chave, params) = mensagem como dado,
                                           ler(msg), idioma atual (preferencias.json), plural e chaves aninhadas
    idiomas/pt.lua, idiomas/en.lua         catálogos (PT é o padrão; mesmas chaves e parâmetros nos dois)
    protocolo.lua                          mensagens JSON (uma por linha) e constantes da sala
    convite.lua                            código de convite <-> endereço, campo "código ou endereço" (puro, v0.16)
    validacao.lua                          validação no servidor: itens, estoque declarado, pagamentos, tropas,
                                           ações numeradas, limite de mensagens (puro, v0.16)
    sala.lua                               lógica do servidor da sala (pura, testada)
    mundo.lua                              mundo compartilhado: manifesto, trechos, download (puro, testado)
    rede.lua                               TCP não bloqueante sobre plugins.luasocket (linhas + blocos binários)
    multiplayer.lua                        host/cliente, relógio, sincronia, reconexão, download do mundo
    mapa.lua                               mapa estratégico (puro): regiões, fronteiras, marcha, territórios
    embarque.lua                           escolha conjunta dos locais dos reinos no mundo do DF; quadrado do
                                           DF <-> região do mapa estratégico (puro)
    condutor.lua                           início direto: decide o próximo clique a partir da tela lida (puro)
    diplomacia.lua                         relações, tratados, reputação, propostas, acordos recorrentes,
                                           caravanas/eventos (puro)
    regras.lua                             regras da partida: modo, duração, IA, reinos, pesos (puro)
    simulacao.lua                          economia estratégica: modelo de reino (IA e humano), produção, consumo,
                                           migrantes, renda de território, catálogo de mercadorias da IA (puro)
    ia.lua                                 agente da IA: avalia propostas e decide o que propor, com motivo (puro)
    pontuacao.lua                          placar 0–100 por categoria, pesos e empates (puro)
    partida.lua                            camada estratégica da sala: relógio da partida, dia da IA, mês
                                           (placar, histórico, parcelas, renda), fim por tempo (puro)
    racas.lua                              regras de cada povo e necessidades -> felicidade, moral, produtividade
                                           (puro; mesmo cálculo para humano e IA)
    eventos.lua                            eventos aleatórios (9 tipos) e históricos da Terceira Era (puro)
    tecnologias.lua                        árvore de tecnologias, especialização, estruturas, bônus e receitas
                                           controladas (puro)
    tropas.lua                             tropas de cada reino (linha + elite por tecnologia), kit e habilidade
                                           no DF (puro, RAC-10)
    itens.lua                              materiais, equipamentos, receitas, renda regional, artefatos, nomes (v0.13)
    estruturas.lua                         estruturas do mapa: geração, expedição, domínio, reconstrução (v0.13)
    batalha_df.lua                         batalha dentro do DF: monta a invasão, avalia o andamento, valida o
                                           resultado (puro, GUE-07)
    layout.lua                             verificador de layout: texto cortado, fora da tela/do pai, deslocado,
                                           botões sobrepostos (v0.14)
    dfint.lua                              CSV do dfint, regras automáticas, instalar/remover com registro (puro)
    mapa_arte.lua                          GERADO: tamanhos do mapa, máscara de regiões por célula, nomes das artes
    animacao.lua                           quadro de cada animação das telas pelo tempo (puro, v0.15)
    balanco.lua                            partidas só com IAs com sementes diferentes, estatísticas e relatório
                                           (puro, v0.17; usado por ferramentas/balanceamento.sh e pelos testes)
    tema.lua                               visual: texturas, moldura, cores, Secao/Botao/Brasao/Estandarte/CartaoReino,
                                           diálogos (mensagem/confirmar/escolher)
scripts_modactive/                         só em mundos com o mod ativo
  terra-media.lua                          script de controle (liga no carregamento do mapa, ciclo diário)
  terra-media/painel.lua                   painel do reino + botões "Reino/Sala/Mapa" (overlay) no mapa
  terra-media/mapa.lua                     tela do mapa estratégico
  terra-media/diplomacia.lua               tela de diplomacia/comércio + composição de carga (caravana/troca)
  terra-media/povo.lua                     povo e eventos: necessidades, regras da raça, efeitos, acontecimentos
  terra-media/tecnologias.lua              árvore do reino, detalhes, pesquisar, especializar, estruturas
  terra-media/tesouros.lua                 artefatos e o que o povo sabe fazer (v0.13)
```

Regras:
- Telas novas usam `tema.Janela`, `tema.Secao`, `tema.Botao` (com `enabled`/`motivo` em vez de esconder ações) e
  os diálogos de `tema` (não os de `gui.dialogs`, exceto o campo de texto).
- Código e docs em português. **Nenhum texto visível escrito no código**: use `L('chave')` e acrescente a chave em
  `idiomas/pt.lua` e `idiomas/en.lua`. Strings exibidas na tela passam por `texto.t()` (os widgets do tema já fazem).
- O que viaja pela rede ou fica salvo (avisos, erros, notícias) é **mensagem** `M('chave', params)`, nunca texto
  pronto: cada jogador lê no próprio idioma com `ler(msg)`. Parâmetro `'@reino.erebor'` = outra chave.
- Dados com nome traduzível (reinos, regiões, terrenos) expõem o nome pelo catálogo (`r.nome`, `r.titulo` já vêm
  no idioma atual). Larguras de botão são calculadas pelo texto; posicione botões em sequência, não em colunas fixas.
- Antes de cada commit: `python3 ferramentas/verificar_idiomas.py` (catálogos iguais, chaves existentes, textos fixos).
- Só `df_adaptador.lua` toca em `df.*`. Lógica nova vai em módulos puros e ganha teste em `testes.lua`.
- Nunca comparar textos exibidos (o dfint traduz em memória) — use ids/tokens.
- RAW sempre em inglês (L-08); o nome em português vai para `mod/dfint/complemento_pt.csv`.
- Antes de fechar uma versão: `terra-media/verificar-telas` sem problemas (também roda em `terra-media/testes`).
- Arte: `python3 ferramentas/gerar_arte.py` (telas do mod) e `python3 ferramentas/gerar_graficos.py [--previa PASTA]`
  (gráficos do DF; lê a instalação do DF). Mudou itens/oficinas/reinos? Rode os dois e `gerar_entidades.py`.
  Gráficos em `graphics/` só valem em mundos novos (ou ao recarregar o mundo).

## Lançamento e site (v1.0)
- **Pacote:** `ferramentas/empacotar.sh` → `dist/terra-media.zip` (nome fixo: o site baixa de
  `releases/latest/download/terra-media.zip`). Confere a versão (`DISPLAYED_VERSION` do `info.txt` = `VERSAO_MOD` do
  `protocolo.lua`), as imagens de `mod/graphics/` (fora do git: rode `gerar_graficos.py` antes num PC novo) e os
  catálogos. Nova versão: suba os dois números, `NUMERIC_VERSION` do `info.txt`, rode o script, crie a tag e o
  Release com o zip.
- **Site:** conteúdo em `site/paginas/{pt,en}/<id>.html` (1ª linha `<!--meta {json}-->`), moldura em
  `site/modelo.html`, estilo em `site/estilo.css`. `python3 ferramentas/gerar_site.py` gera `dist/site/` e acusa
  links e âncoras quebrados. Marcadores: `{{versao}}`, `{{baixar}}`, `{{repo}}`. Página nova: acrescente em `PAGINAS`
  e `MENU` do gerador, nos dois idiomas. O push em `main` publica pelo workflow `site.yml`.
- Mudou um botão, tecla ou regra que o guia cita? Atualize as páginas PT e EN do site junto.

## Balanceamento (v0.17)
- `ferramentas/balanceamento.sh [partidas=40] [anos=10] [pacifica|normal|agressiva|todas] [todas|tempo] [perfil]`
  roda os módulos puros num **Lua 5.3 fora do DF** (`$LUA`, `lua5.3`, `lua` ou `~/.cache/terra-media/lua53`). Sem Lua
  instalado: baixe `lua-5.3.6.tar.gz` de lua.org, `make posix` e copie `src/lua` para `~/.cache/terra-media/lua53`.
- `ferramentas/balanceamento.sh trajetoria [semente] [anos] [agressividade]` mostra uma partida ano a ano.
- Números do balanceamento: `reinos.lua` (modificadores), `racas.lua` (povos, Fronteiras, produtividade),
  `ia.lua` (personalidades), `tecnologias.lua` (`FATOR_DIAS`, `LEGADO_MINIMO`, `DIAS_LEGADO`), `partida.lua`
  (vitórias), `censo.ESTOQUE_UTIL`. Compare com 40 partidas por cenário — 16 têm ruído de ±11 pontos percentuais.

## Ciclo de trabalho
1. Editar em `mod/`.
2. `./ferramentas/deploy.sh` — copia para `%APPDATA%/Bay 12 Games/Dwarf Fortress/mods/terra_media` e
   para `data/installed_mods/terra_media*` (cópia usada por mundos já criados; scripts recarregam na hora).
3. No jogo (ou pelo WSL com `./dfhack-run.exe` na pasta do DF):
   - `terra-media/testes` — roda os testes
   - `terra-media` — estado; `terra-media censo` — censo imediato
   - `terra-media/painel` — abre o painel; `terra-media/mapa` — abre o mapa estratégico
   - para fechar uma tela pelo WSL: `lua "local m=reqscript('terra-media/mapa'); if m.view then m.view:dismiss() end"`

Mudanças em RAWs (`objects/`) só valem em mundos novos. O DFHack só recalcula os caminhos de scripts dos mods
ao carregar um mundo: arquivo **novo** em `scripts_modinstalled` com o jogo aberto exige recarregar o mundo (ou
`dfhack.internal.addScriptPath(...)`). Depois de mudar `multiplayer.lua`, rode
`lua "reqscript('internal/terra-media/multiplayer').carregar()"` para o laço da sala passar a usar o código novo. O `deploy.sh` também chama `overlay.rescan()` se o DF
estiver aberto (senão botões/indicadores novos só aparecem ao recarregar o mundo).

## Partida offline e IA (v0.7)
- **Offline** usa a mesma sala, mas em memória (`rede.ServidorLocal`/`ConexaoLocal`): nenhuma porta é aberta.
  Criar pelo WSL: `lua "local rg=reqscript('internal/terra-media/regras'); reqscript('internal/terra-media/multiplayer').criar_sala(27016, 'Yan', rg.padrao('offline'))"`.
- A IA age pelos **mesmos handlers** de um jogador (`sala.acao_ia`, pseudojogador `ia:<reino>`). O relógio da
  partida é o do humano conectado mais lento; a contagem começa quando todos estão na fortaleza.
- Estado do servidor no host (para depurar): `package.loaded['terra-media/multiplayer-rt'].M.S` (`S.est` =
  partida: modelos da IA, censos, log, histórico, placar).
- Valores do catálogo da IA (`simulacao.VALOR`) foram calibrados com `dfhack.items.getValue` nos itens reais; o
  teste de fortaleza "catálogo da IA" avisa se o DF mudar os valores.
- O registro de eventos aplicados (no save da fortaleza) é zerado quando muda o id da partida (`S.est.id`): os ids
  de evento recomeçam a cada sala nova.

## Início direto (v0.8)
- `terra-media/inicio <reino>` gera um mundo novo e embarca; `terra-media/inicio <reino> <pasta>` usa um mundo que
  já existe; `terra-media/inicio gerar` só gera (usado pelo botão "Gerar mundo" da sala). Na sala, "Ir para a
  fortaleza" e o início da partida chamam o mesmo caminho (`multiplayer.ir_para_fortaleza`).
- Divisão: `condutor.lua` (puro) recebe a tela lida por `df_adaptador.ler_tela()` e devolve ações (`clicar`,
  `parametros`, `ativar_mod`, `retangulo`, `apagar_mundo`...); `inicio.lua` executa as ações a cada 40 quadros.
  A mesma ação repetida `LIMITE` vezes na mesma tela vira erro `inicio.erro.travou` (com plano B na mensagem).
- **Clique simulado**: `gps.mouse_x/y` e `precise_mouse_x/y` + `_MOUSE_L` no mesmo comando (o DF sobrescreve o
  mouse a cada quadro). Posições em `condutor.POS`, medidas em 256x67 células; o teclado é ignorado nas telas novas.
- **Parâmetros do mundo**: no modo detalhado o DF copia o preset **selecionado** para `world.worldgen.worldgen_parms`
  quando os RAWs carregam; por isso escrevemos os mínimos de terreno no preset 0 (em memória) e devolvemos o
  original assim que a geração começa (`restaurar_preset`). O modo simples sobrescreve tudo ao clicar "Criar".
- O estado do gerador (`worldgen_status.state == 10`) **sobra** da geração anterior: o condutor só aceita "pronto"
  depois de clicar em "Criar" e ver o gerador trabalhar.
- A lista de mundos do título só é montada quando a tela é criada: para achar um mundo baixado depois que o DF
  abriu, o condutor passa por "Criar novo mundo" e volta (sem reiniciar o DF).
- Se faltar civilização de algum reino, o mundo é descartado (guardado, apagado no título) e outro é gerado, até
  `MAX_MUNDOS`. `apagar_mundo_gerado` só apaga pasta direta de `save/` com `world.dat` e **sem** `world.sav`.
- A tela de progresso só fica por cima das telas que o condutor usa: as telas `NO_LOGIC` do DF (ex.:
  `export_region`) param de rodar se houver um ZScreen por cima.
- Entidades: `python3 ferramentas/gerar_entidades.py` lê os RAWs do DF instalado e regenera
  `mod/objects/entity_terra_media.txt` (base de fortaleza da entidade anã + raça/cultura/cultivo de cada povo).
- Testar sem salvar: matar o DF (`Stop-Process -Name 'Dwarf Fortress' -Force`) e apagar a pasta `regionN` criada
  no teste (confira a data antes). Nunca use `load-save` (não validado no DF 53).

## Povos e eventos (v0.10)
- O bem-estar de cada reino é recalculado todo dia estratégico (`partida.atualizar_bem`) e vai no snapshot
  (`partida.bem`, `efeitos`, `acontecimentos`). Sem sala, a tela Povo calcula só com o censo local.
- No DF, o script de controle aplica o estresse diário do bem-estar (`racas.estresse_diario`) e ouve o fim de
  trabalhos `FellTree` pelo `eventful` (cada árvore: pensamento `ArtDefacement` + estresse nos elfos; a conta dos
  últimos 28 dias vai no censo como `arvores`; as camas prontas vão como `camas`).
- Eventos do humano chegam como evento da sala `acontecimento` e são aplicados por
  `multiplayer.EVENTO_GUERRA.acontecimento` (itens, `perder_itens`, `matar_defensores`, `adoecer`,
  `chamar_migrantes`, `afetar_humor`). Para testar um efeito na fortaleza sem sala, chame esse handler com um
  evento montado à mão (ver `eventos.gerar`).
- A doença usa a síndrome da pedra `TM_PESTE` (classe `TM_DOENCA`, RAW): só existe em mundos gerados a partir da
  v0.10; em mundos antigos vira cansaço + estresse.
- A tela de chegada do DF ("Você chegou...") segura o tempo até o jogador clicar "Okay" — lembre disso ao testar
  com o jogo despausado pelo WSL. `df.global.enabler.fps = 1000` acelera o jogo nos testes.

## Tecnologias, IA e vitória (v0.11)
- A pesquisa do humano: a tela Tecnologias retira o custo da fortaleza (`df_adaptador.retirar_por_categoria`, itens
  marcados com `cat_pagamento`) e manda `pesquisar`; se a sala recusar, os itens voltam como `devolucao`. Colonizar
  (mapa) funciona igual. A IA paga com `simulacao.itens_do_custo` dentro de `partida.agir`.
- Ao concluir, o humano recebe o evento `tecnologia`: `multiplayer.sincronizar_receitas` reaplica a lista de reações
  da entidade (`df_adaptador.definir_receitas`; a lista original fica em `package.loaded['terra-media/receitas-base']`)
  e `df_adaptador.treinar` sobe a habilidade. As receitas são reaplicadas a cada carga e restauradas ao sair da sala.
- Para testar dentro de uma fortaleza já carregada: `criar_sala(27016, 'Host', regras.padrao('offline'))`,
  `escolher_reino('<reino da civ>')`, `iniciar_partida()` (no `multiplayer`), clique "Okay" na chegada e despause.
  O tempo do DF anda ~2,5 dias por minuto mesmo com `fps = 1000`.
- Balanceamento: `tecnologias.FATOR_DIAS` e `LEGADO_MINIMO`; `ia.FOLGA_AMBICAO` e `DESCONTO_AMBICAO`; limites das
  vitórias no topo de `partida.lua`. O teste "10 anos com tecnologias" imprime quando cada coisa acontece.

## Batalha dentro do DF (v0.12)
- Fluxo: exército chega à capital de um humano conectado → fase `batalha_df` (guerra.lua) → evento `invasao` →
  `multiplayer.EVENTO_GUERRA.invasao` cria os invasores (`df_adaptador.criar_invasores`) e guarda o estado no save
  (`terra-media/invasoes`) → `invasao_passo` a cada meio dia guia os invasores e mede (`batalha_df.avaliar`) →
  ação `resultado_batalha` (reenviada até `resultado_ok`) → `partida.resultado_batalha_df` aplica as baixas do
  atacante e segue o objetivo. Sem resultado em `batalha_df.espera_max` dias: `guerra.plano_b`.
- Receita do invasor e o que não funciona: `pesquisa.md` (P-02). Sem `agitated_wilderness_creature` não há combate.
- Testar no jogo: criar a sala offline com Gondor (ver v0.11), declarar guerra pela IA
  (`diplo.declarar_guerra(S.diplo, 'mordor', 'gondor')`) e mandar um exército com
  `sala.acao_ia(S, 'mordor', 'formar_exercito', {alvo = 'gondor', destino = mapa.capital('gondor'), ...}, 0, {})`.
  Os pop-ups do DF (chegada, caravana) seguram o tempo: apague `df.global.world.status.popups` e despause.

## Conteúdo e estruturas do mapa (v0.13)
- RAWs novos só valem em **mundo novo** (`terra-media/inicio <reino>`); confira o `errorlog.txt` do DF depois de
  gerar. Itens e reações por povo: `EXTRAS` em `ferramentas/gerar_entidades.py` (regenere a entidade).
- Reação do mod ligada a tecnologia: `receitas_mod` na tecnologia **e** a receita em `itens.RECEITAS` (o teste
  confere as duas listas). A sincronização é a mesma das receitas vanilla (v0.11).
- Estruturas: `partida.garantir_estruturas(S)` (gera uma vez, também em partidas salvas antes da v0.13); estado do
  servidor em `package.loaded['terra-media/multiplayer-rt'].M.S.est.estruturas`. Visão do cliente:
  `multiplayer.estado().sala.partida.estruturas_mapa` (**não** `estado().partida`).
- Artefato no DF: `df_adaptador.criar_itens{itens.item_df(id)}` grava o item em `terra-media/artefatos`;
  `remover_artefato(id)` tira. Para testar a troca de dono: `partida.transferir_artefato(S, id, de, para)` no host.
- Selecionar uma região no mapa pelo WSL: a tela é módulo (`reqscript('terra-media/mapa').view`); procure a
  subview com `selecionar` e chame `selecionar('<regiao>')`.

## Testar o multiplayer sem um segundo DF
1. No DF: botão **Sala** → criar sala (porta 27016). Ou via WSL:
   `./dfhack-run.exe lua "reqscript('internal/terra-media/multiplayer').criar_sala(27016, 'Host')"`
2. Pegue o id do mundo e o tick: `lua "local a=reqscript('internal/terra-media/df_adaptador'); print(a.id_mundo(), a.tick_absoluto())"`
3. Do WSL (o Windows é o gateway padrão, ex.: 172.30.128.1):
   `python3 ferramentas/jogador_falso.py --host 172.30.128.1 --mundo "<id>" --nome Bruno --reino gondor --pronto --tick-base <tick> --dia-offset 0 --duracao 120`
   (`--token` reconecta como o mesmo jogador; `--dia-offset -20` simula alguém 20 dias atrás; `--interativo` aceita comandos;
   `--ticks-por-segundo 100` faz a data andar sozinha, necessário para a partida da v0.7 avançar;
   `--baixar-mundo <pasta>` baixa o mundo da sala — sem isso o host não consegue iniciar a partida.)
4. Para matar o jogador falso use `pgrep -f "^python3 -u ferramentas/jogador_falso"` (não use `pkill -f jogador_falso`:
   ele casa com o próprio comando do shell).

## Arte (mapa, moldura, brasões)
- `python3 ferramentas/gerar_arte.py` regenera `mod/arte/*.png` e `mapa_arte.lua` (precisa de Pillow, numpy, scipy
  e das fontes Palatino do Windows — `--fontes` muda a pasta). Rode depois de mexer em regiões de `mapa.lua` ou nos
  nomes (`regiao.*`, `arte.*`, `mod.nome`) dos catálogos: mapa e estandarte saem **um arquivo por idioma**.
- Cada PNG tem o hash do conteúdo no nome: o DFHack guarda texturas pelo caminho, então um arquivo novo com o
  mesmo nome não seria recarregado sem reiniciar o DF.
- Peças em `marcadores-*.png`: escudos, rota, caravana, local, tintas de território, bordas (máscara de lados
  n=1, s=2, o=4, l=8) e combinações `marcador+tinta` (o DF só mistura UMA peça sobre o fundo).
- Para ver uma tela pelo WSL: `dfhack-config/reabrir.sh terra-media/mapa` (fecha as telas do mod, abre a pedida
  e tira um print em `dfhack-config/full.png`).

## Testar diplomacia e comércio
- `jogador_falso.py ... --mercado` publica um mercado falso (barras de ferro, carvalho);
  `--aceitar-propostas` aceita toda proposta (fabrica o pedido de uma troca);
  `--roteiro "5:declarar_guerra:{\"com\":\"erebor\"};10:dias:35"` envia mensagens em horários fixos
  (`dias` muda o dia do jogador falso). Ele confirma (`evento_ok`) e imprime os eventos que recebe.
- Os itens criados/retirados ficam só na memória: **não salve** a fortaleza de teste.
- `terra-media/diplomacia` abre a tela. Para fechar telas do mod pelo WSL:
  `lua "dfhack.screen.dismiss(dfhack.gui.getCurViewscreen())"` (só quando o foco for `dfhack/lua/...`).

## Testar o mundo compartilhado
- Host (pode ser na tela de título): criar sala, `definir_mundo('region2')` (ou botão "Escolher mundo").
- Cliente falso baixando: `jogador_falso.py ... --sem-tick --baixar-mundo /tmp/pasta` (imprime o md5 do mundo).
- Cliente Lua de verdade (no próprio host): `lua "reqscript('internal/terra-media/multiplayer').forcar_download(true)"`
  baixa para `save/<pasta>-tm`. Apague essa pasta depois (ela tem o arquivo-marca `.terra-media`).
- Estado fora do save: `dfhack-config/mods/terra_media/jogador.json` e `sala.json` (na pasta do jogo).
  **Saia da sala ao terminar os testes**, senão o DF abre como host na próxima vez.

## Cuidados
- **Saves do usuário**: o `quicksave` do DFHack dispara o *autosave* do DF, que grava nos slots
  `autosave 1/2` (compartilhados entre mundos). Antes de testar salvamento, faça backup das pastas de save
  que não são de teste.
- `connect()` do luasocket é bloqueante: porta fechada trava ~2 s, endereço inalcançável ~21 s. Por isso a
  reconexão automática usa espera crescente e para após 5 falhas.
- Widgets: valor padrão de tabela no `ATTRS` (ex.: `frame = {h = 1}`) é **uma tabela só** para todas as
  instâncias — copie (`copyall`) antes de alterar em `init`.
- `testes.lua` abre cada tela do mod nos dois idiomas (teste de fumaça); rode com a fortaleza de teste carregada
  para cobrir painel, mapa e diplomacia.
- Overlays: um `Label` sem largura fixa num OverlayWidget sem moldura não aparece; use `frame_style` e
  `updateLayout()` após `setText`. `overlay_onupdate` nem sempre é chamado — atualizamos também no `render`.
- Mundo de teste com o mod: `region2` (fortaleza de teste nos slots de autosave). Carregar: título →
  "Continuar jogo" → mundo → save `region2`, por clique (`dfhack-config/click.ps1 X Y`). Mantenha o jogo pausado
  ao terminar cada teste (o autosave do DF é semestral).
- `deploy.sh` troca a pasta instalada de uma vez (copia para `*.novo` e renomeia): na tela de título o DF chama
  `reqscript` a cada quadro e lia arquivos pela metade durante a cópia.

## Partida pela internet (v0.16)
- Criar pelo WSL: `lua "local rg=reqscript('internal/terra-media/regras'); reqscript('internal/terra-media/multiplayer').criar_sala(27016, 'Yan', rg.padrao('internet'))"`
  e `lua "reqscript('internal/terra-media/multiplayer').definir_alcance('manual', '<ip>', 27016)"` para ter um convite.
- Jogador falso pelo código: `python3 ferramentas/jogador_falso.py --codigo TM-XXXX-XXXX-X --nome Bruno --reino gondor --pronto`
  (`--token` e `--geracao` para voltar numa sala assumida; as ações levam `acao` sozinhas).
- Modo `internet` = validação estrita (D-49): toda ação que muda a partida leva `dados.acao`; antes de mandar itens o
  cliente manda `estoque`, e antes de pagamentos/exércitos, o `censo`.
- Arquivos em `dfhack-config/mods/terra_media/`: `sala_copia.json` (cliente: cópia para assumir), `sala_antiga.json`
  (antigo host que passou a jogar na sala assumida), `upnp.json`/`tunel.json` (resultado dos scripts de rede).
