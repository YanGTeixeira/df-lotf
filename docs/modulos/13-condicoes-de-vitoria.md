# 13 — Regras da partida e condições de vitória

## Objetivo
Cada partida tem regras definidas ao criar (duração em anos, condições de vitória, pesos), termina por conquista
total ou pelo tempo, e mostra uma tela de encerramento com classificação e estatísticas.

## Requisitos
| ID | Requisito | Estado | Versão |
|---|---|---|---|
| VIT-01 | Regras definidas ao criar a sala/partida offline: duração máxima (anos), reinos participantes, condições ativas, pesos | ✅ (v0.7; pesos padrão, edição na v0.12) | 0.7 |
| VIT-02 | Vitória imediata por **conquista total** (todos os outros derrotados) | ✅ (vassalos contam como submetidos, D-28) | 0.9 |
| VIT-03 | Ao fim do tempo: **pontuação** por recursos, população, territórios, tecnologias, estruturas, economia, força militar, conquistas, artefatos, estabilidade | ✅ (v0.11: 10 categorias) | 0.7 (parcial) / 0.12 |
| VIT-04 | Pesos configuráveis com padrão balanceado (nenhuma estratégia única garante vitória) | ✅ (v0.11: perfis de peso) | 0.11 |
| VIT-05 | Condições: dominação militar, superioridade econômica, desenvolvimento tecnológico, pontuação geral | ✅ (v0.11: tempo, conquista, dominação, econômica, tecnológica) | 0.11 |
| VIT-06 | Tela de encerramento: ranking, pontuação detalhada, conquistas, gráfico de evolução, estatísticas | ✅ (v0.11: placar com abas) | 0.7 (básica) / 0.12 |
| VIT-07 | Histórico mensal de cada reino guardado para os gráficos | ✅ (v0.7: mensal, até 20 anos, na sala) | 0.7 |
## Regras de negócio propostas
- Ano de partida = ano do DF do jogador **mais lento** (a sala já mede isso).
- Pontuação = Σ categoria × peso, cada categoria normalizada pelo maior valor entre os reinos (0–100).
- v0.11: 10 categorias (população, riqueza, território, militar, economia, tecnologia, estruturas, conquistas,
  artefatos, estabilidade); perfis de peso equilibrado, conquista, prosperidade e saber (somam 100).
- Condições (cada uma ligável na Nova partida; tempo ou conquista sempre fica ligada): **tempo**; **conquista**;
  **dominação** = metade das regiões do mapa por 3 meses (v0.17: eram 2); **econômica** = riqueza ≥ 150 mil e 2,5× a do segundo
  por 6 meses seguidos; **tecnológica** = concluir o legado do próprio povo. Todos são avisados quando alguém
  começa a contagem de dominação ou econômica e (v0.17) quando alguém começa o legado; a IA passa a mirar quem está
  perto de vencer (D-55).
- v0.17 (D-56): os índices militar e economia contam o estoque só até um teto por habitante (capacidade, não
  acúmulo); "conquistas" conta só o que se ganha lutando (colonizar já conta em território).
- Feitos (11): primeiro saber, reino de sábios, legado, conquistador, invicto, muralha viva, colonizador,
  construtor, próspero, populoso, lendário. Estatísticas por reino: batalhas, defesas, regiões conquistadas,
  perdidas e colonizadas, tecnologias, estruturas, artefatos, picos de população e riqueza.
- Reino derrotado = perdeu a capital e não tem exército; continua pontuando 0 nas categorias de crescimento.
