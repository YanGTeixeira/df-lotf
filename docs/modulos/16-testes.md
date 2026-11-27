# 16 — Testes

## Níveis
| Nível | Onde | O que cobre |
|---|---|---|
| Unitário (puro) | `terra-media/testes` dentro do DF (`dfhack-run.exe terra-media/testes`) | módulos puros: sala, mapa, diplomacia, mundo, idioma, simulação, IA, guerra, pontuação |
| Integração com o DF | testes que usam o adaptador numa fortaleza de teste (nunca salvar) | censo, caravanas, criação/retirada de itens, unidades |
| Rede | `ferramentas/jogador_falso.py` contra a sala real | protocolo, reconexão, sincronia, eventos, download do mundo |
| Interface | `dfhack-config/reabrir.sh <tela>` + prints em PT e EN | cortes, sobreposição, navegação |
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
