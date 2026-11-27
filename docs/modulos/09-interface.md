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

## Requisitos
| ID | Requisito | Estado | Versão |
|---|---|---|---|
| INT-01 | Padrão visual único (tema) em todas as telas do mod | ✅ | 0.4.1 |
| INT-02 | Nenhum texto cortado/sobreposto em PT **e** EN, nas resoluções-alvo | 🟡 | 0.5 (EN) / 0.15 |
| INT-03 | Ações sempre visíveis, desativadas com motivo (não escondidas) | ✅ | 0.4.1 |
| INT-04 | Navegação por teclado e mouse em todas as telas | 🟡 | contínuo |
| INT-05 | Seletor de idioma no menu principal (título) e nas configurações | ✅ | 0.5 |
| INT-06 | Inventário das telas do DF quebradas em PT (lista com prints) | ⏳ | 0.15 |
| INT-07 | Correções para telas do DF: dicionário complementar do dfint e/ou overlays | ⏳ | 0.15 |
| INT-08 | Testes em resoluções 1920×1080, 2560×1080, 1366×768 e com/sem modo gráfico | 🟡 | 0.15 |
| INT-09 | Telas novas (militar, tecnologias, fim de partida, regras, entrar com código) seguem o tema | ⏳ | por versão |

## Regras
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
