# 16 — Testes

## Níveis
| Nível | Onde | O que cobre |
|---|---|---|
| Unitário (puro) | `terra-media/testes` dentro do DF (`dfhack-run.exe terra-media/testes`) | módulos puros: sala, mapa, diplomacia, mundo, idioma, simulação, IA, guerra, pontuação |
| Integração com o DF | testes que usam o adaptador numa fortaleza de teste (nunca salvar) | censo, caravanas, criação/retirada de itens, unidades |
| Rede | `ferramentas/jogador_falso.py` contra a sala real | protocolo, reconexão, sincronia, eventos, download do mundo |
| Interface | `terra-media/verificar-telas` (automático, nos testes) + prints no DF em 3 resoluções, com e sem gráficos | cortes, sobreposição, fora da tela, navegação |
| Simulação longa | partida offline acelerada com só IAs (0.7+) | estabilidade, balanceamento, vitória |
| Partida real | 2 PCs pela internet (0.8+) | experiência completa |

## Regras
- Cada versão só fecha com **todos** os testes automáticos passando e o roteiro manual da versão executado
  (registrado em `docs/acompanhamento.md`).
- Bug corrigido ganha teste.
- **Nunca salvar** a fortaleza de teste; backup dos saves do usuário antes de qualquer teste que possa salvar.
- Sair da sala e matar jogadores falsos ao terminar; apagar pastas criadas por teste.

## Testes por módulo
- Localização: mesmas chaves e parâmetros em todos os idiomas; nenhuma chave usada no código ausente no PT;
  lint de literais nas telas.
- IA: mundos sintéticos (estado de entrada → ação esperada); simulação de anos sem recursos negativos.
- Guerra: marcha (tempo por terreno), eventos com semente fixa, resolução determinística com semente.
- Vitória: pontuação com casos de empate, conquista total.

## Situação (v0.17)
- 132 testes no DF (3 novos: regras do balanceamento; IA, coalizão e revoltas; partidas só com IAs com pontos
  médios próximos). `verificar-telas`: 190 combinações sem problema.
- **Simulador de balanceamento**: `ferramentas/balanceamento.sh [partidas] [anos] [agressividade|todas] [todas|tempo]`
  roda partidas só com IAs num Lua 5.3 fora do DF (~1,5 s por partida de 10 anos) e imprime % de vitórias, motivo
  do fim, médias por povo e pontos por categoria; `balanceamento.sh trajetoria <semente>` mostra uma partida ano a
  ano. Dentro do DF: `terra-media/balanceamento`. Para comparar mudanças use 40 partidas por cenário (com 16 o
  ruído é de ±11 pontos percentuais).

## Situação (v0.15)
- **125 testes automáticos** com a fortaleza carregada (120 na tela de título). A v0.15 acrescentou: quadros das
  animações, marcadores animados no atlas, gráficos dos povos/itens/oficinas conferidos nos arquivos do mod
  instalado (paletas existentes, insígnias, cada item com sprite e desenho no boneco, oficina permitida só ao reino
  e ligada às receitas, sem colchete literal no RAW) e, com a fortaleza, os gráficos do mod na frente dos do DF.

## Situação (v0.14)
- **121 testes automáticos** com a fortaleza carregada (117 na tela de título). A v0.14 acrescentou: CSV do dfint
  (aspas, quebra de linha), regras automáticas do dicionário, instalar/remover com chaves repetidas e mudanças do
  jogador preservadas, e o **layout de todas as telas** (180 combinações: 13 telas + 3 abertas de dentro de outras,
  listas, abas e overlays × 5 grades × PT/EN; também com o modo gráfico desligado).

## Situação (v0.12)
- **111 testes automáticos** com a fortaleza carregada. A v0.12 acrescentou: tropas por reino e elite pela
  tecnologia; montar/avaliar/validar a batalha no DF; exército na capital de um humano espera o resultado, aplica
  as baixas pelas chaves, cerco no DF, plano B e reforços diante dos muros; sala com exército da IA virando invasão
  e o resultado voltando (repetido ignorado, regra desligada); no DF, invasores criados armados, hostis e retirados.

## Situação (v0.11)
- **106 testes automáticos** com a fortaleza carregada (102 sem fortaleza). A v0.11 acrescentou: árvore por povo,
  requisitos, custo, especialização, receitas e estruturas; obras da IA; pesquisa do humano paga com itens e
  devolução na recusa; especialização e pesquisa da IA pela personalidade; colonização; reforço (guarnição, recuo,
  fim da aliança); personalidades; vitórias por dominação, riqueza e tecnologia (e condição desligada); 10
  categorias, perfis e feitos; partida de 10 anos com tecnologias, obras, colonização e guerra sem valores
  inválidos; chaves geradas do catálogo; tela Tecnologias nos 2 idiomas.

## Situação (v0.10)
- **97 testes automáticos** com a fortaleza carregada (93 sem fortaleza). A v0.10 acrescentou: necessidades →
  felicidade/moral/produtividade para os 4 povos; 3–4 regras por povo, cada uma com efeito medido (anões sem
  bebida, ouro, rancor; elfos e desmatamento, beleza, vida longa, talans; homens e renda +15%, comércio, expansão;
  orcs e hierarquia, vitória/paz longa, armas); produtividade e natalidade na simulação; moral na batalha; sorteio
  de eventos determinístico com condições; efeito de cada evento no modelo da IA e no evento do DF do humano;
  partida de 2 anos com eventos frequentes e os 7 históricos (e com as regras desligadas, nada acontece);
  save/restaurar; tokens do catálogo gerados pelo código; tela Povo nos 2 idiomas; adaptador (estresse sobe e
  volta, camas, perdas).
- Roteiro no DF (2026-11-27, mundo novo de Lothlórien, sem salvar): árvore derrubada pelo jogo → pensamento
  triste e +6000 de estresse em cada elfo; mina, epidemia (síndrome `TM_PESTE` em 3 elfos), arma lendária
  (espada obra-prima), inundação, disputa e migração aplicadas pelo mesmo handler do cliente.

## Situação (v0.7)
- **63 testes automáticos** (`terra-media/testes`), todos passando com a fortaleza de teste carregada; sem
  fortaleza, os de integração são pulados.
- v0.7 acrescentou: regras (padrão e validação), simulação de 10 anos por reino, paridade humano × IA,
  mercadorias reais (retirar/receber/classificar/renda), pontuação com empates, IA em mundos sintéticos, rede em
  memória (offline), sala offline, humano negociando com a IA pela mesma API, acordos (parcelas, fim e quebra),
  IA respondendo pelo humano ausente, simulação longa de 10 anos só com IAs, partida offline completa acelerada
  e — na fortaleza — o catálogo da IA virando itens de verdade (chave, valor e recipiente conferidos).
- Jogador falso: `--ticks-por-segundo 100` faz a data dele andar sozinha (sem isso ele segura o relógio da
  partida, que segue o humano mais lento); ele também manda um censo falso a cada 10 s.
