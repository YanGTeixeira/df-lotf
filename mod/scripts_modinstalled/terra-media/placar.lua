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
local TIPOS = {troca = true, acordo = true, paz = true, alianca = true, passagem = true, ultimato = true,
               tributo = true, vassalagem = true, cessao = true, chamado = true}
local ACOES_SIMPLES = {falhou = true, erro = true, ['acordo.parcela'] = true, ['acordo.falhou'] = true,
                       ['economia.migrantes'] = true, ['economia.morte'] = true,
                       -- v0.11
                       construir = true, ameaca = true, objetivo = true, tecnologia = true, estrutura = true,
                       pesquisar = true, ocupar = true, especializar = true, recuar_exercito = true,
                       formar_exercito = true, eliminado = true, declarar_guerra = true, romper_tratado = true,
                       cancelar_acordo = true, enviar_caravana = true, sem_parceiro = true,
                       -- v0.13
                       reconstruir = true, expedicao = true}

function descrever_acao(acao)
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

-- abas da tela (VIT-06): classificação, pontos por categoria, estatísticas e feitos, evolução e log da IA
ABAS = {
    {id = 'classificacao', key = 'CUSTOM_C'},
    {id = 'pontos', key = 'CUSTOM_P'},
    {id = 'estatisticas', key = 'CUSTOM_S'},
    {id = 'evolucao', key = 'CUSTOM_E'},
    {id = 'log', key = 'CUSTOM_L'},
}

-- linhas da aba de estatísticas: campo de partida.estat
ESTATISTICAS = {'batalhas_v', 'batalhas_d', 'defesas_v', 'regioes_conquistadas', 'regioes_perdidas', 'regioes_max',
                'ocupadas', 'tecnologias', 'estruturas', 'artefatos', 'pico_pop', 'riqueza_max'}

JanelaPlacar = defclass(JanelaPlacar, tema.Janela)
JanelaPlacar.ATTRS{frame = {w = LARGURA, h = 46}, resizable = true}

function JanelaPlacar:init()
    self.frame_title = t(L('placar.titulo'))
    self.contador = 0
    self.aba = 'classificacao'
    pcall(function() mp().pedir_historico() end)
    if mp().estado().papel == 'host' then pcall(function() mp().pedir_log_ia() end) end
    local botoes, x = {}, 0
    for _, a in ipairs(ABAS) do
        local rot = L('placar.aba.' .. a.id)
        local w = #t(rot) + 5
        botoes[#botoes + 1] = tema.Botao{frame = {t = 0, l = x, w = w}, key = a.key, label = rot,
            cor = function() return self.aba == a.id and COLOR_YELLOW or COLOR_GREY end,
            enabled = a.id ~= 'log' and nil or function() return mp().estado().papel == 'host' end,
            motivo = a.id == 'log' and function() return L('placar.so_host_log') end or nil,
            on_activate = function()
                self.aba = a.id
                if a.id == 'log' then pcall(function() mp().pedir_log_ia() end) end
                if a.id == 'evolucao' then pcall(function() mp().pedir_historico() end) end
                self:atualizar()
            end}
        x = x + w + 1
    end
    self:addviews{
        widgets.Label{view_id = 'cabecalho', frame = {t = 0, l = 0, r = 0, h = 3}, auto_height = false, text = ''},
        widgets.Panel{frame = {t = 4, l = 0, r = 0, h = 1}, subviews = botoes},
        tema.Secao{frame = {t = 5, l = 0, r = 0}, texto = function() return L('placar.aba.' .. self.aba) end},
        widgets.Label{view_id = 'corpo', frame = {t = 6, l = 0, r = 0, b = 2}, auto_height = false, text = ''},
        tema.Botao{frame = {b = 0, l = 0}, key = 'LEAVESCREEN', label = L('geral.fechar'),
                   on_activate = function() self.parent_view:dismiss() end},
    }
    self:atualizar()
end

local function txt(tk, s, cor) tk[#tk + 1] = {text = t(s), pen = cor or COLOR_WHITE} end
local function nl(tk) tk[#tk + 1] = NEWLINE end

-- texto curto que cabe em `w` colunas (largura medida na fonte do DF), ainda em UTF-8: `txt` converte uma vez só
local function cortar(s, max)
    s = tostring(s)
    if #t(s) <= max then return s end
    local r = ''
    for ch in s:gmatch('[%z\1-\127\194-\244][\128-\191]*') do
        if #t(r .. ch) > max then break end
        r = r .. ch
    end
    return r
end
local function col(s, w) s = cortar(s, w - 1) return s .. (' '):rep(w - #t(s)) end
local function col_d(s, w) s = cortar(s, w - 1) return (' '):rep(w - 1 - #t(s)) .. s .. ' ' end

-- motivo do fim da partida em texto
function motivo_fim(res)
    local m = res and res.motivo or 'tempo'
    if m ~= 'tempo' and m ~= 'conquista' and m ~= 'dominacao' and m ~= 'economica' and m ~= 'tecnologica' then
        m = 'tempo'
    end
    return L('placar.motivo.' .. m)
end

function JanelaPlacar:cabecalho(pt)
    local cab = {}
    if pt.resultado then
        local vs = {}
        for _, v in ipairs(pt.resultado.vencedores or {}) do vs[#vs + 1] = nome_reino(v) end
        txt(cab, L('placar.encerrada'), COLOR_YELLOW)
        txt(cab, '  ' .. motivo_fim(pt.resultado), COLOR_GREY)
        nl(cab)
        txt(cab, L('placar.vencedor', {lista = table.concat(vs, ', '), n = #vs}), COLOR_LIGHTGREEN)
    elseif pt.inicio_tick and pt.tick then
        local total = pt.fim_tick - pt.inicio_tick
        local passou = pt.tick - pt.inicio_tick
        local faltam = math.max(0, math.ceil((pt.fim_tick - pt.tick) / 1200))
        local n = math.max(0, math.min(40, math.floor(passou / math.max(1, total) * 40)))
        txt(cab, L('placar.dia', {dia = pt.dia or 0, faltam = faltam}))
        nl(cab)
        cab[#cab + 1] = {text = ('='):rep(n), pen = COLOR_YELLOW}
        cab[#cab + 1] = {text = ('-'):rep(40 - n), pen = COLOR_DARKGREY}
        -- quem está perto de uma vitória antecipada
        local v = pt.vitoria or {}
        if v.dominacao then
            nl(cab)
            txt(cab, L('placar.ameaca_dominacao', {reino = nome_reino(v.dominacao.reino)}), COLOR_LIGHTRED)
        elseif v.economica then
            nl(cab)
            txt(cab, L('placar.ameaca_economica', {reino = nome_reino(v.economica.reino), n = v.economica.meses or 1}),
                COLOR_LIGHTRED)
        end
    else
        txt(cab, L('placar.aguardando_inicio'), COLOR_YELLOW)
    end
    return cab
end

-- classificação: posição, reino, pontos, tecnologias, regiões e feitos
function JanelaPlacar:aba_classificacao(e, sala, pt, tk)
    local donos = {}
    for _, j in ipairs(sala.jogadores or {}) do if j.reino then donos[j.reino] = j end end
    txt(tk, col('#', 5) .. col(L('placar.col_reino'), 16) .. col_d(L('placar.col_pontos'), 10)
            .. col_d(L('placar.col_tec'), 8) .. col_d(L('placar.col_estruturas'), 11)
            .. col_d(L('placar.col_feitos'), 9) .. '  ' .. L('placar.col_controle'), COLOR_DARKGREY)
    nl(tk)
    local tec, estr, feitos = pt.tec or {}, pt.estruturas or {}, pt.feitos or {}
    for _, l in ipairs(pt.placar or {}) do
        local eu = e.eu and e.eu.reino == l.reino
        local nf = 0
        for _ in pairs(feitos[l.reino] or {}) do nf = nf + 1 end
        local ne = 0
        for _, n in pairs(estr[l.reino] or {}) do ne = ne + (tonumber(n) or 0) end
        txt(tk, col(L('placar.posicao', {n = l.posicao}), 5), l.posicao == 1 and COLOR_YELLOW or COLOR_WHITE)
        txt(tk, col(nome_reino(l.reino) .. (eu and ' *' or ''), 16), tema.cor_reino(l.reino))
        txt(tk, col_d(('%.1f'):format(l.total or 0), 10))
        txt(tk, col_d((tec[l.reino] or {}).n or 0, 8), COLOR_GREY)
        txt(tk, col_d(ne, 11), COLOR_GREY)
        txt(tk, col_d(nf, 9), COLOR_GREY)
        txt(tk, '  ' .. L(donos[l.reino] and 'placar.humano' or 'sala.est_ia'), COLOR_DARKGREY)
        nl(tk)
    end
    if #(pt.placar or {}) == 0 then txt(tk, L('placar.sem_dados'), COLOR_DARKGREY) nl(tk) end
    nl(tk)
    -- condições de vitória da partida
    txt(tk, L('placar.condicoes'), COLOR_GREY)
    nl(tk)
    for _, c in ipairs(regras.CONDICOES) do
        local liga = regras.condicao(sala.regras, c)
        txt(tk, '  ' .. (liga and '[x] ' or '[ ] ') .. L('regras.cond.' .. c), liga and COLOR_WHITE or COLOR_DARKGREY)
        txt(tk, '  ' .. L('placar.cond_explica.' .. c), COLOR_DARKGREY)
        nl(tk)
    end
end

-- pontos: tabela vertical (categorias nas linhas, reinos nas colunas) com o peso de cada categoria
function JanelaPlacar:aba_pontos(e, sala, pt, tk)
    local placar = pt.placar or {}
    local W = math.max(10, math.min(14, (LARGURA - 30) // math.max(1, #placar)))
    txt(tk, col(L('placar.col_categoria'), 18) .. col_d(L('placar.col_peso'), 7), COLOR_DARKGREY)
    for _, l in ipairs(placar) do txt(tk, col_d(nome_reino(l.reino), W), tema.cor_reino(l.reino)) end
    nl(tk)
    local pesos = (sala.regras or {}).pesos or regras.PESOS_PADRAO
    for _, c in ipairs(regras.CATEGORIAS) do
        local melhor = 0
        for _, l in ipairs(placar) do melhor = math.max(melhor, (l.categorias or {})[c] or 0) end
        txt(tk, col(L('placar.cat.' .. c), 18), COLOR_GREY)
        txt(tk, col_d((pesos[c] or 0) .. '%', 7), COLOR_DARKGREY)
        for _, l in ipairs(placar) do
            local v = (l.categorias or {})[c] or 0
            txt(tk, col_d(v, W), (v > 0 and v == melhor) and COLOR_LIGHTGREEN or COLOR_WHITE)
        end
        nl(tk)
    end
    txt(tk, col(L('placar.col_total'), 25), COLOR_YELLOW)
    for _, l in ipairs(placar) do txt(tk, col_d(('%.1f'):format(l.total or 0), W), COLOR_YELLOW) end
    nl(tk)
    nl(tk)
    txt(tk, L('placar.pontos_explica', {perfil = '@regras.perfil.' .. ((sala.regras or {}).perfil or 'equilibrado')}),
        COLOR_DARKGREY)
    nl(tk)
    txt(tk, L('placar.pontos_verde'), COLOR_LIGHTGREEN)
end

-- estatísticas e feitos de cada reino
function JanelaPlacar:aba_estatisticas(e, sala, pt, tk)
    local placar = pt.placar or {}
    local W = math.max(10, math.min(14, (LARGURA - 30) // math.max(1, #placar)))
    local est = pt.estat or {}
    txt(tk, col(L('placar.col_estatistica'), 30), COLOR_DARKGREY)
    for _, l in ipairs(placar) do txt(tk, col_d(nome_reino(l.reino), W), tema.cor_reino(l.reino)) end
    nl(tk)
    for _, campo in ipairs(ESTATISTICAS) do
        txt(tk, col(L('placar.est.' .. campo), 30), COLOR_GREY)
        for _, l in ipairs(placar) do
            local v = (est[l.reino] or {})[campo] or 0
            txt(tk, col_d(campo == 'riqueza_max' and num(v) or v, W))
        end
        nl(tk)
    end
    nl(tk)
    txt(tk, L('placar.feitos'), COLOR_YELLOW)
    nl(tk)
    local algum = false
    for _, l in ipairs(placar) do
        local fs = {}
        for f, dia in pairs((pt.feitos or {})[l.reino] or {}) do fs[#fs + 1] = {f = f, dia = dia} end
        table.sort(fs, function(a, b) if a.dia ~= b.dia then return a.dia < b.dia end return a.f < b.f end)
        if #fs > 0 then
            algum = true
            txt(tk, col(nome_reino(l.reino), 14), tema.cor_reino(l.reino))
            local nomes = {}
            for _, x in ipairs(fs) do nomes[#nomes + 1] = L('feito.' .. x.f .. '.nome') end
            txt(tk, cortar(table.concat(nomes, ', '), LARGURA - 20), COLOR_WHITE)
            nl(tk)
        end
    end
    if not algum then txt(tk, L('placar.sem_feitos'), COLOR_DARKGREY) nl(tk) end
end

function JanelaPlacar:aba_evolucao(e, sala, pt, tk)
    local hist = mp().historico() or {}
    local maximo = 0
    for _, h in pairs(hist) do for _, m in ipairs(h) do maximo = math.max(maximo, m.pontos or 0) end end
    for _, l in ipairs(pt.placar or {}) do
        local h = hist[l.reino] or {}
        local serie = {}
        for _, m in ipairs(h) do serie[#serie + 1] = m.pontos or 0 end
        txt(tk, col(nome_reino(l.reino), 12), tema.cor_reino(l.reino))
        tk[#tk + 1] = {text = '[' .. ('%-60s'):format(grafico(serie, 60, maximo)) .. ']', pen = COLOR_YELLOW}
        nl(tk)
        local ultimo = h[#h] or {}
        txt(tk, '            ' .. L('placar.linha_estat', {pop = ultimo.pop or 0, riqueza = num(ultimo.riqueza or 0),
            territorio = ultimo.territorio or 0, n = #h}) .. '  ' .. L('placar.linha_tec', {n = ultimo.tec or 0}),
            COLOR_GREY)
        nl(tk)
        nl(tk)
    end
    if next(hist) == nil then txt(tk, L('placar.historico_vazio'), COLOR_DARKGREY) end
end

function JanelaPlacar:aba_log(e, sala, pt, tk)
    if e.papel ~= 'host' then txt(tk, L('placar.so_host_log'), COLOR_DARKGREY) return end
    local log = mp().log_ia() or {}
    for k = #log, math.max(1, #log - 34), -1 do
        local x = log[k]
        tk[#tk + 1] = {text = ('%4d '):format(x.dia or 0), pen = COLOR_DARKGREY}
        txt(tk, col(nome_reino(x.reino), 11), tema.cor_reino(x.reino))
        txt(tk, col(descrever_acao(x.acao), 21))
        local alvo = x.alvo and ('> ' .. nome_reino(x.alvo) .. ': ') or ''
        txt(tk, cortar(alvo .. ler(x.motivo), LARGURA - 42), COLOR_GREY)
        nl(tk)
    end
    if #log == 0 then txt(tk, L('placar.log_vazio'), COLOR_DARKGREY) end
end

function JanelaPlacar:atualizar()
    local e = mp().estado()
    local sala = e.sala
    local pt = sala and sala.partida
    if not (sala and pt) then
        self.subviews.cabecalho:setText(tema.tokens({{L('placar.sem_partida'), COLOR_YELLOW}}))
        self.subviews.corpo:setText('')
        return
    end
    self.subviews.cabecalho:setText(self:cabecalho(pt))
    local tk = {}
    self['aba_' .. self.aba](self, e, sala, pt, tk)
    self.subviews.corpo:setText(tk)
end

function JanelaPlacar:onRenderBody(dc)
    self.contador = self.contador + 1
    if self.contador % 30 == 0 then self:atualizar() end
    if self.contador % 600 == 0 then
        pcall(function() mp().pedir_historico() end)
        if self.aba == 'log' then pcall(function() mp().pedir_log_ia() end) end
    end
    JanelaPlacar.super.onRenderBody(self, dc)
end

TelaPlacar = defclass(TelaPlacar, gui.ZScreen)
TelaPlacar.ATTRS{focus_path = 'terra-media/placar'}
function TelaPlacar:init() self:addviews{JanelaPlacar{}} end
function TelaPlacar:onDismiss() view = nil end

if dfhack_flags.module then return end

view = view and view:raise() or TelaPlacar{}:show()
