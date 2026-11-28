# Histórico de versões

> Antigo `plano.md`. Guarda as decisões originais (seção 1, consolidadas em `decisoes.md`), a arquitetura
> inicial e o **resultado real de cada versão concluída**. O planejamento futuro está em `roadmap.md`.

## 1. Decisões já tomadas

| Tema | Decisão |
|---|---|
| Papel do DF | Cada jogador roda o **próprio Dwarf Fortress**; sua fortaleza **é** o seu reino. |
| Rodadas | Só existem na **fase de lobby** (criar mundo, escolher reinos, preparar). Depois o jogo corre em tempo real no DF de cada um. |
| Sala | O **host** cria o mundo multiplayer e abre a sala; os outros conectam. **2 a 4 jogadores**; só inicia com no mínimo 2. |
| Período | Terceira Era (~3018, Guerra do Anel). Personagens canônicos podem existir. |
| Alianças | Livres: cada jogador decide com quem se alia ou guerreia. |
| Reinos sem jogador | Controlados por IA. |
| Interface | **Tudo dentro do jogo** (telas/overlays do DFHack), sem app web obrigatório. |
| Linguagem | **Lua** (DFHack) para o mod; RAWs para conteúdo. Ferramentas auxiliares só se a Fase 0 provar necessário. |
| Idioma | Português (código, docs e conteúdo). |
| Versões | Compatível com DF Steam/itch/clássico e com ou sem tradução (dfint). |
| Licença | Projeto de fãs, sem fins lucrativos. |
| Sincronia de tempo | **Janela por par de reinos**: em paz, no máximo 15 dias de diferença; reinos em guerra ou com exército/caravana em trânsito entre si ficam limitados ao tempo de marcha (ex.: 3 dias). Pausa automática para quem passa do limite. |
| Interações entre reinos | Viram **eventos com data** (sai na data do remetente + tempo de marcha pelo mapa; aparece quando o relógio do destino alcança a data de chegada). Se o destino já passou da data, chega "agora". Batedores avisam o defensor antes da chegada. |
| Ataques | O atacante dá **ordens antes de partir** (objetivo: saquear/sitiar/destruir; condição de recuo). Soldados saem da fortaleza do atacante; sobreviventes e saque voltam com a marcha de volta; atacante recebe relatório. |
| Ausência | Com ≥2 jogadores conectados, a IA assume os reinos de quem saiu; se sobrar só 1, o jogo pausa com aviso. |
| Guerra | Só acontece por decisão do jogador que controla o reino atacante. Soldados enviados = soldados reais do atacante (fidelidade máxima; depende do criador de unidades — ver `docs/pesquisa.md`). |
| Base técnica | DF 53.10 + DFHack 53.10-r2 validados (Fase 0). Acompanhar versões novas do DFHack. |

## 2. Arquitetura

```
 ┌───────────── PC do HOST ─────────────┐        ┌──── PC do JOGADOR ────┐
 │ Dwarf Fortress + DFHack + mod        │        │ DF + DFHack + mod     │
 │  ├─ fortaleza do host (ex.: Erebor)  │        │  └─ fortaleza (Gondor)│
 │  ├─ cliente do mod (UI in-game)      │  TCP   │     cliente do mod    │
 │  └─ SERVIDOR da sala (Lua)  ◄────────┼─JSON───┼──►                    │
 │       estado oficial salvo no save   │        │                       │
 └──────────────────────────────────────┘        └───────────────────────┘
```

- **Servidor da sala** roda dentro do DFHack do host (plugin `luasocket`), guarda o estado oficial
  (jogadores, reinos, diplomacia, exércitos em trânsito, caravanas, eventos) e o persiste junto do save.
  *Plano B* (se a Fase 0 mostrar que Lua dentro do DF não aguenta): pequeno executável auxiliar iniciado pelo próprio mod.
- **Cliente do mod** (todos, inclusive o host): lê a fortaleza (população, estoques, militares), envia ao servidor,
  recebe eventos e os aplica com segurança (caravanas, diplomatas, cercos, migrantes, mensagens).
- **Camada de adaptação**: todo acesso a `df.*` fica isolado em `mod/scripts/.../df/` para que mudanças de versão do DF
  afetem um único lugar.
- **Protocolo**: mensagens JSON delimitadas por linha `{"v":1,"tipo":"...","seq":n,"dados":{...}}`, com handshake que
  confere versão do mod, versão do DF e identidade do mundo.

### Mundo compartilhado
Todos precisam do **mesmo mundo**. Abordagem: o mod traz um **preset de geração da Terra-média** (parâmetros de elevação,
chuva, temperatura, selvageria + seeds fixas). "Criar mundo multiplayer" = gerar a partir desse preset; o handshake compara
a identidade do mundo. Plano B: o host envia a pasta `region` compactada.

### Tempo
Cada DF tem seu próprio relógio. Proposta: **sincronização elástica** — nenhum jogador pode ficar mais de N dias de jogo à
frente do mais lento; quem passar do limite é pausado automaticamente pelo mod. Eventos entre reinos (cerco, caravana)
chegam ao destino na data de jogo correta.

### Compatibilidade de versão
DFHack é atrelado à versão exata do DF; a cada atualização do DF sai um DFHack correspondente. O mod usa só a API do
DFHack (não offsets de memória), então funciona em qualquer build suportada pelo DFHack. Numa mesma sala todos devem ter a
mesma versão do mod (e idealmente do DF) — o handshake avisa/bloqueia.

## 3. Fases

### Fase 0 — Pesquisa técnica (protótipos descartáveis)
1. Instalar DFHack na versão 53.10 e verificar convivência com dfint e com builds não-Steam.
2. `luasocket` no DFHack: servidor e cliente TCP não bloqueantes, rodando com o jogo pausado e despausado.
3. Leitura: civs/entidades, sites, figuras históricas, unidades, itens, estoques.
4. Escrita: criar caravana, diplomata, invasão/cerco, migrantes, itens; enviar esquadrões em missões (raid) para outro site.
5. Persistência de dados do mod dentro do save.
6. UI: tela/overlay do DFHack (`gui`, `widgets`, `overlay`).
7. Geração de mundo por preset com mapas de parâmetros; ver se é determinística entre máquinas.
8. Mod RAW mínimo (pasta `mods/`, formato 50+) carregando 1 civ e 1 material.
9. Resultado: `docs/pesquisa.md` com o que é possível e as versões travadas.

### v0.1 — Núcleo do mod (single-player) ✅
Estrutura do mod, camada de adaptação ao DF, modelo de estado do reino (recursos, população por função, militares),
persistência no save, painel do reino in-game. Ver `docs/desenvolvimento.md`.
Feito: escolha de reino (sugestão pela raça), censo diário, histórico mensal (24 meses), índices estratégicos com
modificadores do reino, painel + botão "Reino" no mapa, 14 testes automáticos, persistência validada após reiniciar o jogo.

### v0.2 — Multiplayer ✅
Servidor da sala (Lua), lobby in-game: criar sala, conectar por IP:porta, escolher reino, botão "pronto", início com ≥2.
Rodadas da fase de preparação, handshake de versão/mundo, reconexão.
Feito: servidor dentro do DF do host (host também é cliente via 127.0.0.1), protocolo JSON por linha, lobby com
reino único/pronto/iniciar (só host, ≥2), reinos sem jogador = IA, sincronia de 15 dias com pausa forçada,
ausência (IA assume; 1 conectado = pausa), reconexão por token, sala salva no save do host, chat, tela "Sala",
botões e indicador no mapa, `ferramentas/jogador_falso.py` para testes.
Pendente: ações da fase de preparação (ficam para v0.4/v0.5, junto com economia/guerra). Mundo compartilhado: v0.3.1.

### v0.3 — Terra-média ✅ (parcial)
Preset de mundo, locais fixos de embarque de Erebor, Gondor, Lothlórien e Mordor, mapa estratégico de regiões in-game.
Feito: mapa estratégico com 26 regiões da Terceira Era, 41 fronteiras, terrenos e tempo de marcha (Dijkstra; ex.:
Minas Tirith→Gorgoroth 13,8 dias, Erebor→Gorgoroth 33,9); territórios iniciais por reino guardados na sala;
**janela de sincronia por par de reinos** (15 dias em paz; menor quando definida para um par em guerra);
tela "Mapa" (botão no mapa da fortaleza) com regiões coloridas pelo dono, clique/lista, rota a partir da capital;
sugestão de local de embarque de cada reino no mundo do DF por afinidade de terreno; 32 testes.
Adiado: pintar a geografia real da Terra-média no gerador do DF (não funcionou pelo modo básico, ver
`docs/pesquisa.md`). A transferência do mundo ficou na v0.3.1.

### v0.3.1 — Mundo compartilhado ✅
Sala disponível desde a tela de título (botão "Terra-média: Sala multiplayer"); host escolhe uma pasta de mundo
recém-gerado e os jogadores baixam uma cópia pela própria sala (blocos binários, ~0,6 MB/s no cliente; nunca
sobrescreve pastas existentes; `world.dat` só é gravado no fim); a partida só inicia quando todos têm o mundo;
a conexão sobrevive a carregar/sair de mundos; o primeiro jogador a entrar numa fortaleza fixa a identidade do
mundo (outros mundos são recusados); quem ainda não embarcou segura o tempo dos demais ("aguardando embarque");
sugestão de embarque na tela de escolha do local com botão "Ir para o local sugerido"; sala e config do jogador
em `dfhack-config/mods/terra_media/`. Limitação: após baixar o mundo é preciso reiniciar o DF (ele só lista mundos
ao abrir) — a sala reconecta sozinha.

### v0.4 — Economia, comércio e diplomacia ✅
Botão **Diplomacia** no mapa. Relações por par (paz/guerra) com tratados de **aliança** e **passagem**; guerra só
por decisão do jogador (desfaz tratados e propostas pendentes); propostas de paz/aliança/passagem/troca; reputação
(0–100, começa em 50: guerra contra aliado −25, contra quem dá passagem −10, guerra −5, romper aliança −10,
romper passagem −3, troca concluída +2, presente +1, paz +2). **Caravanas** com itens reais: saem da fortaleza
na hora, viajam pela rota do mapa (regiões de quem está em guerra com o remetente são evitadas) e chegam como
evento datado (data do remetente + dias de marcha; se o destinatário já passou dessa data, chegam "agora") no
depósito de comércio (ou junto a um cidadão). **Trocas** com depósito em garantia: a oferta sai ao propor,
volta se for recusada/cancelada ou se não houver rota; ao aceitar, cada perna parte na data de quem envia.
Batedores avisam o destinatário. Cada jogador publica seu "mercado" (80 itens mais valiosos) para o outro
montar o pedido. Eventos são reenviados até o destino confirmar e aplicados uma única vez (marcados no save).
A janela de sincronia do par encolhe para o tempo de marcha quando há guerra ou caravana em trânsito.
Reinos da IA respondem na hora (paz se reputação ≥ 0, passagem ≥ 40, aliança ≥ 70; trocas recusadas) e
consomem caravanas quando o jogador mais lento alcança a data de chegada.
Limitações: comida/bebida e itens dentro de recipientes ainda não são comercializáveis; IA não troca;
passagem só terá efeito real com exércitos (v0.5); itens são validados por confiança (o cliente informa o que
retirou).

### v0.4.1 — Tema e UX ✅
Cara de Terra-média em todas as telas do mod. **Mapa ilustrado** original em pergaminho (gerado por
`ferramentas/gerar_arte.py` a partir das coordenadas de `mapa.lua` — nada copiado de mapas oficiais): costa,
mares, cordilheiras, florestas, rios, estradas, pântanos, deserto, Mordor, rosa dos ventos e nomes. No jogo, o
mapa é pintado como textura, com territórios tingidos e contornados na cor de cada reino, região sob o mouse e
selecionada em destaque, rota de marcha pontilhada a partir da sua capital, escudos nas capitais e caravanas
andando pelo caminho conforme a data. Clique em qualquer ponto da região; lista com busca. Dois tamanhos (escolhido
pela tela); sem modo gráfico cai no mapa em letras. **Tema**: moldura própria (bronze e ouro), seções, botões
clicáveis com atalho que ficam apagados quando não se aplicam (e explicam o motivo ao clicar), diálogos próprios,
brasões dos quatro reinos e estandarte. **Telas refeitas**: painel do reino (cartões com brasão para escolher,
população e recursos lado a lado), diplomacia (todas as ações visíveis, confirmação com custo de reputação,
propostas abertas num diálogo com detalhes, barra de reputação), carga (setas ±1, Shift ±10, Tab troca de lista,
balanço da troca), sala (estandarte, cartões de reino com "livre/ocupado", botões do lobby só no lobby, atalhos na
partida), botão da tela de título, indicador da sala (some fora de uma sala), barra de botões com aviso de
propostas novas e sugestão de embarque com brasão.

### v0.5 — Fundação: documentação e localização PT/EN ✅
**Documentação**: especificação original guardada (`especificacao/`), 16 módulos com requisitos, limitações
(L-01..L-12) e pesquisas abertas (P-01..P-05), `roadmap.md` até a 1.0, `decisoes.md`, `acompanhamento.md`.
**Localização**: `idioma.lua` com `L(chave, params)`, `M(chave, params)` (mensagem como dado) e `ler(msg)`;
catálogos `idiomas/pt.lua` e `idiomas/en.lua` (462 chaves, parâmetros, plural, chaves aninhadas). Nenhum texto
visível fixo nas telas. Avisos, erros e notícias viajam pela rede e ficam salvos como `{k, p}` — cada jogador lê
no próprio idioma; notícias em texto de saves antigos continuam aparecendo. Nomes de reinos, regiões, terrenos e
tipos traduzidos pelos catálogos; mapa e estandarte gerados um arquivo por idioma. Seletor de idioma na tela de
título, na sala e no painel (preferência em `preferencias.json`, vale para todos os mundos; a tela reabre já
traduzida). `ferramentas/verificar_idiomas.py` confere catálogos, chaves usadas e textos fixos.
**Correções achadas na conferência**: botões criados sem `frame` dividiam a mesma tabela do ATTRS (posicionar um
movia os outros); variável local `L` no mapa escondia a função de tradução; "Ações com nil" na diplomacia sem
reino escolhido; botão "Minha capital" com largura fixa. Novo teste de fumaça abre todas as telas nos dois idiomas.

### v0.6 — Pesquisa técnica II ✅
Respostas em `pesquisa.md` (Fase 2), protótipos em `prototipos/fase2/`.
**P-01 embarque automático — sim, com ressalvas:** título → mundo → "Fortaleza" → local → avisos → "Jogar agora"
conduzidos por **clique simulado** (`gps.mouse_*` + `_MOUSE_L`; teclado simulado é ignorado nas telas novas);
fortaleza criada no quadrado escolhido. **P-03 raças — sim, com ressalvas:** fortaleza de **elfos** criada
(civ inserida na lista de origem e escolhida pela tela do DF); a entidade élfica vem sem reações, picareta e
comida → cada reino terá entidade RAW própria + complemento em tempo de jogo. **P-04 reações em jogo — sim:**
tirar uma reação da lista da entidade some com ela do menu da oficina na hora. **P-02 criador de unidades —
não por ora:** `create-unit` segue quebrado; plano B D-19 até a v0.12. **P-05 online sem servidor — sim, com
ressalvas:** código de convite, migração de host (tokens só como hash) e área de transferência testados; UPnP
pelo Windows responde; teste real adiado para a v0.16 (D-23).
**Correção:** a caixa "sugestão de embarque" cobria os avisos e o "Confirmar" do DF — foi para o canto inferior.

### v0.7 — Reino estratégico, regras da partida, modo offline e rede local ✅
Primeira versão jogável **sozinho contra a IA** e em **rede local**. **Regras** (`regras.lua`): modo, duração
(1–10 anos), dificuldade e agressividade da IA, reinos participantes, limite de jogadores, pesos da pontuação;
tela **"Nova partida"** (Jogar sozinho / Criar partida em rede local), regras visíveis no lobby e editáveis pelo
host. **Offline**: a mesma sala, em memória (`ServidorLocal`/`ConexaoLocal`), sem porta, sem "pronto" e sem pausa
por falta de jogadores. **Economia estratégica** (`simulacao.lua`): modelo de reino comum a humanos (censo) e IA
(população por função, estoques, produção e consumo por dia, migrantes, fome), renda mensal das regiões
controladas — para o humano, em itens de verdade no depósito. **IA** (`ia.lua`, `partida.lua`): age pelos mesmos
handlers da sala; propõe trocas pelo que falta, paz, passagem e aliança, avalia propostas por valor e
necessidade, responde pela diplomacia do humano ausente e registra cada decisão com motivo legível. Mercadorias
da IA viram itens reais (catálogo de 14 categorias, bebida em barril; valores calibrados com `getValue`).
**Acordos comerciais** de 3/6/12 meses com parcelas automáticas (o cliente retira e envia sozinho). **Fim por
tempo** com placar 0–100 por categoria (população, riqueza, território, militar, economia), histórico mensal e
tela de placar (ranking, evolução, decisões da IA para o host), que abre sozinha no fim.
**Testado**: 63 testes (10 anos só com IAs sem valores inválidos; partida offline acelerada; catálogo criado na
fortaleza), roteiro offline e LAN com jogador falso (registrado em `acompanhamento.md`).
**Correções do roteiro:** riqueza do DF defasada → soma de `getValue`; ids de eventos repetidos entre salas
faziam a fortaleza ignorar a renda (registro agora por partida); `deploy.sh` atômico (o título lia arquivos pela
metade); placar recalculado a cada censo; "1º" ilegível com o dfint.

### v0.8 — Início direto ✅
Do título à fortaleza escolhendo **só o reino**, offline e em rede local. **Entidades RAW por reino**
(`TM_EREBOR/GONDOR/LOTHLORIEN/MORDOR`, geradas por `ferramentas/gerar_entidades.py` dos RAWs instalados): a base
de fortaleza vem da entidade anã; raça, língua, biomas, ética, equipamento e cultivo vêm do povo; cerco e roubo
nativos foram retirados (a guerra é do mod). **Mundo**: procedural, com mínimos de montanha, floresta, planície
e terra maligna no gerador para garantir o terreno de cada reino (D-24); se faltar civilização, é descartado e
gerado outro (até 3). **Locais** escolhidos juntos para os 4 reinos, separados e iguais em todos os computadores.
**Condutor** (`condutor.lua`, puro + `inicio.lua`): título → mundo → fortaleza → civilização → local → avisos →
"Jogar agora" por clique simulado, por baixo de uma tela de progresso com a ficha do reino; erro com plano B.
**Expedição** do reino (complemento + bebida/sementes/picareta que faltarem), **ficha** completa (RAC-01),
quadrado do DF ↔ região do mapa estratégico no painel (MUN-06). Na sala: "Ir para a fortaleza", início da
partida leva direto à fortaleza, "Gerar mundo" no host. Mundo baixado com o DF aberto é achado sem reiniciar.
**Testado**: 72 testes; os 4 reinos chegaram à fortaleza com a raça certa (anões, humanos, elfos, goblins);
roteiro offline e LAN com jogador falso (registrado em `acompanhamento.md`).
**Correções do roteiro:** rejeição BAD_FARMER do gerador; preset detalhado sobrescrevia os parâmetros; Erebor
faltava (poucas civilizações); a tela de progresso travava a exportação do mundo; elfos sem bebida/sementes;
estado "pronto" do gerador sobrando da geração anterior; clique de volta ao menu perdido.

### v0.9 — Guerra I ✅
Exércitos de verdade contra reinos da IA (e humanos, pela camada estratégica). **`guerra.lua`** (puro e
determinístico): força por soldado (habilidade, arma, armadura, ferimento), defesa da região (guarnição, civis na
capital, terreno, fortificação), rota que respeita passagem (GUE-14, DIP-08), marcha diária com estação, fome e
eventos de jornada, batalha em rodadas com postura e condição de recuo, saque pela capacidade, conquista,
devastação, capital tomada elimina o reino, volta com sobreviventes e saque, revoltas e aliados que abandonam
quem tem má fama (DIP-10). **No DF:** os soldados escolhidos saem do mapa por descarga e voltam do mesmo jeito
(D-26); mortos voltam como cadáveres; suprimentos saem da fortaleza; pelo menos um adulto fica (D-27, L-14).
**Telas:** exército (ordens, estimativa dos batedores, quem marcha, exércitos em campo), relatórios, exércitos
no mapa, tratados de guerra. **Tratados (D-28):** ultimato com prazo de 7 dias, tributo, vassalagem, cessão e
chamado de aliados. **IA:** ataca quando a vantagem compensa, mobiliza em guerra, chama aliados, faz ultimatos e
avalia tratados pela razão de forças. Conquista total encerra a partida, com vassalos contando como submetidos
(VIT-02). **Testado:** 85 testes; roteiro no DF com marcha, batalha, recuo, cadáveres e relatório
(`acompanhamento.md`). **Correções do roteiro:** fortaleza vazia encerrava o jogo; volta sem ninguém no mapa;
bebida em barril não saía como suprimento; propostas de acordo perdiam os termos na sala.

### v0.10 — Raças e eventos ✅
Cada povo joga diferente. **`racas.lua`** (puro): cinco necessidades com peso por povo (comida, bebida, moradia,
saúde, organização) viram felicidade, moral e produtividade, com o **mesmo cálculo** para humano (censo: camas,
árvores derrubadas, estoques) e IA (modelo). Regras próprias: **anões** (bebida essencial, amor ao ouro, rancor),
**elfos** (desmatamento, beleza e música, vida longa, talans), **homens** (adaptáveis +15% de renda, comércio,
expansão) e **orcs** (hierarquia, sede de conquista, força e armas). Produtividade multiplica a produção da IA e a
renda de território; moral pesa na batalha (0,8–1,2); no DF a felicidade vira estresse/alívio diário e cada
árvore derrubada entristece os elfos (pensamento + estresse, via `eventful`). **`eventos.lua`** (puro): mina rara,
epidemia (síndrome `TM_PESTE` no RAW), invasão de criaturas (batalha contra a guarnição), disputa interna,
migração, desastres, descoberta, revolta e arma lendária — no modelo da IA e de verdade no DF do humano; 7 eventos
históricos da Terceira Era. Regras novas da partida: frequência dos eventos e Terceira Era. **Tela Povo**
(necessidades, regras da raça, efeitos passageiros, acontecimentos). **Testado:** 97 testes; roteiro no DF
(`acompanhamento.md`). **Correções:** invasões exterminavam um reino recém-criado (bando agora do tamanho da
defesa, baixas até 25%, 2 meses de carência); textos longos cortados na tela Povo.

### v0.11 — Tecnologias, IA completa e vitória completa ✅
**`tecnologias.lua`** (puro): árvore de 28 tecnologias — 12 comuns e 4 por povo, a última de cada povo é o
**legado** (vitória tecnológica). Pesquisa uma por vez, paga com itens de verdade (humano retira da fortaleza,
IA tira do modelo; recusa devolve os itens), exige estruturas, especialistas e adultos; efeitos permanentes em
bônus (agricultura, mineração, força, defesa, marcha, renda, pesquisa...), receitas do DF liberadas pela própria
lista de reações da entidade (P-04: aço, ligas, papel, sabão) e treino de habilidade dos especialistas.
**Especialização** (econômica, militar, cultural, científica). **Estruturas**: no humano, prédios do DF contados no
censo; na IA, obras com custo e dias. **IA completa**: personalidade por povo e situação, objetivo do mês, obras,
pesquisa, reação a exércitos inimigos (convoca, chama de volta, recua), reforço de aliados (objetivo "defender",
guarnição de 2 meses), colonização de regiões livres e ambição de conquista. **Vitória**: dominação, econômica e
tecnológica além de tempo e conquista (cada uma ligável); 10 categorias de pontuação com perfis de peso;
estatísticas e feitos; **placar com abas** (classificação e motivo do fim, pontos por categoria, estatísticas e
feitos, evolução, decisões da IA). Telas novas: **Tecnologias**; botão Colonizar no mapa; chamar de volta e
objetivo defender no Exército; regras novas na Nova partida. **Testado:** 106 testes; roteiro no DF
(`acompanhamento.md`). **Correções:** a IA chegava ao legado em 15 meses (dias ×3 e legado só com 14 tecnologias);
a IA nunca começava guerras (ultimato exigia vantagem que reinos equilibrados não têm, e vinha depois do
comércio).

### v0.12 — Guerra II: batalha dentro do DF ✅
**P-02 resolvida:** o DFHack 53.10-r2 tem `dfhack.units.create`; o mod cria invasores com raça, tropa,
habilidade e equipamento e os torna hostis (a flag de criatura agitada é o que faz o DF iniciar o combate).
**Batalha no DF** (GUE-07/08, D-36): exército humano ou da IA que chega à capital de um humano conectado vira
invasão (até 7 dias) ou cerco (até 28; resistir até o fim derruba a capital) no mapa dele; o cliente guia os
invasores até a fortaleza e mede a batalha a cada meio dia (`batalha_df.lua`); o resultado volta à sala e as baixas
do atacante caem nas unidades reais dele (voltam como cadáveres sem o equipamento, que fica com o defensor). Plano
B estratégico sem resultado no prazo ou sem caminho; aliados que guarnecem a capital lutam antes, diante dos
muros. **GUE-10 no DF:** capital devastada perde 3 oficinas. **Tropas próprias** (RAC-10, D-37, `tropas.lua`):
linha + elite por tecnologia (Guarda de Ferro, Guarda da Cidadela, Arqueiros de Lórien, Uruk-hai). Regra
"Ataque à fortaleza de um jogador" na Nova partida; linha da batalha no painel; tropas e relatório "no DF" no
Exército. **Testado:** 111 testes; partida offline no DF (Mordor contra Gondor, abaixo).

### v0.13 — Conteúdo e estruturas do mapa ✅
**Itens** (ITE-01..07, `itens.lua`): mithril nativo nas rochas profundas, ferro negro, prata fina; equipamentos
por povo (espada e arco élficos, machado anão, couraça de Gondor, elmo de Rohan, cimitarra orc) que, como o
material das armas, mudam a força do soldado na batalha; lembas e athelas (miruvor, bálsamo); 4 reações ligadas
a tecnologias (Forja Negra, Ligas e as novas Alquimia e Culinária de viagem) e ao povo; renda regional (mithril
de Moria/Erebor com Mineração profunda ou Túneis). **Artefatos** (ITE-03, D-38): Um Anel (força e moral, com
corrupção), Palantír (pesquisa e revela o tesouro escondido), Silmaril, Frasco de Galadriel (tecnologia de
Lórien), Andúril (fragmentos de Narsil + Metalurgia avançada) e Glamdring (contra Mordor); ficam num registro da
partida e viram peça obra-prima na fortaleza do humano; mudam de mãos no saque da capital e na eliminação.
**Estruturas do mapa** (MUN-07/08, D-39): históricas, tesouro escondido e procedurais (11 tipos × 3 variações),
com guardiões, saque, domínio, reconstrução, acampamentos que roubam renda e reocupação; **expedição** = exército
com objetivo próprio (D-40); a IA explora e reconstrói. Ícones no mapa (ART-05); tela **Tesouros**; nomes dos
itens do mod traduzidos (LOC-09). **Testado:** 113 testes; mundo novo no DF (`acompanhamento.md`).
**Correção antiga achada no roteiro:** o mapa não mostrava os exércitos em marcha (lia a partida no lugar errado).

### v0.14 — Interface do DF e resoluções ✅
**Inventário** (INT-06, `docs/inventario/`): 21 problemas das telas do DF em PT com prints antes/depois —
"Early Primavera", "Pop" virando "Estouro" sob os ícones, colunas grudadas na barra do topo, botões cortados,
cargos e "VACANT" sem tradução, plurais por sufixo, abas fora do dfint — e auditoria automática do dicionário
(`auditar_dfint.py`). **Dicionário complementar** (INT-07, D-42): entradas do mod (inclusive os nomes dos itens do
mod, RAW em inglês) + regras automáticas sobre o dicionário do jogador (espaços, marcas de cor, dois-pontos),
instalado e removido pela nova tela **Tradução do DF** (título e sala), com cópia de segurança e registro por
entrada; a mesma tela liga/desliga o dfint para jogar o mod em inglês (D-44). **Resoluções** (INT-02, INT-08,
D-43): verificador de layout que monta cada tela, item de lista, aba e overlay do mod nas grades de 1366×768,
1920×1080 e 2560×1080 em PT e EN — achou e a versão corrigiu cortes na Sala, Nova partida e Exército, o botão de
idioma empurrado no Painel e a área clicável gigante do "Ramo" em Tecnologias. Roteiro no DF nas 3 resoluções,
com e sem gráficos. **Correção antiga:** a partida offline esquecia o mundo ao reiniciar o DF. **Testado:** 121
testes.

### v0.15 — Arte das raças ✅
**Gráficos dos povos** (ART-02, D-45, D-46): `gerar_graficos.py` monta as camadas de anões, humanos, elfos e
orcs a partir do DF do jogador (sem copiar sprites) e acrescenta a **insígnia do reino** — cinto nas cores do brasão
com fivela de metal e o emblema no peito; na couraça de Gondor, a sobreveste negra com a Árvore Branca. O DF usa o
primeiro conjunto de camadas e os do mod vêm depois: o mod os põe na frente ao carregar o mapa. **Itens** (ART-04):
sprite próprio dos 7 itens do mod (o metal é recolorido pelo material) e os itens passam a aparecer vestidos e
empunhados — antes ficavam invisíveis no boneco. **Oficinas** (ART-03, D-47): uma por povo, no estilo da raça, com
3 estágios de construção, símbolos sem gráficos, receitas do povo e nome em PT. **Animações** (ART-06, D-48): o DF
só anima golpes; nas telas do mod o estandarte tremula, os brasões brilham, a flâmula do exército tremula no mapa e
uma luz corre pela rota. **Descartado:** uniformes por profissão nas cores do reino (o DF não usa essa paleta nos
colonos). **Testado:** 125 testes; roteiro no DF com os 4 povos, com e sem gráficos.

### v0.16 — Multiplayer online real (internet) ✅
**Convite** (MP-04, D-51): código curto `TM-XXXX-XXXX-X` com símbolo de conferência, que leva o endereço público do
host; quem entra cola o código (ou digita `IP:porta`) no campo único da sala. **Alcance sem servidor pago**
(MP-05/06, D-50): na tela nova **Conexão**, o host abre a porta pelo roteador com um script do Windows (UPnP), usa o
túnel gratuito bore ou abre a porta à mão e descobre o IP público; o mod lê o resultado e monta o convite.
**Validação no servidor** (MP-09, ECO-06, D-49): pela internet, a sala confere cada carga, pagamento e exército com o
que o jogador declarou ter, recusa ações repetidas (número crescente por jogador) e limita mensagens; artefatos não
saem por comércio. **Migração de host** (MP-07, D-52): os clientes guardam a cópia da sala; se o host cair, um
deles assume e os outros entram no código novo com o mesmo reino. **Verificador de layout** ganhou o problema
"texto sobreposto". **Testado:** 129 testes; roteiro de rede com conexões reais (código, cópia, recusa de carga,
migração e volta pelo token). Falta a partida entre 2 PCs em redes diferentes.

### v0.17 — Balanceamento ✅
**Simulador de balanceamento** (`ferramentas/balanceamento.sh`, fora do DF com um Lua 5.3; `terra-media/balanceamento`
dentro do DF): partidas só com IAs, sementes diferentes, resumo de vitórias, motivos, pontos por categoria e
trajetória ano a ano. Com ele: **Mordor passava fome** na IA (goblins não comem no DF) e crescia devagar — corrigido
no modelo, nas necessidades e no painel; **colonizar decidia tudo** (dominação sem batalhas) — nova regra comum
**Fronteiras** (D-53) e revoltas no império sobre-estendido; **vitória tecnológica** em 3,5 anos em quase toda
partida — pesquisa mais lenta e legado depois da árvore inteira (D-54); **coalizão** contra quem está perto de vencer,
com o legado anunciado a todos (D-55); **estoques** inflavam riqueza, economia e militar ao mesmo tempo e colonizar
contava duas vezes (D-56). Resultado (40 partidas por cenário, 5 anos): cada povo vence de 12% a 48% das partidas em
pacífico, normal e agressivo, com médias de pontos a ~5 pontos umas das outras. **Testado:** 132 testes no DF,
`verificar-telas` 190 combinações sem problema.

### v1.0 — Lançamento ✅
**Pacote** (`ferramentas/empacotar.sh` → `dist/terra-media.zip`): pasta `terra_media` pronta para `mods/`, com os
gráficos, LEIA-ME/README e licença; confere versão do `info.txt` × protocolo, imagens citadas pelos gráficos e os
catálogos. **Versão 1.0.0** no `info.txt` (autor, descrição) e no protocolo da sala. **Licença MIT** (D-57).
**README** em PT e EN. **Site** do mod no GitHub Pages (`site/`, gerado por `ferramentas/gerar_site.py`, publicado
pelo workflow `site.yml`): início com os quatro reinos e o botão de baixar, instalar, como jogar (guia completo),
multiplayer e ajuda (problemas comuns, limitações, como relatar), em PT e EN, com tema claro/escuro e conferido no
celular. Catálogo: a desvantagem de Lothlórien mostrava "(v0.10)" ao jogador.

### Próximas versões
Ver `roadmap.md`.

## 4. Estrutura do repositório

```
mod/                          # pasta que vai para Dwarf Fortress/mods/
  info.txt
  objects/                    # RAWs (criaturas, entidades, materiais...)
  scripts_modactive/          # Lua carregado quando o mod está ativo no save
  scripts_modinstalled/       # Lua disponível sempre (lobby, criar mundo)
  arte/                       # PNGs gerados (mapa, moldura, marcadores, brasões); nome leva hash do conteúdo
  graphics/                   # gráficos do DF gerados por gerar_graficos.py (povos, itens, oficinas) — v0.15
docs/                         # documentação técnica
site/                         # site do mod (GitHub Pages) — v1.0
ferramentas/                  # scripts de dev (deploy, jogador falso, gerar_arte.py, gerar_graficos.py, verificar_idiomas.py)
```
