# Decisões

Registro das decisões de projeto e arquitetura. Novas decisões vão no fim, com data. Decisões substituídas
ficam riscadas com a referência da nova.

## Vigentes
| ID | Data | Decisão | Motivo |
|---|---|---|---|
| D-01 | 2026-11-26 | Cada jogador roda o próprio DF; a fortaleza dele **é** o reino | aproveita toda a simulação do DF |
| D-02 | 2026-11-26 | Rodadas só no lobby; depois tempo real em cada DF | o DF não é por turnos |
| D-03 | 2026-11-26 | Tudo dentro do jogo (telas do DFHack), sem app externo obrigatório | experiência única |
| D-04 | 2026-11-26 | Lua (DFHack) para o mod; RAW para conteúdo | única forma suportada |
| D-05 | 2026-11-26 | Período: Terceira Era (~3018) | Guerra do Anel |
| D-06 | 2026-11-26 | Alianças livres entre jogadores | liberdade estratégica |
| D-07 | 2026-11-26 | Sincronia por **janela por par de reinos** (15 dias em paz; tempo de marcha em guerra/trânsito) | relógios independentes |
| D-08 | 2026-11-26 | Interações entre reinos são **eventos datados** (data do remetente + marcha) | coerência temporal |
| D-09 | 2026-11-26 | Atacante dá ordens antes de partir; soldados reais saem da fortaleza; sobreviventes voltam | fidelidade |
| D-10 | 2026-11-26 | Só `df_adaptador.lua` toca em `df.*` | troca de versão do DF afeta um arquivo |
| D-11 | 2026-11-26 | Nunca comparar texto exibido (o dfint traduz em memória); usar ids/tokens | dfint |
| D-12 | 2026-11-26 | Mundo compartilhado é **transferido** pelo host (história não é determinística) | Fase 0 |
| D-13 | 2026-11-26 | Projeto de fãs, sem fins lucrativos; nada de mapas/arte oficiais | licença |
| D-14 | 2026-11-27 | Especificação de 2026-11-27 é a referência central (`especificacao/`) | pedido do autor |
| D-15 | 2026-11-27 | **Duas camadas**: DF (local, reinos humanos) + camada estratégica (todos os reinos) | L-03 |
| D-16 | 2026-11-27 | Reinos da IA são **simulados** na camada estratégica com as mesmas regras e custos, calibrados por dados reais; a IA age pela mesma API de ações do humano | L-03, IA-01 |
| D-17 | 2026-11-27 | Localização por chaves; PT padrão; mensagens de rede e notícias como chave + parâmetros | LOC-05 |
| D-18 | 2026-11-27 | Ordem do roadmap: fundação → pesquisa → offline/IA → online → início direto → guerra → raças → tecnologias → batalha no DF → conteúdo → interface DF → arte | dependências técnicas |
| D-19 | 2026-11-27 | Batalha contra reino da IA/ausente é **estratégica com consequências reais**; batalha dentro do DF só entre humanos presentes | L-03, L-05 |
| D-20 | 2026-11-27 | **Online sem servidor pago**: a sala roda no PC do host (como hoje). Para quem está atrás de NAT, em ordem: abrir a porta automaticamente (UPnP) se der; senão um **serviço gratuito de túnel TCP** rodando no PC do host; por último, porta aberta à mão. O código de convite leva o endereço público. Para não depender só do host: **migração de host** (outro jogador assume a sala a partir do último estado) | autor (D-P1) |
| D-21 | 2026-11-27 | Arte **procedural**, gerada por ferramenta do repositório, seguindo o estilo da arte atual (pergaminho, bronze e ouro, brasões) | autor (D-P2) |
| D-23 | 2026-11-27 | Prioridade: **offline e rede local** primeiro; internet real (convite, sem abrir porta, migração de host) vira a v0.16, antes do balanceamento. Roadmap renumerado (antiga 0.9 → 0.8 ... antiga 0.16 → 0.15) | autor |
| D-24 | 2026-11-27 | Mundo da partida **procedural**, só com o terreno dos assentamentos garantido (mínimos de montanha, floresta, planície e terra maligna no gerador); os 4 locais são escolhidos juntos. Geografia fiel da Terra-média fica para o pós-1.0 (MUN-09) | autor (v0.8) |
| D-25 | 2026-11-27 | Entidades dos reinos = mecânica de fortaleza da entidade anã + raça/cultura do povo, geradas dos RAWs instalados; **sem agressão nativa** do DF (cerco, roubo, emboscada): guerra só pelo mod | GUE-*, P-03 |
| D-26 | 2026-11-27 | Soldados que marcham **saem do mapa por descarga** (unidade inativa, fora da lista ativa, posição -30000, com o que carrega) e voltam do mesmo jeito; mortos na campanha voltam como cadáveres. Sair a pé pela borda não funciona para cidadãos | GUE-02, P-02 (spike v0.9) |
| D-27 | 2026-11-27 | **Guarnição mínima**: pelo menos um adulto fica na fortaleza. Sem ninguém no mapa o DF para o tempo e encerra a fortaleza ("Seu assentamento desmoronou") | GUE-02, L-14 |
| D-28 | 2026-11-27 | Tratados de guerra como propostas da diplomacia: ultimato recusado (ou sem resposta em 7 dias) vira guerra **sem custo** para quem exigiu; tributo, vassalagem e cessão aceitos em guerra trazem a paz; vassalo de reino vivo conta como **submetido** na conquista total; aliado que recusa chamado perde reputação | DIP-05..07, VIT-02 |
| D-29 | 2026-11-27 | **Bem-estar por raça** na camada estratégica, com o mesmo cálculo para humano (censo: camas, árvores derrubadas, estoques) e IA (modelo): necessidades com peso por povo → felicidade, moral e produtividade. Produtividade multiplica a produção da IA e a renda de território de todos; moral multiplica a força na batalha (0,8–1,2); no DF a felicidade vira estresse/alívio diário, **somado** às necessidades nativas do DF (não as substitui) | RAC-03..07, ECO-07 |
| D-30 | 2026-11-27 | **Eventos** com o mesmo efeito dos dois lados (modelo da IA / itens, doença, mortes, humor no DF); chance mensal por reino pela regra da partida, sem eventos nos 2 primeiros meses; invasão do tamanho da defesa do reino e baixas de no máximo 25% dos adultos; sorteio com semente própria. **Terceira Era**: 7 eventos em frações da duração da partida, ligados por padrão | PRO-06..08 |
| D-31 | 2026-11-27 | **Tecnologias**: árvore em dados (`tecnologias.lua`): 12 comuns + 4 por povo, a última de cada povo é o **legado** (vitória tecnológica). Pesquisa uma por vez, paga com **itens de verdade** (humano retira da fortaleza; IA tira do modelo; recusa devolve), exige estruturas, especialistas e adultos; efeitos permanentes em bônus estratégicos, receitas do DF (P-04: lista de reações da entidade, reaplicada a cada carga) e treino de habilidade. Especialização única e definitiva por reino (−25% de custo e dias no ramo + bônus próprio). Balanceamento: dias da tabela ×3 e legado só com 14 tecnologias feitas (IA chega ao legado no 4º ano) | PRO-01..05 |
| D-32 | 2026-11-27 | **Estruturas**: humano = prédios do DF contados no censo (lote de fazenda, oficinas, fundição, forja, depósito de comércio, estante, suportes de armas, estátua; muralha = 30 construções); IA = obras no modelo (custo + dias de trabalho). Mesmo bônus para os dois | PRO-03, IA-04 |
| D-33 | 2026-11-27 | **Colonização** de regiões livres vizinhas (30 comida, 20 madeira, 10 pedra; chega em ≥3 dias pela rota); **reforço**: exército com objetivo "defender" guarnece região própria (não a capital) ou de aliado por 2 meses, luta junto na defesa e divide as baixas; qualquer exército em marcha, cerco ou guarnição pode ser chamado de volta | IA-05..07, GUE-12 |
| D-34 | 2026-11-27 | **IA completa**: personalidade por povo (Erebor mercantil, Gondor guardiã, Lórien defensiva, Mordor expansionista) ajustada pela situação (acuado, líder); objetivo mensal (crescer, armar, expandir, pesquisar, atacar) com ruído pela dificuldade; percebe exércitos inimigos a caminho (antecipação pela dificuldade) e convoca, chama de volta ou recua; ambição de conquista: vizinho 25% mais fraco que não é aliado leva ao objetivo "atacar", com ultimato exigindo metade da vantagem e antes do comércio | IA-04..10, RAC-08 |
| D-35 | 2026-11-27 | **Vitória completa**: condições ligáveis (tempo, conquista, dominação = metade do mapa por 2 meses, econômica = riqueza ≥150 mil e 2,5× a do segundo por 6 meses, tecnológica = legado); 10 categorias de pontuação com **perfis de peso** (equilibrado, conquista, prosperidade, saber; personalizado só por regras salvas); estatísticas e **feitos** por reino; tela de encerramento com abas | VIT-03..06 |
| D-36 | 2026-11-27 | **Batalha dentro do DF** (v0.12): quando um exército (humano **ou IA**) ataca a **capital** de um humano conectado, a batalha acontece no DF dele — os soldados do atacante viram invasores criados pelo mod (raça, tropa, habilidade e equipamento reais) e o DF faz o combate. Ataque dura até 7 dias do defensor, cerco até 28 (resistir até o fim derruba a capital); fim por aniquilação, recuo (condição de recuo do atacante), defesa quebrada (70% dos adultos mortos) ou prazo. Baixas do defensor são as do DF; as do atacante, pelos soldados que morreram lá (voltam como cadáveres **sem** o equipamento, que fica no campo). Sem resultado no prazo (+10 dias) ou sem caminho até a fortaleza → batalha estratégica (plano B). Aliados guarnecendo a capital lutam antes, no estratégico. Regra da partida `batalha_df` (ligada). Substitui a parte "só entre humanos presentes" da D-19 | GUE-07, GUE-08, P-02 |
| D-37 | 2026-11-27 | **Tropas próprias** (RAC-10): cada reino tem uma tropa de linha e uma de elite liberada por tecnologia do povo (Guarda de Ferro/forja anã, Guarda da Cidadela, Arqueiros de Lórien/arcos élficos, Uruk-hai/forja negra). Com a tecnologia, os 30% mais fortes do exército viram elite (+15% de força, kit e habilidade da elite no DF); o mesmo para humano e IA | RAC-10 |
| D-38 | 2026-11-28 | **Artefatos únicos** são um registro da partida (dono, desde, fragmentos) — o efeito vale para humano e IA igual; na fortaleza do humano viram uma peça obra-prima criada pelo mod, fora do comércio, retirada quando o artefato muda de dono (saque da capital leva o mais valioso; reino eliminado entrega todos ao conquistador) | ITE-03 |
| D-39 | 2026-11-28 | **Estruturas do mapa** ficam na camada estratégica (não são sites do DF): geradas por partida com semente (7 históricas fixas, tesouro escondido, 9 procedurais, uma por região livre, nenhuma em capital); a estrutura dominada pertence ao **dono da região** (muda de mãos com ela); reconstrução paga com itens de verdade, como as tecnologias | MUN-07, MUN-08 |
| D-40 | 2026-11-28 | **Expedição** = exército com objetivo `expedicao` (mesma marcha, suprimentos, batalha estratégica e volta); soldados do humano saem e voltam de verdade com o saque e o artefato; território alheio só em guerra ou aliança; uma expedição por estrutura | MUN-08, GUE-* |
| D-41 | 2026-11-28 | **Material e equipamento contam na batalha**: a força do soldado é multiplicada pelo kit (média dos materiais, arma pesa 2; ferro = 1, mithril 1,6) + bônus dos equipamentos do povo (até +30%) | ITE-06 |
| D-42 | 2026-11-28 | **Dicionário complementar do dfint** é opcional e reversível: o jogador instala pela tela "Tradução do DF"; o mod guarda cópia do original e um registro por entrada (com a ocorrência, o dicionário tem chaves repetidas); remover devolve cada entrada ao que era sem desfazer mudanças do jogador em outras. O repositório só traz as entradas do mod; as correções do dicionário do jogador são **regras** (espaços, marcas de cor, dois-pontos), sem copiar o texto dele | INT-07, L-07 |
| D-43 | 2026-11-28 | **Resoluções-alvo = grades**: 1366×768 → 170×64; 1920×1080 → 240×90 (100%) ou 192×67 (escala); 2560×1080 → 320×90 ou 256×67. As telas do mod cabem na menor (170×64); o teste de layout monta todas as telas nas 5 grades em PT e EN | INT-02, INT-08 |
| D-44 | 2026-11-28 | Idioma do DF ≠ idioma do mod: o mod não traduz o DF; a tela "Tradução do DF" liga/desliga o dfint (`enable_translation`, vale ao reiniciar) para quem joga o mod em inglês | INT-05, L-07 |
| D-22 | 2026-11-27 | A 1.0 tem **4 reinos** (Erebor, Gondor, Lothlórien, Mordor), cada um com sua raça; cada jogador num reino diferente. Novos reinos ficam para depois da 1.0 | autor (D-P3) |

## Substituídas
| ID | Decisão antiga | Substituída por |
|---|---|---|
| D-A1 | "Guerra só por decisão do jogador que controla o reino atacante" | IA também declara guerra (IA-05); humanos continuam decidindo pelos seus reinos |
| D-A2 | "Se sobrar só 1 jogador conectado, o jogo pausa" | vale só para salas **online**; offline nunca pausa por isso (MP-03) |
| D-A3 | "2 a 4 jogadores; só inicia com no mínimo 2" | online: 2–4 humanos; offline: 1 humano + IAs (MP-02) |
| D-A4 | Idioma: "Português (código, docs e conteúdo)" | código e docs em PT; **conteúdo em PT e EN** (D-17) |

## Pendentes (precisam do autor)
Nenhuma. D-P1 → D-20, D-P2 → D-21, D-P3 → D-22 (respondidas em 2026-11-27).
