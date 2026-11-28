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
local idioma = reqscript('internal/terra-media/idioma')
local embarque = reqscript('internal/terra-media/embarque')
local racas = reqscript('internal/terra-media/racas')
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

-- onde a fortaleza fica no mundo do DF e a região correspondente do mapa estratégico (MUN-06)
local function registrar_local()
    local l = adaptador.local_fortaleza()
    if not l then return end
    l.regiao = embarque.regiao_do_quadrado(l.x, l.y, l.largura, l.altura)
    estado.local_df = l
end

-- fortaleza recém-criada pelo início direto (terra-media/inicio): reino da sala + complemento da expedição.
-- O complemento só é aplicado uma vez por fortaleza (fica marcado no save).
function aplicar_inicio(reino_id)
    if not estado then return false end
    if reino_id and reinos.obter(reino_id) then estado_mod.escolher_reino(estado, reino_id) end
    local criados, retirados = 0, 0
    if estado.reino and not estado.expedicao_aplicada then
        criados = adaptador.criar_itens(reinos.itens_expedicao(estado.reino))
            + adaptador.criar_itens(reinos.itens_faltando(estado.reino, adaptador.contar_essenciais()))
        retirados = adaptador.limitar_itens(reinos.LIMITES_EXPEDICAO)
        estado.expedicao_aplicada = true
    end
    registrar_local()
    salvar()
    atualizar_censo()
    return true, criados, retirados
end

-- árvores derrubadas nos últimos 28 dias (desmatamento, RAC-04)
local DIAS_CORTES = 28
local function cortes_recentes()
    local agora = adaptador.tick_absoluto() or 0
    local l = {}
    for _, t in ipairs(estado.cortes or {}) do
        if agora - t < DIAS_CORTES * adaptador.TICKS_POR_DIA then l[#l + 1] = t end
    end
    estado.cortes = l
    return #l
end

-- uma árvore caiu: elfos sofrem na hora (pensamento + estresse); todos os povos guardam a conta
local function arvore_derrubada()
    if not estado then return end
    estado.cortes = estado.cortes or {}
    table.insert(estado.cortes, adaptador.tick_absoluto() or 0)
    cortes_recentes()
    local regras = racas.povo(estado.reino).regras
    for _, id in ipairs(regras) do
        if id == 'desmatamento' then
            adaptador.afetar_humor(racas.ESTRESSE_CORTE, racas.HUMOR_CORTE.pensamento, racas.HUMOR_CORTE.emocao, 1)
            local dia = (adaptador.tick_absoluto() or 0) // adaptador.TICKS_POR_DIA
            if estado.aviso_corte_dia ~= dia then      -- um aviso por dia, no máximo
                estado.aviso_corte_dia = dia
                adaptador.anunciar(reqscript('internal/terra-media/texto').t(idioma.L('evento.arvore_elfos')), COLOR_LIGHTRED)
            end
        end
    end
end

-- bem-estar do reino (racas.lua): o da partida (com eventos e guerra), ou o calculado aqui sem sala
function bem_estar()
    if not estado or not estado.reino then return nil end
    local ok, mp = pcall(multiplayer.estado)
    local p = ok and mp and mp.sala and mp.sala.partida
    if p and p.bem and p.bem[estado.reino] then return p.bem[estado.reino], p end
    local c = estado.ultimo_censo
    if not c then return nil end
    return racas.avaliar({reino = estado.reino, pop = c.populacao, rec = c.recursos, moradia = c.camas,
                          arvores = c.arvores, regioes = 1, guerra = {}, efeitos = {}})
end

-- uma vez por dia: o humor dos cidadãos segue o bem-estar do povo (ECO-07)
local function humor_do_dia()
    local dia = (adaptador.tick_absoluto() or 0) // adaptador.TICKS_POR_DIA
    if estado.humor_dia == dia then return end
    estado.humor_dia = dia
    local bem = bem_estar()
    local d = racas.estresse_diario(bem)
    if d ~= 0 then adaptador.afetar_humor(d, nil, nil, 1) end
end

-- coleta dados do DF, resume e guarda no estado
function atualizar_censo()
    if not estado or not adaptador.jogo_carregado() then return nil end
    local bruto = adaptador.coletar()
    local resumo = censo.resumir(bruto, obter_reino())
    resumo.fortaleza = bruto.fortaleza
    resumo.camas = adaptador.contar_camas()
    resumo.arvores = cortes_recentes()
    resumo.estresse = adaptador.estresse_medio()
    resumo.estruturas = adaptador.contar_estruturas()     -- v0.11: prédios que contam como estruturas
    resumo.artefatos = adaptador.contar_artefatos()
    estado_mod.registrar_censo(estado, resumo, bruto.tick)
    salvar()
    pcall(multiplayer.informar_censo, resumo)    -- a sala usa para a IA, o placar e o histórico
    return resumo
end

local function ciclo_diario()
    atualizar_censo()
    if estado and estado.reino then pcall(humor_do_dia) end
end

local function ligar()
    repeatUtil.scheduleEvery(CHAVE, adaptador.TICKS_POR_DIA, 'ticks', ciclo_diario)
    pcall(adaptador.ouvir_cortes, CHAVE, arvore_derrubada)
    atualizar_censo()
end

local function desligar()
    repeatUtil.cancel(CHAVE)
    adaptador.parar_cortes(CHAVE)
end

local function carregar()
    estado = estado_mod.normalizar(adaptador.ler_dados(estado_mod.CHAVE, nil))
    if not estado.reino then
        -- reino pela entidade do mod (mundo gerado com o mod); senão, sugestão pela raça (o jogador confirma)
        local civ = adaptador.ler_tela().civ
        estado.sugestao = reinos.por_entidade(civ) or reinos.sugerir_por_raca(adaptador.info_fortaleza().raca)
    end
    registrar_local()
    if estado.ativo then ligar() end
    multiplayer.carregar()
    pcall(multiplayer.sincronizar_receitas, true)   -- os RAWs voltam ao original a cada carga do save (P-04)
    pcall(adaptador.priorizar_graficos)              -- v0.15 (D-45): gráficos dos povos do mod na frente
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
    if not adaptador.jogo_carregado() then qerror(dfhack.utf2df(idioma.L('erro.carregue_fortaleza'))) end
    if not estado then carregar() end
    estado.ativo = dfhack_flags.enable_state
    if estado.ativo then ligar() else desligar() end
    salvar()
    return
end

local args = {...}
if args[1] == 'censo' then
    local r = atualizar_censo()
    if not r then qerror(dfhack.utf2df(idioma.L('console.sem_fortaleza'))) end
end

if not estado then
    print(dfhack.utf2df(idioma.L('console.sem_fortaleza')))
    return
end
local r = obter_reino()
local L = idioma.L
print(dfhack.utf2df(L('console.estado', {estado = L(estado.ativo and 'console.ativo' or 'console.inativo'),
    reino = r and r.nome or L('console.sem_reino', {sugestao = tostring(estado.sugestao)})})))
local c = estado.ultimo_censo
if c then
    print(dfhack.utf2df(L('console.censo', {pop = c.populacao.total, soldados = c.populacao.soldados,
        dias = tostring(c.abastecimento_dias), historico = #estado.historico})))
end
