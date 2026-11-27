# 06 — Diplomacia

## Objetivo
Reinos declaram guerra, fazem alianças, tratados e acordos comerciais, ameaçam e negociam — entre humanos,
entre humanos e IA e entre IAs.

## Estado atual (v0.4)
- Relações por par: paz/guerra; tratados de **aliança** e **passagem**. ✅
- Propostas: paz, aliança, passagem, troca (com depósito em garantia), presente. ✅
- Reputação 0–100 (começa em 50) com custos/ganhos por ação. ✅
- Tela de diplomacia com ações explicadas e confirmação com custo. ✅
- Batedores avisam o destino antes da chegada de caravanas. ✅

## Requisitos
| ID | Requisito | Estado | Versão |
|---|---|---|---|
| DIP-01 | Declarar guerra / propor paz | ✅ | 0.4 |
| DIP-02 | Alianças e passagem | ✅ | 0.4 |
| DIP-03 | Acordos comerciais (troca e presente) | ✅ | 0.4 |
| DIP-04 | **Acordos comerciais recorrentes** (ex.: X barras por mês) | ✅ (v0.7: 3/6/12 meses, parcelas automáticas) | 0.7 |
| DIP-05 | **Ameaças/ultimatos** (exigir tributo ou território sob pena de guerra) | ⏳ | 0.9 |
| DIP-06 | Tratados de tributo, vassalagem e cessão de território | ⏳ | 0.9 |
| DIP-07 | Aliados chamados à guerra (aceitar/recusar com custo de reputação) | ⏳ | 0.9 |
| DIP-08 | Passagem com efeito real em rotas de exércitos | ⏳ | 0.9 |
| DIP-09 | IA participa de toda a diplomacia (ver IA-03) | ✅ (v0.7) | 0.7 |
| DIP-10 | Consequências políticas de guerra (reputação, aliados abandonam, revoltas) | ⏳ | 0.9 |

## Regras de negócio (vigentes)
- Guerra contra aliado −25 de reputação; contra quem dá passagem −10; guerra −5; romper aliança −10;
  romper passagem −3; troca concluída +2; presente +1; paz +2.
- Declarar guerra desfaz tratados e propostas pendentes com aquele reino.
- Em guerra, a janela de sincronia do par cai para o tempo de marcha entre eles.

## Dependências
Economia (04) para avaliar trocas; Guerra (07) para ameaças e tributos; IA (05).
