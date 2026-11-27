# 13 — Regras da partida e condições de vitória

## Objetivo
Cada partida tem regras definidas ao criar (duração em anos, condições de vitória, pesos), termina por conquista
total ou pelo tempo, e mostra uma tela de encerramento com classificação e estatísticas.

## Requisitos
| ID | Requisito | Estado | Versão |
|---|---|---|---|
| VIT-01 | Regras definidas ao criar a sala/partida offline: duração máxima (anos), reinos participantes, condições ativas, pesos | ✅ (v0.7; pesos padrão, edição na v0.12) | 0.7 |
| VIT-02 | Vitória imediata por **conquista total** (todos os outros derrotados) | ✅ (vassalos contam como submetidos, D-28) | 0.9 |
| VIT-03 | Ao fim do tempo: **pontuação** por recursos, população, territórios, tecnologias, estruturas, economia, força militar, conquistas, artefatos, estabilidade | 🟡 (v0.7: população, riqueza, território, militar, economia) | 0.7 (parcial) / 0.12 |
| VIT-04 | Pesos configuráveis com padrão balanceado (nenhuma estratégia única garante vitória) | ⏳ | 0.11 |
| VIT-05 | Condições: dominação militar, superioridade econômica, desenvolvimento tecnológico, pontuação geral | ⏳ | 0.11 |
| VIT-06 | Tela de encerramento: ranking, pontuação detalhada, conquistas, gráfico de evolução, estatísticas | 🟡 (v0.7: placar com ranking, categorias e evolução) | 0.7 (básica) / 0.12 |
| VIT-07 | Histórico mensal de cada reino guardado para os gráficos | ✅ (v0.7: mensal, até 20 anos, na sala) | 0.7 |
## Regras de negócio propostas
- Ano de partida = ano do DF do jogador **mais lento** (a sala já mede isso).
- Pontuação = Σ categoria × peso, cada categoria normalizada pelo maior valor entre os reinos (0–100).
- Reino derrotado = perdeu a capital e não tem exército; continua pontuando 0 nas categorias de crescimento.
