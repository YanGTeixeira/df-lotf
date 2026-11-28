# 09 — Interface (mod e DF)

## Objetivo
Interface coesa, legível e temática em todas as telas do mod e nas telas do DF afetadas pelo mod — inclusive as
quebradas pela tradução para o português.

## Estado atual (v0.4.1)
- Tema próprio (`tema.lua`): moldura, seções, botões com atalho e motivo quando desativados, diálogos,
  brasões, estandarte, cartões de reino. ✅
- Telas: painel do reino, mapa estratégico ilustrado, diplomacia, carga, sala, botão do título, indicador da
  sala, sugestão de embarque. ✅
- Telas do DF traduzidas pelo dfint com problemas (palavras cortadas, mistura PT/EN, ex.: "Early Primavera"). ❌

## Estado atual (v0.14)
- Inventário das telas do DF em PT: `docs/inventario/` (21 problemas, prints antes/depois). ✅
- Tela **Tradução do DF** (`terra-media/traducao-df`, no título e na sala): instala/remove o dicionário
  complementar (`mod/dfint/complemento_pt.csv` + regras automáticas) com cópia de segurança e registro por
  entrada; liga/desliga a tradução do dfint (DF em inglês quando o mod está em inglês). ✅
- **Verificador de layout** (`layout.lua`, `terra-media/verificar-telas`): monta cada tela do mod, cada item de
  lista, abas/variantes e overlays nas grades das resoluções-alvo, nos dois idiomas, e acusa texto cortado,
  widget fora da tela/do pai, deslocado pelo DFHack e botões sobrepostos; roda nos testes automáticos. ✅

## Requisitos
| ID | Requisito | Estado | Versão |
|---|---|---|---|
| INT-01 | Padrão visual único (tema) em todas as telas do mod | ✅ | 0.4.1 |
| INT-02 | Nenhum texto cortado/sobreposto em PT **e** EN, nas resoluções-alvo | ✅ (telas do mod; DF: L-17) | 0.14 |
| INT-03 | Ações sempre visíveis, desativadas com motivo (não escondidas) | ✅ | 0.4.1 |
| INT-04 | Navegação por teclado e mouse em todas as telas | 🟡 | contínuo |
| INT-05 | Seletor de idioma no menu principal (título) e nas configurações | ✅ | 0.5 |
| INT-06 | Inventário das telas do DF quebradas em PT (lista com prints) | ✅ | 0.14 |
| INT-07 | Correções para telas do DF: dicionário complementar do dfint e/ou overlays | ✅ (dicionário; abas: L-17) | 0.14 |
| INT-08 | Testes em resoluções 1920×1080, 2560×1080, 1366×768 e com/sem modo gráfico | ✅ | 0.14 |
| INT-09 | Telas novas (militar, tecnologias, fim de partida, regras, entrar com código) seguem o tema | ⏳ | por versão |

## Regras
- Toda tela nova entra em `terra-media/verificar-telas` (lista de telas, variantes e telas abertas de dentro de
  outra); o teste "layout" precisa passar.
- Botões lado a lado: `tema.enfileirar` (nunca colunas fixas); rótulo variável passa `rotulos` (largura do mais
  longo); a soma tem de caber na janela, senão o DFHack empurra o último por cima do vizinho.
- Telas novas usam `tema.Janela`, `tema.Secao`, `tema.Botao`, diálogos do tema.
- Todo texto exibido vem da localização (`L('chave')`, ver 10), nunca literal no código.
- Larguras pensadas para o texto mais longo entre os idiomas; usar `auto_width`/medição quando possível.

## Limitações
- **L-07 Tradução do DF.** As telas originais são traduzidas pelo dfint (dicionário externo instalado pelo
  jogador), não pelo mod. O mod não deve sobrescrever arquivos de outro programa sem consentimento.
  **Alternativa:** distribuir um **dicionário complementar** opcional com as correções (instalado por um
  comando do mod, com backup) e overlays nos pontos mais críticos. Larguras fixas de telas do DF não podem
  ser mudadas; nesses casos, abreviações no dicionário.
- O texto do DF sempre tem fundo opaco nas 16 cores; a fonte é CP437/CP850 (sem alguns caracteres).
