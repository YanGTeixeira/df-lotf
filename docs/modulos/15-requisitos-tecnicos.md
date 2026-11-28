# 15 — Requisitos técnicos e arquitetura

## Plataforma
| Item | Requisito |
|---|---|
| Jogo | Dwarf Fortress 53.x (validado 53.10; Steam, itch ou clássico) |
| Extensão | DFHack da mesma versão (validado 53.10-r2) — o mod só usa a API do DFHack |
| Tradução | Funciona com e sem dfint (CP437 sem dfint, CP850 com) |
| Linguagem | Lua 5.3 (DFHack); RAW para conteúdo; Python só em ferramentas de desenvolvimento |
| Rede | `plugins.luasocket` (TCP); JSON por linha; blocos binários para o mundo |

## Camadas e módulos
```
mod/scripts_modinstalled/internal/terra-media/
  df_adaptador.lua   ÚNICO acesso a df.* e arquivos (troca de versão do DF afeta só ele)
  idioma.lua         localização (L, idioma atual, catálogos)           [0.5]
  idiomas/pt.lua     catálogo PT (padrão)                               [0.5]
  idiomas/en.lua     catálogo EN                                        [0.5]
  texto.lua          UTF-8 → fonte do DF
  reinos.lua         dados dos reinos
  censo.lua          leitura da fortaleza → números
  estado.lua         estado do reino no save
  mapa.lua           mapa estratégico (regiões, marcha)
  diplomacia.lua     relações, tratados, caravanas, eventos
  sala.lua           lógica da sala (pura; roda no DF e, no futuro, no relay)
  protocolo.lua      mensagens
  rede.lua           TCP não bloqueante
  multiplayer.lua    host/cliente, relógio, sincronia
  mundo.lua          transferência do mundo
  embarque.lua       local de embarque
  tema.lua, mapa_arte.lua   interface
  [futuros] regras.lua, simulacao.lua, ia.lua, guerra.lua, tecnologia.lua, eventos.lua, pontuacao.lua
```
Regras de arquitetura:
1. Lógica nova vai em **módulo puro** (sem `df.*`), com testes em `testes.lua`.
2. Telas só chamam módulos; não guardam regra de negócio.
3. Todo texto exibido vem de `idioma.L` (LOC-01).
4. Mensagens de rede e notícias guardadas são **dados** (chave + parâmetros), nunca texto pronto.
5. A IA usa a mesma API de ações que um humano (IA-01).
6. Mudanças de protocolo sobem `VERSAO_MOD`; a sala recusa versões diferentes.

## Limitações
Lista consolidada (detalhes no módulo indicado):

| ID | Limitação | Alternativa | Módulo |
|---|---|---|---|
| L-01 | DF não cria fortaleza sem as telas de embarque | ✅ P-01: o mod conduz as telas por **clique simulado** (teclado é ignorado); posições dependem do tamanho da janela → conferir cada tela e cair no plano B (um clique "Embarcar"). v0.8: início direto completo; mundo baixado com o DF aberto é achado sem reiniciar; outras resoluções a testar (v0.14) | 03 |
| L-02 | Elfos/homens do DF não são jogáveis em fortaleza | ✅ P-03: civ de outra raça vira origem do embarque (fortaleza de elfos criada); a entidade vem incompleta (sem reações, picaretas, comida) → entidades RAW próprias por reino + complemento em tempo de jogo. v0.8: feito (`TM_*`, 4 raças jogáveis) | 02 |
| L-03 | Um DF = uma fortaleza; reinos da IA não têm fortaleza | simulação estratégica com as mesmas regras, calibrada por dados reais | 04, 05 |
| L-04 | Geografia da Terra-média no gerador | world painter (pós-1.0); hoje mapa estratégico abstrato | 03 |
| L-05 | `create-unit` quebrado no DF 53 (confirmado de novo na P-02) | ✅ v0.12: criador próprio sobre `dfhack.units.create` (DFHack 53.10-r2); plano B estratégico quando a criação falha | 07 |
| L-06 | Sem UDP/TLS; NAT bloqueia conexão direta | sala no PC do host + UPnP / túnel TCP gratuito / porta manual; migração de host (D-20) | 08 |
| L-07 | Telas do DF são traduzidas pelo dfint, não pelo mod | dicionário complementar opcional, instalado pela tela Tradução do DF (v0.14) | 09 |
| L-08 | RAW tem um idioma só | RAW em EN + dicionário dfint + descrições do mod | 10 |
| L-09 | Receitas em tempo de jogo | ✅ P-04: a lista de reações da entidade muda o menu das oficinas na hora; entidade é compartilhada por tipo (um RAW por reino) e a mudança precisa ser reaplicada ao carregar | 12 |
| L-10 | Sprites de qualidade exigem artista | arte procedural no estilo atual (D-21) | 14 |
| L-11 | `connect()` bloqueante (2–21 s) | espera crescente; contribuir connect não bloqueante ao DFHack | 08 |
| L-12 | Mudança em RAW só vale em mundo novo | mundo da partida sempre gerado com o mod ativo | 03 |
| L-13 | O Lua do DFHack não descobre o IP local da máquina (sem `popen`; o luasocket não expõe as interfaces) | a sala mostra a dica de rodar `ipconfig`; desde a v0.16 o script do roteador (`rede/abrir_porta.ps1`) também informa o IP local, que a sala passa a mostrar | 08 |
| L-17 | Unidades criadas só atacam com a flag de criatura agitada (nome "agitado(a)") e não seguem plano de cerco nativo | o mod guia os invasores até a fortaleza a cada meio dia; o combate é o do DF | 07 |
| L-14 | Sem nenhum cidadão no mapa o DF para o tempo e encerra a fortaleza | guarnição mínima: pelo menos um adulto fica (D-27) | 07 |
| L-15 | Onda de migrantes forçada (`timed_events` Migrants, igual ao `force Migrants` do DFHack) é aceita, mas o DF decide quantos vêm e pode mandar **ninguém** (testado numa fortaleza nova de elfos, 2026-11-27) | evento "migração" no humano avisa e tenta; o número real fica com o DF. Criar unidades depende do criador próprio (P-02, v0.12) | 12 |
| L-17 | Partes do DF não passam pelo dfint: abas das telas de informações ("Creatures", "Tasks"...) e plurais feitos por sufixo ("Armadilha para Animaiss", "Banco de Traçãoes"); o dfint só lê o dicionário ao abrir o DF | dicionário complementar corrige o que passa pelo dfint; o resto fica registrado em `docs/inventario/` | 09 |
| L-18 | Nomes que vêm do RAW (cargos, itens) são guardados no mundo já traduzidos quando ele é gerado | o dicionário complementar vale para mundos gerados depois da instalação | 09, 10 |
| L-16 | O DF 53 não tem pensamento de "árvore derrubada" | desmatamento élfico usa o pensamento `ArtDefacement` (tristeza) + estresse; tokens conferidos pelo adaptador (o que não existir vira só estresse) | 02 |
| L-19 | Camadas de criatura não têm condição por civilização; móveis e construções do DF não têm por raça; a paleta de roupa por profissão não é usada nos colonos; o DF só anima os golpes do combate | identidade por **povo** (D-45), insígnia (D-46), oficina própria por povo (D-47), animações nas telas do mod (D-48) | 14 |
| L-21 | A sala não vê a fortaleza dos clientes | validação por coerência com o que cada um declara (D-49); cliente modificado ainda pode declarar estoque falso | 04, 08 |
| L-22 | Sem servidor de encontro, o código novo depois da migração de host vai pelos jogadores | a sala avisa quem é o sucessor sugerido; o campo "Código novo" em Conexão (D-52) | 08 |
| L-23 | `luasocket` sem TLS nem UDP: tráfego em texto puro; NAT/CGNAT só se atravessa com porta aberta ou túnel | sem senhas na rede; túnel bore gratuito (serviço de terceiros) para CGNAT (D-50) | 08 |
| L-20 | O DF usa o primeiro conjunto de camadas de uma criatura e os mods vêm depois dos gráficos do DF | o mod reordena ao carregar o mapa (D-45); em mundos criados antes da v0.15 não há gráficos do mod (nada muda) | 14 |

## Pesquisas técnicas (Fase 2, versão 0.6) — respondidas em 2026-11-27, ver `pesquisa.md`
| ID | Pergunta | Bloqueia |
|---|---|---|
| P-01 | Dá para conduzir criação de mundo, escolha de local e preparação do embarque sem o jogador? | MUN-03..05 — **sim, com ressalvas** |
| P-02 | Criador de unidades no DF 53 (atributos, habilidades, equipamento); tirar soldados da fortaleza com segurança | GUE-02, GUE-07 — **não por ora** |
| P-03 | Entidade RAW de elfos/homens/orcs controlável no modo fortaleza; embarque com civ específica | RAC-02 — **sim, com ressalvas** |
| P-04 | Alterar reações/oficinas permitidas da entidade em tempo de jogo | PRO-03 — **sim** |
| P-05 | Online sem servidor pago (D-20): UPnP a partir do DFHack? túnel TCP gratuito que funcione com o luasocket? migração de host (outro jogador assume a sala com o último estado) | MP-05..07 — **sim, com ressalvas** |
