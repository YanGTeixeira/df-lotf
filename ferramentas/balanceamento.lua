-- Balanceamento (v0.17): roda partidas só com IAs fora do DF, com os módulos puros do mod, e resume o resultado.
--
-- Uso:  ferramentas/balanceamento.sh trajetoria [semente=1] [anos=10] [agressividade] [condicoes]
--       ferramentas/balanceamento.sh [partidas=40] [anos=10] [agressividade=normal|pacifica|agressiva|todas]
--                                     [condicoes=todas|tempo] [perfil=equilibrado]
-- O mesmo resumo roda dentro do DF com `terra-media/balanceamento` (menos partidas).
--
-- Cada partida usa sementes diferentes (eventos, revoltas/guerra, estruturas), então o resultado é estatístico.

local RAIZ = arg[0]:match('^(.*)/ferramentas/') or '.'
local SCRIPTS = RAIZ .. '/mod/scripts_modinstalled/'

-- reqscript do DFHack: script `--@ module = true` roda num ambiente próprio e as globais dele são o módulo
local carregados = {}
function reqscript(nome)
    if carregados[nome] then return carregados[nome] end
    if nome == 'internal/terra-media/df_adaptador' then
        local a = {pasta_estado = function() return '/nao/existe/' end, ler_json = function() return nil end,
                   gravar_json = function() end}
        carregados[nome] = a
        return a
    end
    local env = setmetatable({}, {__index = _G})
    carregados[nome] = env
    local f = assert(loadfile(SCRIPTS .. nome .. '.lua', 't', env))
    f()
    return env
end
dfhack = {items = {}}
package.preload.json = function()
    return {encode = function() return '{}' end, decode = function() return {} end}
end

local balanco = reqscript('internal/terra-media/balanco')

local function opcao(i, padrao) local v = arg[i] if v == nil or v == '' then return padrao end return v end
local n = tonumber(opcao(1, '40'))
local anos = tonumber(opcao(2, '10'))
local agr = opcao(3, 'normal')
local cond = opcao(4, 'todas')
local perfil = opcao(5, 'equilibrado')

if arg[1] == 'trajetoria' then
    for _, linha in ipairs(balanco.trajetoria({anos = tonumber(opcao(3, '10')), agressividade = opcao(4, 'normal'),
                                                condicoes = opcao(5, 'todas')}, tonumber(opcao(2, '1')))) do
        print(linha)
    end
    return
end
local lista = agr == 'todas' and {'pacifica', 'normal', 'agressiva'} or {agr}
local t0 = os.clock()
for _, a in ipairs(lista) do
    local res = balanco.rodar{partidas = n, anos = anos, agressividade = a, condicoes = cond, perfil = perfil}
    for _, linha in ipairs(balanco.relatorio(res)) do print(linha) end
    print('')
end
print(('(%.1f s)'):format(os.clock() - t0))
