-- Placar da partida e encerramento (Terra-média: Reinos)
--@ module = true

--[====[
terra-media/placar
==================
Mostra a classificação da partida: pontuação por categoria, evolução mês a mês e, ao fim da partida, o
vencedor. O host também vê o registro das decisões da IA.
]====]

local gui = require('gui')
local widgets = require('gui.widgets')
local texto = reqscript('internal/terra-media/texto')
local reinos = reqscript('internal/terra-media/reinos')
local regras = reqscript('internal/terra-media/regras')
local tema = reqscript('internal/terra-media/tema')
local idioma = reqscript('internal/terra-media/idioma')

local t, num = texto.t, texto.numero
local L, ler = idioma.L, idioma.ler

local function mp() return reqscript('internal/terra-media/multiplayer') end

local LARGURA = 96
local RAMPA = ' .:-=+*#'      -- "gráfico" de uma linha (ASCII: funciona em qualquer fonte do DF)

-- ação do log da IA ('propor.troca', 'economia.migrantes'...) em texto do idioma atual
local VERBOS = {propor = true, aceitou = true, recusou = true, cancelou = true}
local TIPOS = {troca = true, acordo = true, paz = true, alianca = true, passagem = true}
local ACOES_SIMPLES = {falhou = true, erro = true, ['acordo.parcela'] = true, ['acordo.falhou'] = true,
                       ['economia.migrantes'] = true, ['economia.morte'] = true}

local function descrever_acao(acao)
    acao = tostring(acao or '')
    local verbo, tipo = acao:match('^(%a+)%.(%a+)$')
    if verbo and VERBOS[verbo] and TIPOS[tipo] then
        return L('ia.acao.' .. verbo, {tipo = '@ia.tipo.' .. tipo})
    end
    if ACOES_SIMPLES[acao] then return L('ia.acao.' .. acao) end
    if acao:find('^evento%.') then return L('ia.acao.evento') end
    return acao
end

local function nome_reino(id)
    local r = id and reinos.obter(id)
    return r and r.nome or tostring(id)
end

-- série de números -> texto de `largura` colunas, cada coluna é a média de um trecho
function grafico(serie, largura, maximo)
    if #serie == 0 then return '' end
    maximo = maximo or 0
    for _, v in ipairs(serie) do maximo = math.max(maximo, v) end
    local s = {}
    for i = 1, largura do
        local a = math.floor((i - 1) * #serie / largura) + 1
        local b = math.max(a, math.floor(i * #serie / largura))
        if a > #serie then break end
        local soma, n = 0, 0
        for k = a, math.min(b, #serie) do soma, n = soma + serie[k], n + 1 end
        local v = n > 0 and soma / n or 0
        local idx = maximo > 0 and math.floor(v / maximo * (#RAMPA - 1) + 0.5) + 1 or 1
        s[#s + 1] = RAMPA:sub(idx, idx)
    end
    return table.concat(s)
end

JanelaPlacar = defclass(JanelaPlacar, tema.Janela)
JanelaPlacar.ATTRS{frame = {w = LARGURA, h = 46}, resizable = true}

function JanelaPlacar:init()
    self.frame_title = t(L('placar.titulo'))
    self.contador = 0
    self.ver_log = false
    pcall(function() mp().pedir_historico() end)
    if mp().estado().papel == 'host' then pcall(function() mp().pedir_log_ia() end) end
    self:addviews{
        widgets.Label{view_id = 'cabecalho', frame = {t = 0, l = 0, r = 0, h = 3}, auto_height = false, text = ''},
        tema.Secao{frame = {t = 4, l = 0, r = 0}, texto = L('placar.classificacao')},
        widgets.Label{view_id = 'ranking', frame = {t = 5, l = 0, r = 0, h = 7}, auto_height = false, text = ''},
        tema.Secao{frame = {t = 13, l = 0, r = 0}, texto = function()
            return L(self.ver_log and 'placar.log_ia' or 'placar.evolucao')
        end},
        widgets.Label{view_id = 'corpo', frame = {t = 14, l = 0, r = 0, b = 2}, auto_height = false, text = ''},
        tema.Botao{frame = {b = 0, l = 0}, key = 'CUSTOM_L', label = L('placar.alternar_log'),
                   enabled = function() return mp().estado().papel == 'host' end,
                   motivo = function() return L('placar.so_host_log') end,
                   on_activate = function()
                       self.ver_log = not self.ver_log
                       pcall(function() mp().pedir_log_ia() end)
                       self:atualizar()
                   end},
        tema.Botao{frame = {b = 0, l = 30}, key = 'LEAVESCREEN', label = L('geral.fechar'),
                   on_activate = function() self.parent_view:dismiss() end},
    }
    self:atualizar()
end

function JanelaPlacar:atualizar()
    local e = mp().estado()
    local sala = e.sala
    local pt = sala and sala.partida
    if not (sala and pt) then
        self.subviews.cabecalho:setText(tema.tokens({{L('placar.sem_partida'), COLOR_YELLOW}}))
        self.subviews.ranking:setText('')
        self.subviews.corpo:setText('')
        return
    end
    -- cabeçalho: tempo da partida ou resultado
    local cab = {}
    if pt.resultado then
        local vs = {}
        for _, v in ipairs(pt.resultado.vencedores or {}) do vs[#vs + 1] = nome_reino(v) end
        cab[#cab + 1] = {text = t(L('placar.encerrada')), pen = COLOR_YELLOW}
        cab[#cab + 1] = NEWLINE
        cab[#cab + 1] = {text = t(L('placar.vencedor', {lista = table.concat(vs, ', '), n = #vs})), pen = COLOR_LIGHTGREEN}
    elseif pt.inicio_tick and pt.tick then
        local total = pt.fim_tick - pt.inicio_tick
        local passou = pt.tick - pt.inicio_tick
        local faltam = math.max(0, math.ceil((pt.fim_tick - pt.tick) / 1200))
        local n = math.floor(passou / math.max(1, total) * 40)
        cab[#cab + 1] = {text = t(L('placar.dia', {dia = pt.dia or 0, faltam = faltam})), pen = COLOR_WHITE}
        cab[#cab + 1] = NEWLINE
        cab[#cab + 1] = {text = ('='):rep(n), pen = COLOR_YELLOW}
        cab[#cab + 1] = {text = ('-'):rep(40 - n), pen = COLOR_DARKGREY}
    else
        cab[#cab + 1] = {text = t(L('placar.aguardando_inicio')), pen = COLOR_YELLOW}
    end
    self.subviews.cabecalho:setText(cab)

    -- ranking
    local rk = {}
    local cols = {}
    for _, c in ipairs(regras.CATEGORIAS) do cols[#cols + 1] = ('%-12s'):format(t(L('placar.cat.' .. c)):sub(1, 11)) end
    rk[#rk + 1] = {text = ('%-4s%-14s%-8s'):format('#', t(L('placar.col_reino')), t(L('placar.col_pontos')))
                       .. table.concat(cols), pen = COLOR_DARKGREY}
    rk[#rk + 1] = NEWLINE
    local donos = {}
    for _, j in ipairs(sala.jogadores or {}) do if j.reino then donos[j.reino] = j end end
    for _, l in ipairs(pt.placar or {}) do
        local eu = e.eu and e.eu.reino == l.reino
        rk[#rk + 1] = {text = ('%-4s'):format(t(L('placar.posicao', {n = l.posicao}))),
                       pen = l.posicao == 1 and COLOR_YELLOW or COLOR_WHITE}
        rk[#rk + 1] = {text = ('%-14s'):format(t(nome_reino(l.reino)) .. (eu and ' *' or '')), pen = tema.cor_reino(l.reino)}
        rk[#rk + 1] = {text = ('%-8s'):format(('%.1f'):format(l.total or 0)), pen = COLOR_WHITE}
        for _, c in ipairs(regras.CATEGORIAS) do
            rk[#rk + 1] = {text = ('%-12s'):format(tostring((l.categorias or {})[c] or 0)), pen = COLOR_GREY}
        end
        rk[#rk + 1] = {text = t(donos[l.reino] and '' or (' ' .. L('sala.est_ia'))), pen = COLOR_DARKGREY}
        rk[#rk + 1] = NEWLINE
    end
    if #(pt.placar or {}) == 0 then rk[#rk + 1] = {text = t(L('placar.sem_dados')), pen = COLOR_DARKGREY} end
    self.subviews.ranking:setText(rk)

    -- corpo: evolução (pontos por mês) ou log da IA
    local corpo = {}
    if self.ver_log then
        local log = mp().log_ia() or {}
        for k = #log, math.max(1, #log - 26), -1 do
            local x = log[k]
            corpo[#corpo + 1] = {text = ('%4d '):format(x.dia or 0), pen = COLOR_DARKGREY}
            corpo[#corpo + 1] = {text = ('%-11s'):format(t(nome_reino(x.reino))), pen = tema.cor_reino(x.reino)}
            corpo[#corpo + 1] = {text = ('%-20s'):format(t(descrever_acao(x.acao))):sub(1, 20) .. ' ', pen = COLOR_WHITE}
            local alvo = x.alvo and ('> ' .. nome_reino(x.alvo) .. ': ') or ''
            corpo[#corpo + 1] = {text = t(alvo .. ler(x.motivo)):sub(1, LARGURA - 42), pen = COLOR_GREY}
            corpo[#corpo + 1] = NEWLINE
        end
        if #log == 0 then corpo[#corpo + 1] = {text = t(L('placar.log_vazio')), pen = COLOR_DARKGREY} end
    else
        local hist = mp().historico() or {}
        local maximo = 0
        for _, h in pairs(hist) do for _, m in ipairs(h) do maximo = math.max(maximo, m.pontos or 0) end end
        for _, l in ipairs(pt.placar or {}) do
            local h = hist[l.reino] or {}
            local serie, pop, riq = {}, {}, {}
            for _, m in ipairs(h) do serie[#serie + 1] = m.pontos or 0 pop[#pop + 1] = m.pop or 0 riq[#riq + 1] = m.riqueza or 0 end
            corpo[#corpo + 1] = {text = ('%-12s'):format(t(nome_reino(l.reino))), pen = tema.cor_reino(l.reino)}
            corpo[#corpo + 1] = {text = '[' .. ('%-60s'):format(grafico(serie, 60, maximo)) .. ']', pen = COLOR_YELLOW}
            corpo[#corpo + 1] = NEWLINE
            local ultimo = h[#h] or {}
            corpo[#corpo + 1] = {text = t('            ' .. L('placar.linha_estat', {pop = ultimo.pop or 0,
                riqueza = num(ultimo.riqueza or 0), territorio = ultimo.territorio or 0, n = #h})), pen = COLOR_GREY}
            corpo[#corpo + 1] = NEWLINE
            corpo[#corpo + 1] = NEWLINE
        end
        if next(hist) == nil then corpo[#corpo + 1] = {text = t(L('placar.historico_vazio')), pen = COLOR_DARKGREY} end
    end
    self.subviews.corpo:setText(corpo)
end

function JanelaPlacar:onRenderBody(dc)
    self.contador = self.contador + 1
    if self.contador % 30 == 0 then self:atualizar() end
    if self.contador % 600 == 0 then
        pcall(function() mp().pedir_historico() end)
        if self.ver_log then pcall(function() mp().pedir_log_ia() end) end
    end
    JanelaPlacar.super.onRenderBody(self, dc)
end

TelaPlacar = defclass(TelaPlacar, gui.ZScreen)
TelaPlacar.ATTRS{focus_path = 'terra-media/placar'}
function TelaPlacar:init() self:addviews{JanelaPlacar{}} end
function TelaPlacar:onDismiss() view = nil end

if dfhack_flags.module then return end

view = view and view:raise() or TelaPlacar{}:show()
