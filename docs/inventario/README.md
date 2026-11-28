# Inventário das telas do DF em português (INT-06)

> v0.14, 2026-11-28. DF 53.10 + DFHack 53.10-r2 + dfint (dicionário PT de 2026-02, 31.804 entradas).
> Conferido em 2560×1080 (tela cheia, gráficos), 1920×1080 (janela, gráficos) e 1366×768 (janela, ASCII).
> Auditoria automática do dicionário: [`auditoria-dfint.md`](auditoria-dfint.md) (`ferramentas/auditar_dfint.py`).

O DF é traduzido pelo **dfint** (programa à parte, L-07): ele troca cada texto pelo do dicionário
(`dfint-data/dictionary.csv`) quando o DF o copia para a tela. O mod corrige o que dá pelo **dicionário
complementar** (`mod/dfint/complemento_pt.csv` + regras automáticas, instalado pela tela "Tradução do DF") e
registra aqui o que não tem conserto por esse caminho.

## Problemas encontrados

| # | Tela | Problema | Causa | Correção | Estado |
|---|---|---|---|---|---|
| 1 | Barra do topo (data) | "Early Primavera", "Atrasado Verão", "MID" | `"Early "` sem tradução, `"Late "` = "Atrasado", `"Mid-"` = "MID" | complemento: "Início de", "Meados de", "Fim de" | ✅ |
| 2 | Barra do topo | "Esto☺o": rótulo coberto pelos ícones de humor | `"Pop"` (população) traduzido como "Estouro" | complemento: "Pop" | ✅ |
| 3 | Barra do topo | "ComidaBebidasSementesCarne" grudados | cada coluna tem a largura do rótulo em inglês + 2 | complemento: "Alim.", "Bebida", "Grãos", "Carne" | ✅ |
| 4 | Barra do topo | "outro" em minúscula | tradução | complemento: "Outro" | ✅ |
| 5 | Título | "Arena de teste de objetos" fora do centro do botão | o DF centraliza pelo texto em inglês | complemento: "Arena de objetos" | ✅ |
| 6 | Título | "Histories of Greed and Industry" | nome gerado do mundo (o dfint só traduz "Histories of") | — | limitação |
| 7 | Diálogos de ajuda (todas as telas) | "Não mostrar novamen" cortado | largura fixa | complemento: "Não mostrar mais" | ✅ |
| 8 | Informações (Criaturas, Tarefas, Locais, Trabalho, Ordens, Nobres, Objetos, Justiça) | **abas em inglês** ("Creatures", "Tasks", "Citizens"...) | o DF desenha as abas fora das funções que o dfint intercepta (as traduções existem no dicionário) | — | limitação (L-17) |
| 9 | Criaturas / Trabalho | cabeçalho "Gato" (era "Cat", categoria) | tradução ao pé da letra | complemento: "Tipo" | ✅ |
| 10 | Trabalho | "caminhões" (Haulers) | tradução | complemento: "Carregadores" | ✅ |
| 11 | Nobres | "Sheriff", "VACANT", "NEW" sem tradução | faltam no dicionário | complemento: "xerife", "VAGO", "NOVO" | ✅ |
| 12 | Nobres | " Hammerer", " Manager", " Broker" (em inglês, com espaço) e "Comandante da milíci" cortado | dicionário com o original + espaço; largura fixa | complemento: "martelador", "gerente", "corretor", "comandante militar" | ✅ em mundos novos (L-18) |
| 13 | Construir | "Military" sem tradução | falta no dicionário | complemento: "Militar" | ✅ |
| 14 | Mundo | botões "Centralizar no fo…", "Notícias e rumore…" cortados; "Missing citizens" | largura fixa; falta no dicionário | complemento: "Centralizar", "Notícias", "Desaparecidos" | ✅ |
| 15 | Estoques | "Arma de fogos", "Bebers" | o DF faz o plural pondo "s" no fim da tradução do singular (`weapon` = "arma de fogo") | complemento: "arma", "bebida" | ✅ |
| 16 | Estoques | "Armadilha para Animaiss", "Banco de Traçãoes" | plural por sufixo; o termo não vem só do dicionário | — | limitação (L-17) |
| 17 | Estoques e itens | "persimmon wood  carrinho de mão" (espaço duplo; madeira em inglês) | tradução com espaço no começo; nomes de material compostos pelo DF | regra automática (espaço); madeira: limitação | 🟡 |
| 18 | Várias | traduções com espaço a mais no começo/fim (espaço duplo, texto mais largo), espaço a menos (palavras grudadas), marcas de cor quebradas (`[C::7:0:0]`, `[C:6;0:0]`, `[C\:4\:0\:1]`), rótulos "Dono:" sem os dois-pontos | dicionário | regras automáticas: 4.753 entradas corrigidas na instalação | ✅ |
| 19 | Várias | 88 frases iguais ao inglês ("Charge ", "Extract ", "ogre"...), 11 em maiúsculas ("TERRITÓRIO", "LANÇAR!", " AEP") | dicionário | complemento (os que aparecem em telas de fortaleza) | 🟡 |
| 20 | Overlays do DFHack | "Ctrl+x: collapse all", "Click to configure civilian alert" | textos do DFHack, não do DF | — | fora do escopo |
| 21 | Itens do mod | nomes do RAW em inglês nas telas do DF (mithril, lembas, elven blade...) | RAW tem um idioma (L-08) | complemento: 31 nomes | ✅ |

## Prints
| Antes | Depois |
|---|---|
| ![](01-barra-topo-antes.png) | ![](02-barra-topo-depois.png) |
| ![](04-nobres-antes.png) | ![](05-nobres-depois.png) |
| ![](07-mundo-botoes-antes.png) | ![](08-mundo-botoes-depois.png) |
| ![](09-titulo-antes.png) | (título: "Arena de objetos" centralizado) |

Abas em inglês (limitação): ![](03-criaturas-abas.png) — plurais por sufixo: ![](06-estoques-plurais.png)

## Como refazer
1. `python3 ferramentas/auditar_dfint.py --md docs/inventario/auditoria-dfint.md` (antes e depois de instalar).
2. No DF, numa fortaleza de teste, abrir cada tela com `require('gui').simulateInput(dfhack.gui.getDFViewscreen(true), TECLA)`
   para `D_UNITLIST`, `D_JOBLIST`, `D_LABOR`, `D_ORDERS`, `D_NOBLES`, `D_STOCKS`, `D_BUILDING`, `D_SQUADS`,
   `D_WORLD`, `D_JUSTICE`, `D_LOCATIONS`, com e sem o complemento instalado (o dfint só relê o dicionário ao
   abrir o DF; nomes que vêm do RAW só mudam em mundos gerados depois da instalação).
