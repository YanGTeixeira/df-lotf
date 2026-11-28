# Fase 0 — Pesquisa técnica (resultados)

Testado em 2026-11-26, DF **53.10** (build não-Steam, reporta `win64 STEAM`) + **DFHack 53.10-r2** + dfint (tradução PT).
Protótipos em `prototipos/fase0/`.

## Versões
| Item | Resultado |
|---|---|
| DFHack 53.10-r2 na build não-Steam | ✅ funciona (`dfhack.getDFVersion()` = `v0.53.10 win64 STEAM`) |
| Convivência com dfint | ✅ o `dfhooks.dll` do DFHack é um chainloader e carrega `dfhooks_dfint.dll` também |
| Versão mais nova disponível | DF 53.17 / DFHack 53.17-r1 — o mod deve seguir a API do DFHack, não offsets |

## Rede (`plugins.luasocket`)
✅ Servidor TCP dentro do DF, não bloqueante, conduzido por `dfhack.timeout(1,'frames',...)`.
O timer roda **com o jogo pausado** e na tela de título (~100 frames/s).
Testado: linha dividida em 2 pacotes, mensagem de 20 KB, várias linhas num pacote, desconexão.

Bugs do plugin que precisam de contorno (já implementado no protótipo):
- `server:accept()` sem cliente pendente retorna um objeto com `client_id == 0` (em Lua `0` é verdadeiro). Checar `client_id > 0`.
- `receive('*l')` em modo não bloqueante **descarta linhas parciais**. Solução: `receive(1)` em loop com `pcall`,
  buffer próprio em Lua; erro contendo `block` = sem dados; outro erro = conexão caiu.
- `select()` retorna verdadeiro também quando o socket está pronto para escrita — inútil para saber se há dados.
- Setar não bloqueante em socket aceito funciona (`c:setNonblocking()`).
- `tcp:connect()` é **bloqueante** e não aceita timeout: ~2 s se a porta está fechada, ~21 s se o endereço não
  responde. Mitigação na v0.2: reconexão com espera crescente e limite de tentativas. Solução definitiva possível:
  contribuir um connect não bloqueante para o plugin do DFHack.
- Volume (v0.3.1, `prototipos/fase0/f0-rede-volume.lua`): `send` de 1 MB em socket não bloqueante (localhost) chega
  inteiro; `receive(1)` custa ~1,3 s de CPU por MB (~0,8 MB/s); `receive(n)` **sempre devolve n bytes**, completando
  com lixo quando chegou menos; `receive('*a')` não devolve nada. Por isso: leitura byte a byte com limite de tempo
  por quadro (12 ms), blocos binários crus (`#BIN n`, sem base64) e pedidos pequenos (32 KB, 2 em voo) para nunca
  encher o buffer de envio (o `send` do plugin não trata envio parcial).
- WSL2 alcança o servidor dentro do DF pelo IP do gateway (Windows); útil para o `jogador_falso.py`.

## Leitura do jogo
✅ Data/tick/pausa, site e civ do jogador, cidadãos/militares/crianças, estoques por tipo de item, riqueza,
civilizações do mundo por raça, sites, figuras históricas, exércitos, relações diplomáticas.
Nota: API de nomes é `dfhack.translation.translateName` (o antigo `dfhack.TranslateName` não existe mais).

## Escrita no jogo
| Ação | Resultado |
|---|---|
| Caravana de outra civ (`timed_events`, tipo `Caravan`) | ✅ chegou em < 40 s de jogo |
| Migrantes (`Migrants`) | ✅ evento aceito (chega no ritmo do jogo) |
| Ataque nativo (`EvaluateAttackAndSendImmediateArmy`) | ⚠️ processado, mas a IA do DF **decide** se manda exército — não é confiável para guerra entre jogadores |
| Criar unidades (`modtools/create-unit`) | ❌ quebrado no 53.x (usa `world.arena_spawn`, renomeado para `world.arena` com estrutura diferente); upstream também quebrado |
| Persistência (`dfhack.persistent.saveSiteData/saveWorldData`) | ✅ |

Comércio entre fortalezas (v0.4):
- `dfhack.items.canTrade` recusa itens trazidos no embarque (são `foreign`) — usamos filtro próprio
  (sem artefato, tarefa, dono, inventário, proibido/despejo/derreter, recipiente com conteúdo).
- Retirar: `dfhack.items.remove(item)`. Criar: `dfhack.items.createItem(unidade, tipo, subtipo, mattype, matindex)`
  com material via `dfhack.matinfo.find(token)` e subtipo via `dfhack.items.findSubtype('TIPO:ID')`;
  depois `dfhack.items.moveToGround` no depósito de comércio (`building_tradedepotst`) ou junto a um cidadão.
- Valor: `dfhack.items.getValue`; nome: `dfhack.items.getReadableDescription`.

Imagens na interface (v0.4.1):
- `dfhack.textures.loadTileset(caminho_absoluto, w, h, true)` fatia um PNG em peças (devolve handles);
  `getTexposByHandle` dá o texpos para a caneta (`tile=`). A peça é esticada para o tamanho da célula (10x16 numa
  tela 2560x1080): usamos 20x32 px por célula. O DFHack **guarda pelo caminho** — mudar o arquivo exige outro nome.
- Camadas: `write_to_lower=true` pinta o fundo; `keep_lower=true` pinta por cima com transparência (alfa
  funciona). `bottom_of_text` **não** mistura com a camada do meio (substitui) — por isso combinamos
  marcador+tinta numa peça só. Texto sempre tem fundo sólido (só as 16 cores do DF): painéis ficam escuros.
- Paleta deste DF: `COLOR_LIGHTRED` é laranja (255,113,17); vermelho de verdade é `COLOR_RED`; `COLOR_BROWN` é
  dourado (215,155,45).
- Pintar no fundo fora de uma janela deixa resíduo na camada de baixo até o DF redesenhar a área.
- Molduras: atlas 7x3 (índices 1..21) no mesmo formato de `hack/data/art/border-*.png`; `paint_frame` aceita
  qualquer tabela de canetas (`lt_frame_pen`, `t_frame_pen`...). `signature_pen=false` tira o "DFHack".

**Consequência:** para guerra entre jogadores precisamos do nosso próprio criador de unidades (adaptar o truque da arena
à estrutura nova, ou criar `df.unit` manualmente). É o maior risco técnico até agora → tarefa dedicada antes da v0.5.

## Mod de RAWs
✅ Mod `terra_media` (formato 50+, `info.txt` + `objects/`) instalado em `%APPDATA%/Bay 12 Games/Dwarf Fortress/mods/`
é reconhecido; ativado via DFHack na tela "Criar novo mundo" (mesma lógica do `gui/mod-manager`) e o material
`MITHRIL` aparece em `world.raws.inorganics` do mundo gerado.

## Geração de mundo
- ✅ `"Dwarf Fortress.exe" -gen <id> <seed> "<preset>"` gera mundo sem interação (~100 s, região de bolso), **mas sem mods**.
- ✅ Pela tela "Criar novo mundo" o DFHack consegue ativar mods e o jogo gera o mundo com eles.
- ⏳ Pendente: determinismo (mesma seed + mesmos mods ⇒ mesmo mundo em máquinas diferentes) e mapas de parâmetros
  (elevação/chuva etc.) para a geografia da Terra-média. Plano B: host transfere a pasta do mundo (~25 MB) pela sala.

### Geografia da Terra-média (v0.3)
- Os parâmetros do gerador ficam em `world.worldgen.worldgen_parms`; `ps` aponta para `worldgen_parms_ps`
  (`width`, `height`, `data[24]` de `int16**`, indexado por `worldgen_range_type`: ELEVATION=0, RAINFALL=1,
  VEGETATION=2, TEMPERATURE=3, EVIL=4, DRAINAGE=5, VOLCANISM=6, SAVAGERY=7).
- Escrever esses mapas na memória e gerar pelo modo básico **não funcionou**: o DF gerou uma ilha aleatória e
  rejeitou o mundo 32 vezes. O caminho documentado é o "world painter" / presets com mapas de parâmetros no
  modo avançado — fica para depois.
- Mesma seed reproduz o terreno, mas a **história não é garantida** → o mundo compartilhado precisa ser
  transferido pelo host.
- Fontes: dwarffortresswiki — [Advanced world generation](https://dwarffortresswiki.org/index.php/DF2014:Advanced_world_generation),
  [World painter](https://dwarffortresswiki.org/index.php/DF2014:World_painter),
  [World token](https://dwarffortresswiki.org/index.php/40d:World_token). Protótipo: `prototipos/fase0/f0-pintar.lua`.
- Por enquanto: o mapa estratégico é abstrato (quadro 0..100) e cada reino recebe uma **sugestão de embarque**
  no mundo real do DF por afinidade de terreno (`world_data.region_map`: elevação, maldade, vegetação, tipo).

### Mundo compartilhado (v0.3.1)
- Pasta de mundo recém-gerado tem `world.dat`; save de fortaleza tem `world.sav` (só a primeira é compartilhada).
- O DF monta a lista "Iniciar jogo em mundo existente" **só ao abrir** (`viewscreen_titlest.region_choice`, com
  cabeçalhos lidos do `world.dat`): depois de baixar o mundo era preciso reiniciar o DF (resolvido na v0.8: passar por "Criar novo mundo" e voltar remonta a lista). Nome da pasta é livre
  (`region2-tm` aparece normalmente).
- Pasta de saves = `dfhack.filesystem.getBaseDir() .. 'save/'` (`dfhack.getSavePath()` aponta para o save atual,
  e na instalação não portátil a pasta do jogo é outra).
- Sem mundo carregado, o DFHack usa `scripts_modinstalled` da cópia em `mods/`; com mundo, a de
  `data/installed_mods/`. O ambiente de um script é guardado por caminho de arquivo, então o estado da sala fica
  em `package.loaded` (compartilhado) e `carregar()` reinicia o laço com o código da cópia atual.
- Timers `dfhack.timeout(n, 'frames')` continuam vivos ao carregar/sair de um mundo; a conexão sobrevive ao
  carregamento (o servidor ignora a lacuna de tempo para não derrubar ninguém por timeout).
- Tela de embarque (`viewscreen_choose_start_sitest`): `location.region_pos` é o quadrado de região do cursor;
  `zoomed_in` + `zoom_cent_x/y` (em quadrados locais, 16 por região) ampliam o mapa ali.

## dfint (tradução)
- Traduz strings em memória, inclusive títulos de presets (`REGIÃO DE BOLSO`) → **nunca comparar por texto exibido**, sempre por id/token.
- O errorlog mostra tokens de RAW traduzidos (`DESCRIÇÃO`, `PADRÃO`) → o dfint pode corromper o parsing de alguns RAWs.
  Precisamos testar nosso mod com e sem dfint.

## Automação de testes (dev)
- `dfhack-run.exe` (porta RPC local) executa Lua no jogo rodando a partir do WSL.
- Navegação de menus por teclado simulado (`gui.simulateInput`) não funciona no título; cliques reais via PowerShell funcionam.
- `load-save` do DFHack também está quebrado no 53.10 (campo `sel_menu_line` não existe).

## Pendências da Fase 0
1. Criador de unidades próprio (bloqueia guerra real).
2. Missões de esquadrão (raid) para outro site — interceptar para virar ataque a outro jogador.
3. Determinismo da geração de mundo / mapas de parâmetros.
4. Overlay/tela própria do DFHack (baixo risco).
5. Teste em rede real entre 2 PCs (firewall do Windows pede permissão na primeira vez).

---

# Fase 2 — Pesquisa técnica II (v0.6)

Protótipos em `prototipos/fase2/`. Resposta de cada pergunta: **sim / não / sim com ressalvas**.

## P-05 — Online sem servidor pago (D-20) — **sim, com ressalvas**
Testado em 2026-11-27 (`p05-online.lua`, 4/4).

| Pergunta | Resultado |
|---|---|
| UPnP de dentro do DF | ❌ O Lua do DFHack não tem `os.execute`/`io.popen` (não abre programas), o `luasocket` não tem UDP (a descoberta SSDP é UDP) nem informa o IP local, e `connect` a um endereço mudo trava ~21 s — adivinhar o roteador é inviável. `package.loadlib` existe (DLL nativa), mas exigiria distribuir binário: descartado. |
| UPnP pelo Windows | ✅ A API nativa `HNetCfg.NATUPnP` (COM) conversa com o roteador sem instalar nada: neste PC respondeu e listou os mapeamentos (só leitura). Caminho: um script `abrir_porta.ps1` (texto, auditável) que o host roda uma vez para abrir/fechar a porta. **Falta** o teste de abrir de verdade e conectar de fora — muda a configuração do roteador, só com autorização do autor. |
| Túnel TCP gratuito | ✅ (pesquisa) **bore** (`bore local 27016 --to bore.pub`): um executável, sem conta, TCP puro — compatível com o luasocket; devolve `bore.pub:<porta>`. playit.gg: TCP personalizado parece ser do plano pago; zrok tem plano gratuito com TCP mas exige conta. ngrok: TCP gratuito exige cartão. **Falta** teste real (expõe a porta na internet — só com autorização). |
| Código de convite | ✅ base31 sem letras ambíguas: IP+porta → `TM-T6PSBKB2SW`; túnel conhecido+porta → `TM-HFGQ`. Aceita minúsculas e hífens. |
| Copiar o código | ✅ `dfhack.internal.setClipboardTextCp437` / `getClipboardTextCp437` funcionam (o protótipo devolve o conteúdo anterior). |
| IP público do host | Possível via HTTP simples (TCP) a um serviço "qual é meu IP" — não executado; o jogador pode também colar o endereço do túnel. |
| Migração de host | ✅ A cópia da sala (`para_salvar`) com os tokens trocados por **MD5** (`dfhack.internal.md5`) tem ~0,9 KB, atravessa o protocolo e, restaurada noutro DF, aceita a volta de cada jogador pelo próprio token (mesmo id e reino), recusa token falso e quem não estava na partida, e mantém diplomacia e guerras idênticas. O antigo host volta como jogador. |

**Consequências para a v0.8:** (1) sala continua no host; (2) "Entrar com código" + botão copiar; (3) três modos de
alcance na tela da sala: *porta aberta automaticamente* (script UPnP), *túnel bore* (campo para colar o endereço
que o bore mostra) e *porta manual*; (4) o host envia a cópia da sala a cada mudança relevante; se ele sumir por
N minutos, os clientes oferecem "assumir a sala" (o primeiro a aceitar vira host e gera código novo);
(5) o mundo não precisa migrar: todos os clientes já baixaram a mesma pasta.

## P-01 — Embarque automático — **sim, com ressalvas**
Testado em 2026-11-27 (`p01-embarque.lua`), mundo `region77`, sem salvar.

| Etapa | Resultado |
|---|---|
| Teclas simuladas (`gui.simulateInput(v, 'SELECT')`) | ❌ ignoradas em todas as telas novas (título, lista de mundos, tipo de jogo). O script `load-save` do DFHack usa campos de uma versão antiga (`sel_menu_line`) e não serve mais. |
| **Clique simulado** | ✅ `gps.mouse_x/y` (células) + `gps.precise_mouse_x/y` (pixels) + `simulateInput(v, '_MOUSE_L')` funciona em todas as telas, sem mexer no mouse real nem precisar da janela em foco. |
| Título → mundo | ✅ `viewscreen_titlest.mode` 0 = menu, 1 = lista de mundos; `region_choice[i].filename_noext` dá a pasta. Clique carrega (`viewscreen_adopt_regionst`, ~10 s). |
| Tipo de jogo | ✅ `viewscreen_choose_game_typest.gametypes` (0 = DWARF_MAIN); clique em "Fortaleza". |
| Local | ✅ Escrever `location.region_pos`, `region_cent_x/y`, `zoomed_in`, `zoom_cent_x/y` funciona: o painel do DF passa a descrever o quadrado escolhido. Depois do botão "Embarcar", um clique no mapa posiciona o retângulo; `embark_pos_min/max` ficam em coordenadas **absolutas** (16 × região + local). |
| Avisos | ✅ Lista de avisos (aquífero, selvagem...) com "Confirmar" no canto superior esquerdo — o mod pode mostrá-los na sua própria tela antes de confirmar. |
| Preparação | ✅ `viewscreen_setupdwarfgamest`: "Jogar agora!" embarca; "Preparar com cuidado" fica para aplicar o perfil do reino. |
| Resultado | ✅ Fortaleza criada exatamente no quadrado escolhido (`active_site[0].pos` = (2,8)). |

**Ressalvas:** (1) as posições dos botões dependem do tamanho da janela — a versão final calcula pela
dimensão da tela e confere a tela seguinte (se não mudou, tenta de novo / cai no plano B: deixar o jogador
clicar só em "Embarcar"); (2) o posicionamento exato da área local dentro do quadrado vem do clique no mapa —
falta calcular a célula a partir do `zoom_cent` (ou reescrever `embark_pos_*` antes de confirmar);
(3) a lista de mundos só é montada ao abrir o DF (depois de baixar o mundo ainda é preciso reiniciar);
(4) só aparecem civilizações que o mundo permite (`start_civ`) — ver P-03.
**Bug achado:** a caixa "sugestão de embarque" do mod cobria os avisos e o "Confirmar" do DF; movida para o
canto inferior esquerdo.

### Complementos da v0.8 (início direto)
- **Parâmetros do gerador**: `worldgen_parms.region_counts[k][world_region_type]` (k 0 = quadrados, 1 = regiões,
  2 = grandes) e `evil_sq_counts_*` garantem terreno; `total_civ_number` alto (24) evita que civilizações do DF
  ocupem as vagas dos reinos. No modo simples o DF sobrescreve tudo ao clicar "Criar"; no detalhado ele copia o
  preset **selecionado** para `world.worldgen.worldgen_parms` quando os RAWs carregam → escrever no preset 0
  (memória) e devolver o original quando a geração começa.
- **Rejeição BAD_FARMER** (`map_reject_type` 52): civilização com marcas de cultivo sem plantas no bioma. As
  marcas de cultivo têm de vir do povo, não da base anã; sem a reserva `ANY_LAND`.
- `worldgen_status.state == 10` continua valendo depois que a geração acaba (até numa nova visita à tela).
- Passar por "Criar novo mundo" e voltar ao menu remonta a lista de mundos do título → a ressalva (3) acima caiu.
- Telas `NO_LOGIC` (`loadgame`, `adopt_region`, `export_region`, `choose_game_type`, `worldst`): com um ZScreen
  por cima, o DFHack não chama a lógica delas e a tela para.
- A civilização escolhida na tela de local é `plotinfo.civ_id`; "Confirmar" dos avisos muda de linha conforme
  o número de avisos (o condutor varre y = 2..24). O popup de ajuda fecha com `main_interface.help.open = false`.

## P-04 — Receitas e oficinas em tempo de jogo — **sim**
Testado em 2026-11-27 na fortaleza de teste (`region77`, sem salvar).
- As reações que as oficinas oferecem vêm de `civ.entity_raw.workshops.permitted_reaction_id` (ids em
  `world.raws.reactions.reactions`); os edifícios, de `permitted_building_id`.
- **Teste:** oficina de artesão criada na memória (`dfhack.buildings.constructBuilding` + `build-now`); no menu
  "Adicionar nova tarefa" aparecia "Fazer artesanato cera" (`MAKE_WAX_CRAFTS`). Removido o id da lista, o item
  **sumiu do menu na hora**; devolvido, voltou. Itens fabricáveis (armas, armaduras, ferramentas) seguem o
  mesmo caminho por `entity.resources` (o `add-recipe` do DFHack faz isso).
- **Ressalvas:** (1) `entity_raw` é **compartilhado** por todas as civs do mesmo tipo (ex.: MOUNTAIN) — cada
  reino precisa da sua entidade RAW (TM_EREBOR, TM_GONDOR...) para ter tecnologias próprias; (2) a mudança vive
  na memória: reaplicar ao carregar o save (como o `modtools/change-build-menu`); (3) reações novas (receitas
  do mod) precisam existir nos RAWs desde a geração do mundo — em jogo só se libera/bloqueia.
- Abrir a ficha de um edifício escrevendo `view_sheets` direto não monta os botões; o clique simulado no mapa
  funciona.

## P-02 — Criador de unidades / saída de soldados — **sim (v0.12)**
**Atualização da v0.12 (2026-11-27), testada no DF 53.10 + DFHack 53.10-r2 numa fortaleza nova de Gondor:**
o DFHack ganhou `dfhack.units.create(raça, casta)`, que cria a unidade com nome, alma, corpo e mente, mas sem
posição, grupo nem papel. Receita que funciona (`df_adaptador.criar_invasores`):
1. `civ_id` = civilização do reino atacante (`TM_*`); `flags1.active_invader`, `invader_origin` e `marauder`;
   idade; flags de recálculo do corpo (como o `create-unit`);
2. inserir em `world.units.active`, escrever `pos` e `dfhack.units.teleport` (borda do mapa no mesmo grupo de
   caminho dos cidadãos);
3. habilidade em `status.current_soul.skills` e equipamento com `dfhack.items.createItem` +
   `dfhack.items.moveToInventory` (arma/escudo na mão, armadura no corpo, munição numa aljava);
4. **`flags4.agitated_wilderness_creature = true`**: sem ela os invasores aparecem ("3 invaders" no DF), andam,
   recebem objetivos, mas **nunca atacam** — nem com guerra declarada entre as civilizações, `opponent`,
   `invasion_info` própria ou `flags1.invades`. Com ela o combate do DF começa (goblins mataram 6 de 7 cidadãos);
5. um destino de caminho (`dfhack.units.setPathGoal(..., SeekStation)`) até um cidadão a cada meio dia — senão
   ficam parados na borda.
Também: um `Siege` forçado em `timed_events` com a civ `TM_MORDOR` (em guerra) **não** cria ninguém (a civ não
tem exércitos no mundo). Os pop-ups do DF (chegada, caravana) seguram o tempo: o roteiro de teste os fecha.

Texto original (v0.6):
- `modtools/create-unit` continua quebrado no 53.10: usa `world.arena_spawn` e o modo de cursor da interface
  antiga (`plotinfo.main.mode = LookAround`), que não existem mais; a estrutura nova (`world.arena`) é outra.
  Adaptar exige refazer o truque da arena para a interface nova (e o próprio script avisa de risco de corromper o
  jogo).
- **Decisão:** a batalha dentro do DF só entra na v0.12; até lá vale o plano B já decidido (D-19): batalha
  estratégica com baixas reais (soldados do reino humano morrem/ficam feridos de verdade na fortaleza). A
  pesquisa de criação de unidades e de missões de esquadrão (soldados saindo do mapa) volta no começo da v0.12.
- **Spike da v0.9 (saída de soldados): sim.** Sair a pé pela borda (flags de visitante/floresta) não funciona para
  cidadãos. Funciona **descarregar** a unidade: tirar o trabalho, liberar a ocupação do quadrado, `inactive`,
  tirar de `world.units.active` e mandar a posição para -30000 (ela leva o que carrega). A volta faz o inverso
  (reinsere na lista ativa, posição no depósito/onde saiu, `teleport`). Morto na campanha volta e morre
  (`blood_count = 0`, como o `exterminate`), deixando o cadáver com o equipamento. **Cuidado:** com o mapa sem
  nenhum cidadão o DF encerra a fortaleza (L-14, D-27).

## P-03 — Raças jogáveis (elfos, homens, orcs) — **sim, com ressalvas**
Testado em 2026-11-27 em mundo novo (`region78`, gerado por `-gen 78 RANDOM "POCKET REGION"`, sem salvar).
- O mundo tinha civilizações de anões (MOUNTAIN), elfos (FOREST), humanos (PLAINS) e goblins (EVIL), mas só os
  anões eram oferecidos como origem. Como no `embark-anyone` do DFHack, inserir as civs em
  `viewscreen_choose_start_sitest.start_civ` (+ `start_civ_nem_num/entpop_num/site_num`) as faz aparecer na tela
  "Escolha a civilização de origem".
- **Escrever `selected_civ` não basta** (a expedição saiu de anões). Escolher pela própria tela (clique simulado na
  caixa da civ) funciona: o painel de vizinhos troca e a expedição (`setupdwarfgamest.s_unit`) sai com **7 elfos**.
  A fortaleza abre com `plotinfo.civ_id` = civ élfica, cidadãos ELF, texto "Um élfico Posto avançado".
- **A fortaleza élfica não é jogável sem ajuda do mod:** a entidade FOREST tem 0 reações e 0 edifícios
  personalizados permitidos, nenhuma ferramenta de escavação (`resources.digger_type` vazio, nenhuma picareta),
  nenhuma comida/bebida/semente na expedição e itens iniciais sem sentido (499 fios, 53 armas). As oficinas
  básicas aparecem no menu de construção (não dependem da entidade).
- Copiar em tempo de jogo as reações/edifícios da entidade anã para a élfica funciona (P-04).
- **Ressalvas / caminho:** (1) cada reino terá **entidade RAW própria** (TM_EREBOR, TM_GONDOR, TM_LOTHLORIEN,
  TM_MORDOR) com `SITE_CONTROLLABLE`, reações, edifícios, ferramentas de escavação e itens permitidos — com ela
  o DF oferece a civ sozinho, mas exige mundo gerado **com o mod**; (2) até lá, ou como complemento, o mod
  completa a entidade e a expedição em tempo de jogo (reações, `digger_type`, picaretas, comida e bebida criadas
  com `dfhack.items.createItem`); (3) comportamento das raças do DF (éticas dos elfos sobre árvores, orcs/goblins
  não precisarem comer etc.) precisa ser conferido em jogo antes da v0.10; (4) local do embarque precisa evitar
  quadrados só de montanha ou água ("Você não pode embarcar inteiramente em água ou montanhas").
