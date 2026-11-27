# Desenvolvimento

## Estrutura do mod (`mod/`)
```
info.txt                                   metadados do mod (ID terra_media)
arte/                                      PNGs gerados por ferramentas/gerar_arte.py (não edite à mão)
objects/                                   RAWs
scripts_modinstalled/                      disponível sempre (tela de título e dentro do mundo)
  terra-media/sala.lua                     tela da sala + overlays: indicador (fortaleza), botão (título),
                                           sugestão de embarque (tela de escolha do local)
  terra-media/nova-partida.lua             tela "Nova partida": modo (sozinho / rede local) e regras; no lobby o
                                           host usa a mesma tela para alterar as regras
  terra-media/placar.lua                   placar: ranking, categorias, evolução mensal; decisões da IA (host)
  terra-media/testes.lua                   testes automáticos (rodam dentro do DF)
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
    sala.lua                               lógica do servidor da sala (pura, testada)
    mundo.lua                              mundo compartilhado: manifesto, trechos, download (puro, testado)
    rede.lua                               TCP não bloqueante sobre plugins.luasocket (linhas + blocos binários)
    multiplayer.lua                        host/cliente, relógio, sincronia, reconexão, download do mundo
    mapa.lua                               mapa estratégico (puro): regiões, fronteiras, marcha, territórios
    embarque.lua                           sugestão de embarque de cada reino no mundo do DF (puro)
    diplomacia.lua                         relações, tratados, reputação, propostas, acordos recorrentes,
                                           caravanas/eventos (puro)
    regras.lua                             regras da partida: modo, duração, IA, reinos, pesos (puro)
    simulacao.lua                          economia estratégica: modelo de reino (IA e humano), produção, consumo,
                                           migrantes, renda de território, catálogo de mercadorias da IA (puro)
    ia.lua                                 agente da IA: avalia propostas e decide o que propor, com motivo (puro)
    pontuacao.lua                          placar 0–100 por categoria, pesos e empates (puro)
    partida.lua                            camada estratégica da sala: relógio da partida, dia da IA, mês
                                           (placar, histórico, parcelas, renda), fim por tempo (puro)
    mapa_arte.lua                          GERADO: tamanhos do mapa, máscara de regiões por célula, nomes das artes
    tema.lua                               visual: texturas, moldura, cores, Secao/Botao/Brasao/Estandarte/CartaoReino,
                                           diálogos (mensagem/confirmar/escolher)
scripts_modactive/                         só em mundos com o mod ativo
  terra-media.lua                          script de controle (liga no carregamento do mapa, ciclo diário)
  terra-media/painel.lua                   painel do reino + botões "Reino/Sala/Mapa" (overlay) no mapa
  terra-media/mapa.lua                     tela do mapa estratégico
  terra-media/diplomacia.lua               tela de diplomacia/comércio + composição de carga (caravana/troca)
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

## Testar o multiplayer sem um segundo DF
1. No DF: botão **Sala** → criar sala (porta 27016). Ou via WSL:
   `./dfhack-run.exe lua "reqscript('internal/terra-media/multiplayer').criar_sala(27016, 'Host')"`
2. Pegue o id do mundo e o tick: `lua "local a=reqscript('internal/terra-media/df_adaptador'); print(a.id_mundo(), a.tick_absoluto())"`
3. Do WSL (o Windows é o gateway padrão, ex.: 172.30.128.1):
   `python3 ferramentas/jogador_falso.py --host 172.30.128.1 --mundo "<id>" --nome Bruno --reino gondor --pronto --tick-base <tick> --dia-offset 0 --duracao 120`
   (`--token` reconecta como o mesmo jogador; `--dia-offset -20` simula alguém 20 dias atrás; `--interativo` aceita comandos;
   `--ticks-por-segundo 100` faz a data andar sozinha, necessário para a partida da v0.7 avançar.)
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
