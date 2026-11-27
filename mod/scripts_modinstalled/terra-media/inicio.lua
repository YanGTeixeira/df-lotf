-- Início direto: do título à fortaleza escolhendo só o reino (Terra-média: Reinos)
--@ module = true

--[====[
terra-media/inicio
==================
Conduz as telas do DF sozinho (gerar ou carregar o mundo, escolher a civilização do reino, o local e embarcar),
por baixo de uma tela de progresso do mod. Normalmente é chamado pela sala ao começar a partida.

Uso:
    terra-media/inicio <reino> [pasta]     -- ex.: terra-media/inicio erebor   (sem pasta: gera um mundo novo)
    terra-media/inicio gerar               -- só gera um mundo com o mod e volta ao título
    terra-media/inicio parar
]====]

local gui = require('gui')
local widgets = require('gui.widgets')
local adaptador = reqscript('internal/terra-media/df_adaptador')
local condutor = reqscript('internal/terra-media/condutor')
local embarque = reqscript('internal/terra-media/embarque')
local reinos = reqscript('internal/terra-media/reinos')
local tema = reqscript('internal/terra-media/tema')
local texto = reqscript('internal/terra-media/texto')
local idioma = reqscript('internal/terra-media/idioma')

local t = texto.t
local L = idioma.L

-- estado do condutor em package.loaded: sobrevive ao recarregamento do script e à troca de mundo
local RT = package.loaded['terra-media/inicio-rt'] or {geracao = 0}
package.loaded['terra-media/inicio-rt'] = RT

INTERVALO = 40                 -- quadros entre um passo e outro (o DF precisa de tempo para reagir ao clique)
TEMPO_MAXIMO = 20 * 60         -- segundos (gerar o mundo leva ~1–2 min)
-- a tela do mod só fica por cima das telas em que o DF continua trabalhando embaixo dela; nas outras
-- (carregar/salvar mundo, tipo de jogo: NO_LOGIC_SCREENS do gui.lua) ela sai da frente
local TELAS_COM_PROGRESSO = {titulo = true, novo_mundo = true, ['local'] = true, preparacao = true}

function ativo() return RT.ativo == true end
function estado() return RT end

-- tela de progresso ---------------------------------------------------------------------------------

local LARGURA = 70

-- bioma, tecnologias e unidades iniciais do reino numa linha (RAC-01)
function ficha(r)
    local function nomes(prefixo, lista)
        local res = {}
        for _, id in ipairs(lista or {}) do res[#res + 1] = L(prefixo .. id) end
        return table.concat(res, ', ')
    end
    return L('inicio.ficha', {bioma = L('bioma.' .. tostring(r.bioma)), tecnologias = nomes('tecnologia.', r.tecnologias),
                              unidades = nomes('unidade.', r.unidades)})
end

JanelaInicio = defclass(JanelaInicio, tema.Janela)
JanelaInicio.ATTRS{frame = {w = LARGURA, h = 33}}

function JanelaInicio:init()
    local reino = RT.reino and reinos.obter(RT.reino)
    self.frame_title = t(L(reino and 'inicio.titulo' or 'inicio.titulo_mundo', {reino = reino and reino.nome or ''}))
    local vistas = {tema.Estandarte{frame = {t = 0, l = (LARGURA - 4 - 40) // 2}}}
    if reino then
        vistas[#vistas + 1] = tema.CartaoReino{frame = {t = 5, l = 0}, reino = RT.reino}
        vistas[#vistas + 1] = widgets.WrappedLabel{frame = {t = 5, l = 18, r = 0}, text_pen = COLOR_GREY,
            text_to_wrap = function()
                return t(reino.descricao .. '\n' .. L('inicio.vantagens', {texto = reino.vantagens}) .. '\n'
                         .. L('inicio.desvantagens', {texto = reino.desvantagens}) .. '\n' .. ficha(reino))
            end}
    end
    vistas[#vistas + 1] = tema.Secao{frame = {t = 17, l = 0, r = 0}, texto = L('inicio.etapas')}
    vistas[#vistas + 1] = widgets.Label{view_id = 'etapas', frame = {t = 18, l = 0, r = 0, h = 8},
                                        auto_height = false, text = ''}
    vistas[#vistas + 1] = widgets.Label{view_id = 'aviso', frame = {t = 26, l = 0, r = 0, h = 2},
                                        auto_height = false, text = ''}
    vistas[#vistas + 1] = tema.Botao{frame = {b = 0, l = 0}, key = 'LEAVESCREEN', label = L('inicio.cancelar'),
                                     on_activate = function() parar(true) end}
    self:addviews(vistas)
end

local function etapas_visiveis()
    local lista = {}
    for _, e in ipairs(condutor.ETAPAS) do
        local pula = (e == 'gerando' and not RT.gerar) or (e == 'recarregando' and not RT.recarregou)
            or (e == 'salvando_mundo' and RT.modo ~= 'gerar')
            or (RT.modo == 'gerar' and (e == 'civilizacao' or e == 'local' or e == 'embarcando'))
        if not pula then lista[#lista + 1] = e end
    end
    return lista
end

function JanelaInicio:onRenderBody(dc)
    local atual = RT.etapa or 'gerando'
    local partes, passou = {}, true
    local lista = etapas_visiveis()
    local i_atual = 1
    for i, e in ipairs(lista) do if e == atual then i_atual = i end end
    for i, e in ipairs(lista) do
        local marca, cor
        if i < i_atual then marca, cor = '+ ', COLOR_GREEN
        elseif i == i_atual then marca, cor = '> ', COLOR_YELLOW
        else marca, cor = '  ', COLOR_DARKGREY end
        partes[#partes + 1] = {marca .. L('inicio.etapa.' .. e), cor}
        partes[#partes + 1] = NEWLINE
    end
    self.subviews.etapas:setText(tema.tokens(partes))
    local seg = math.floor(adaptador.agora() - (RT.comeco or adaptador.agora()))
    local aviso = {{L('inicio.tempo', {s = seg}), COLOR_DARKGREY}}
    if RT.faltando and #RT.faltando > 0 then
        aviso[#aviso + 1] = NEWLINE
        aviso[#aviso + 1] = {L('inicio.civ_faltando', {n = #RT.faltando}), COLOR_YELLOW}
    end
    self.subviews.aviso:setText(tema.tokens(aviso))
end

TelaInicio = defclass(TelaInicio, gui.ZScreen)
TelaInicio.ATTRS{focus_path = 'terra-media/inicio', pass_mouse_clicks = false, pass_movement_keys = false,
                 defocusable = false}

function TelaInicio:init() self:addviews{JanelaInicio{}} end
function TelaInicio:onDismiss() if RT.view == self then RT.view = nil end end

local function mostrar_tela(visivel)
    if visivel then
        if not RT.view then
            RT.view = TelaInicio{}:show()
        elseif dfhack.gui.getCurViewscreen(true) ~= RT.view._native then
            RT.view:raise()
        end
    elseif RT.view then
        local v = RT.view
        RT.view = nil
        v:dismiss()
    end
end

-- execução das ações ---------------------------------------------------------------------------------

local function escolher_quadrado(c)
    local mundo = adaptador.coletar_mundo()
    if not mundo then return end
    -- escolha conjunta dos 4 assentamentos, sempre na mesma ordem: todos os jogadores calculam o mesmo
    -- resultado no mesmo mundo, então os reinos nunca caem no mesmo lugar
    local s = embarque.sugerir(mundo, reinos.ORDEM)[RT.reino]
    if s then c.o.quadrado = {x = s.x, y = s.y} end
end

local EXECUTAR = {
    clicar = function(a) adaptador.clicar(a.x, a.y) end,
    fechar_aviso = function() adaptador.fechar_aviso() end,
    ativar_mod = function() adaptador.ativar_mod_novo_mundo('terra_media') end,
    parametros = function(a)
        if not adaptador.preparar_parametros_mundo(a.parametros) then error('preset do mundo não encontrado') end
    end,
    restaurar_preset = function() adaptador.restaurar_preset() end,
    apagar_mundo = function(a)
        if not adaptador.apagar_mundo_gerado(a.pasta) then
            dfhack.printerr('terra-media/inicio: não apaguei o mundo descartado ' .. tostring(a.pasta))
        end
    end,
    menu_principal = function() adaptador.titulo_menu_principal() end,
    ir_quadrado = function(a) adaptador.ir_para_regiao_embarque(a.x, a.y) end,
    retangulo = function(a) adaptador.definir_retangulo_embarque(a.r.x1, a.r.y1, a.r.x2, a.r.y2) end,
    esperar = function() end,
}

local function concluir(a)
    RT.ativo = false
    mostrar_tela(false)
    if RT.modo == 'gerar' then
        if RT.ao_gerar then pcall(RT.ao_gerar, a.pasta) end
        tema.mensagem(L('inicio.titulo_mundo'), L('inicio.mundo_pronto', {pasta = tostring(a.pasta)}), COLOR_LIGHTGREEN)
        return
    end
    -- fortaleza rodando: reino, complemento da expedição, painel
    if RT.ao_concluir then pcall(RT.ao_concluir, a.pasta) end
    local ok, ctl = pcall(reqscript, 'terra-media')
    if ok and ctl and ctl.aplicar_inicio then
        local _, criados, retirados = ctl.aplicar_inicio(RT.reino)
        RT.resultado = {criados = criados, retirados = retirados, civ = a.civ, sem_civ = RT.sem_civ}
    end
    local r = reinos.obter(RT.reino)
    adaptador.anunciar(t(L('inicio.bem_vindo', {reino = r and r.nome or '?'})), COLOR_LIGHTGREEN)
    if RT.sem_civ then
        tema.mensagem(L('inicio.titulo', {reino = r and r.nome or '?'}), L('inicio.sem_civ_reino'), COLOR_YELLOW)
    end
    pcall(dfhack.run_script, 'terra-media/painel')
end

local function falhar(motivo)
    RT.ativo = false
    pcall(adaptador.restaurar_preset)
    RT.erro = motivo
    mostrar_tela(false)
    tema.mensagem(L('inicio.falhou_titulo'), L(motivo) .. '\n\n' .. L('inicio.plano_b'), COLOR_YELLOW)
end

local function passo(geracao)
    if geracao ~= RT.geracao or not RT.ativo then return end
    local c = RT.c
    if adaptador.agora() - RT.comeco > TEMPO_MAXIMO then return falhar('inicio.erro.tempo') end
    local ok, err = pcall(function()
        local tela = adaptador.ler_tela()
        if tela.tipo == 'local' and not c.o.quadrado then escolher_quadrado(c) end
        local a = condutor.decidir(c, tela)
        RT.etapa = a.etapa or RT.etapa
        RT.recarregou = RT.recarregou or c.recarregar or c.recarregou
        RT.faltando, RT.sem_civ = c.faltando, c.sem_civ
        for _, acao in ipairs(a.acoes) do
            if acao.tipo == 'fim' then return concluir(acao) end
            if acao.tipo == 'erro' then return falhar(acao.motivo) end
            EXECUTAR[acao.tipo](acao)
        end
        -- a tela do mod sai da frente quando o DF só trabalha no topo; senão, fica por cima
        mostrar_tela(RT.ativo and TELAS_COM_PROGRESSO[tela.tipo] == true)
    end)
    if not ok then
        dfhack.printerr('terra-media/inicio: ' .. tostring(err))
        return falhar('inicio.erro.interno')
    end
    if RT.ativo then dfhack.timeout(INTERVALO, 'frames', function() passo(geracao) end) end
end

-- API -------------------------------------------------------------------------------------------------

-- opcoes: {reino = 'erebor', pasta = 'region3' | nil, modo = 'jogar' | 'gerar', ao_gerar = function(pasta),
--          ao_concluir = function(pasta)}  (ao_concluir: fortaleza rodando; pasta = mundo usado)
function comecar(opcoes)
    if adaptador.jogo_carregado() and opcoes.modo ~= 'gerar' then
        return false, idioma.M('inicio.erro.fortaleza_aberta')
    end
    local r = opcoes.reino and reinos.obter(opcoes.reino)
    local necessarias = {}
    for _, id in ipairs(reinos.ORDEM) do necessarias[#necessarias + 1] = reinos.obter(id).entidade end
    RT.geracao = RT.geracao + 1
    RT.ativo, RT.erro, RT.resultado, RT.etapa = true, nil, nil, nil
    RT.reino, RT.modo, RT.ao_gerar = opcoes.reino, opcoes.modo or 'jogar', opcoes.ao_gerar
    RT.ao_concluir = opcoes.ao_concluir
    RT.gerar, RT.recarregou = not opcoes.pasta, false
    RT.comeco = adaptador.agora()
    RT.c = condutor.novo{modo = RT.modo, pasta = opcoes.pasta, civ = r and r.entidade, necessarias = necessarias}
    local g = RT.geracao
    dfhack.timeout(1, 'frames', function() passo(g) end)
    return true
end

function parar(pelo_jogador)
    RT.geracao = RT.geracao + 1
    RT.ativo = false
    mostrar_tela(false)
    if pelo_jogador then RT.erro = 'inicio.cancelado' end
end

if dfhack_flags.module then return end

local args = {...}
if args[1] == 'parar' then parar(true) return end
local ok, err
if args[1] == 'gerar' then
    ok, err = comecar{modo = 'gerar'}
else
    if not reinos.obter(args[1] or '') then qerror(dfhack.utf2df(L('inicio.uso'))) end
    ok, err = comecar{reino = args[1], pasta = args[2]}
end
if not ok then qerror(dfhack.utf2df(idioma.ler(err))) end
