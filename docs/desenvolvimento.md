# Desenvolvimento

## Estrutura do mod (`mod/`)
```
info.txt                                   metadados do mod (ID terra_media)
objects/                                   RAWs
scripts_modactive/                         carregado só em mundos com o mod ativo
  terra-media.lua                          script de controle (liga no carregamento do mapa, ciclo diário)
  terra-media/painel.lua                   painel do reino + botão "Reino" (overlay) no mapa
  terra-media/testes.lua                   testes automáticos (rodam dentro do DF)
  internal/terra-media/
    df_adaptador.lua                       ÚNICO arquivo que lê df.* — tudo sai como tabela Lua simples
    censo.lua                              resumo da fortaleza (puro: população, recursos, índices)
    reinos.lua                             dados dos 4 reinos (balanceamento)
    estado.lua                             estado salvo no save (puro)
    texto.lua                              UTF-8 -> fonte do DF (CP437 sem dfint, CP850 com dfint)
```

Regras:
- Código e textos em português. Strings exibidas na tela **sempre** passam por `texto.t()`.
- Só `df_adaptador.lua` toca em `df.*`. Lógica nova vai em módulos puros e ganha teste em `testes.lua`.
- Nunca comparar textos exibidos (o dfint traduz em memória) — use ids/tokens.

## Ciclo de trabalho
1. Editar em `mod/`.
2. `./ferramentas/deploy.sh` — copia para `%APPDATA%/Bay 12 Games/Dwarf Fortress/mods/terra_media` e
   para `data/installed_mods/terra_media*` (cópia usada por mundos já criados; scripts recarregam na hora).
3. No jogo (ou pelo WSL com `./dfhack-run.exe` na pasta do DF):
   - `terra-media/testes` — roda os testes
   - `terra-media` — estado; `terra-media censo` — censo imediato
   - `terra-media/painel` — abre o painel

Mudanças em RAWs (`objects/`) só valem em mundos novos.

## Cuidados
- **Saves do usuário**: o `quicksave` do DFHack dispara o *autosave* do DF, que grava nos slots
  `autosave 1/2` (compartilhados entre mundos). Antes de testar salvamento, faça backup das pastas de save
  que não são de teste.
- Mundo de teste com o mod: `region2` (fortaleza de teste nos slots de autosave).
