-- Balanceamento (v0.17): partidas só com IAs, resumo de vitórias e pontos por povo (ferramenta de desenvolvimento)
--[====[
terra-media/balanceamento
=========================
Roda partidas só com IAs (os quatro reinos pela mesma IA e regras) e imprime quem vence, por quê e como cada
povo termina. Ferramenta de desenvolvimento: fora do DF, ``ferramentas/balanceamento.sh`` faz o mesmo bem
mais rápido.

Uso:
    terra-media/balanceamento [partidas=6] [anos=5] [pacifica|normal|agressiva] [todas|tempo]
]====]

local balanco = reqscript('internal/terra-media/balanco')

local args = {...}
local res = balanco.rodar{partidas = tonumber(args[1]) or 6, anos = tonumber(args[2]) or 5,
                          agressividade = args[3] or 'normal', condicoes = args[4] or 'todas'}
for _, linha in ipairs(balanco.relatorio(res)) do print(linha) end
