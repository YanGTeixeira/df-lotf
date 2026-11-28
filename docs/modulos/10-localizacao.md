# 10 — Localização (PT/EN)

## Objetivo
Suporte completo a **português (padrão)** e **inglês**, trocável no menu principal e nas configurações, com um
sistema que permita adicionar outros idiomas sem mexer no código.

## Requisitos
| ID | Requisito | Estado | Versão |
|---|---|---|---|
| LOC-01 | Catálogos por idioma (`idiomas/pt.lua`, `idiomas/en.lua`) com chaves; nenhum texto exibido fixo no código | ✅ | 0.5 |
| LOC-02 | PT é o padrão; chave faltando num idioma cai para PT (e é apontada nos testes) | ✅ | 0.5 |
| LOC-03 | Parâmetros nomeados (`{reino}`, `{dias}`) e plural simples | ✅ | 0.5 |
| LOC-04 | Troca de idioma na tela de título e no painel/sala, salva por jogador, sem reiniciar | ✅ | 0.5 |
| LOC-05 | Mensagens da rede (avisos, notícias, erros) viajam como **chave + parâmetros**; cada jogador lê no seu idioma | ✅ | 0.5 |
| LOC-06 | Dados traduzidos: reinos, regiões/terrenos, índices, recursos, tratados, eventos | ✅ | 0.5 |
| LOC-07 | Teste automático: mesmas chaves e mesmos parâmetros em todos os idiomas | ✅ | 0.5 |
| LOC-08 | Ferramenta que aponta textos literais em telas (lint) | ✅ | 0.5 |
| LOC-09 | Nomes de itens/materiais do mod (RAW) em PT e EN | ✅ nas telas do mod (`itens.nome_item`); no DF, o nome do RAW (EN) | 0.13 |
| LOC-10 | Telas conferidas em EN sem cortes | ✅ | 0.5 |

## Regras
- Nomes próprios de Tolkien seguem a forma usual de cada idioma (Lothlórien, Mordor; "Montanhas Sombrias" /
  "Misty Mountains").
- Chaves em português, agrupadas por tela/módulo: `painel.titulo`, `diplo.acao.guerra`, `aviso.caravana_chegou`.
- A conversão para a fonte do DF (`texto.t`) continua sendo o último passo: `L()` devolve texto já pronto.
- Mensagens guardadas no save (notícias) ficam como chave + parâmetros, para serem relidas no idioma atual.

## Limitações
- **L-08 RAWs têm um idioma só.** Nomes de criaturas/itens definidos em RAW são carregados uma vez por mundo.
  Alternativa: RAW em inglês (padrão do DF, o dfint traduz o que tiver no dicionário) + nomes PT nos dicionários
  do dfint / descrições do mod pela localização.
- A fonte do DF (CP437/CP850) não tem todos os caracteres; `texto.t` troca os que faltam.
