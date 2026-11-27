-- Middle-earth: Realms of Dwarf Fortress — script de controle do mod
--@ module = true
--@ enable = true

--[====[
terra-media
===========
Controla o mod Terra-média: Reinos. Ativo automaticamente em fortalezas de mundos com o mod.

Uso:
    enable terra-media
    disable terra-media
    terra-media             -- mostra o estado
    terra-media censo       -- força um censo agora
]====]

local adaptador = reqscript('internal/terra-media/df_adaptador')
local censo = reqscript('internal/terra-media/censo')
local estado_mod = reqscript('internal/terra-media/estado')
local reinos = reqscript('internal/terra-media/reinos')
local multiplayer = reqscript('internal/terra-media/multiplayer')
local repeatUtil = require('repeat-util')

local CHAVE = 'terra-media'

estado = estado or nil

-- API de enable do DFHack
function isEnabled()
    return estado ~= nil and estado.ativo
end

function salvar()
    if estado then adaptador.salvar_dados(estado_mod.CHAVE, estado) end
end

function obter_estado()
    return estado
end

function obter_reino()
    return estado and estado.reino and reinos.obter(estado.reino) or nil
end

function escolher_reino(id)
    if not estado or not reinos.obter(id) then return false end
    estado_mod.escolher_reino(estado, id)
    atualizar_censo()
    return true
end

-- coleta dados do DF, resume e guarda no estado
function atualizar_censo()
    if not estado or not adaptador.jogo_carregado() then return nil end
    local bruto = adaptador.coletar()
    local resumo = censo.resumir(bruto, obter_reino())
    resumo.fortaleza = bruto.fortaleza
    estado_mod.registrar_censo(estado, resumo, bruto.tick)
    salvar()
    return resumo
end

local function ligar()
    repeatUtil.scheduleEvery(CHAVE, adaptador.TICKS_POR_DIA, 'ticks', atualizar_censo)
    atualizar_censo()
end

local function desligar()
    repeatUtil.cancel(CHAVE)
end

local function carregar()
    estado = estado_mod.normalizar(adaptador.ler_dados(estado_mod.CHAVE, nil))
    if not estado.reino then
        -- sugestão inicial pela raça; o jogador confirma no painel
        estado.sugestao = reinos.sugerir_por_raca(adaptador.info_fortaleza().raca)
    end
    if estado.ativo then ligar() end
    multiplayer.carregar()
end

dfhack.onStateChange[CHAVE] = function(sc)
    if sc == SC_MAP_UNLOADED then
        desligar()
        -- a sala continua ligada fora da fortaleza (tela de título); só o relógio para de andar
        estado = nil
        dfhack.onStateChange[CHAVE] = nil
        return
    end
    if sc == SC_MAP_LOADED and adaptador.jogo_carregado() then
        carregar()
    end
end

-- ao rodar com o mapa já carregado (ex.: recarregar durante o desenvolvimento)
if adaptador.jogo_carregado() and not estado then
    carregar()
end

if dfhack_flags.module then return end

if dfhack_flags.enable then
    if not adaptador.jogo_carregado() then qerror('Carregue uma fortaleza primeiro.') end
    if not estado then carregar() end
    estado.ativo = dfhack_flags.enable_state
    if estado.ativo then ligar() else desligar() end
    salvar()
    return
end

local args = {...}
if args[1] == 'censo' then
    local r = atualizar_censo()
    if not r then qerror('Nenhuma fortaleza carregada.') end
end

if not estado then
    print('Terra-media: nenhuma fortaleza carregada.')
    return
end
local r = obter_reino()
print(('Terra-media: %s | reino: %s'):format(estado.ativo and 'ativo' or 'inativo',
    r and dfhack.utf2df(r.nome) or ('nao escolhido (sugestao: ' .. tostring(estado.sugestao) .. ')')))
local c = estado.ultimo_censo
if c then
    print(('  populacao %d (soldados %d) | abastecimento ~%s dias | registros no historico: %d'):format(
        c.populacao.total, c.populacao.soldados, tostring(c.abastecimento_dias), #estado.historico))
end
