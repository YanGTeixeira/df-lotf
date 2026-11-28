-- Tecnologias (Terra-média: Reinos) — v0.11
--@ module = true

--[====[
terra-media/tecnologias
=======================
Árvore de tecnologias do seu reino (ramo comum + tecnologias do seu povo): o que já foi pesquisado, a pesquisa em
andamento, o que falta para cada tecnologia (tecnologias anteriores, estruturas, especialistas, recursos) e os
efeitos. Também mostra as estruturas que a fortaleza já tem e a especialização do reino.
Só funciona numa partida em andamento, com a fortaleza aberta.
]====]

local gui = require('gui')
local widgets = require('gui.widgets')
local texto = reqscript('internal/terra-media/texto')
local reinos = reqscript('internal/terra-media/reinos')
local tecnologias = reqscript('internal/terra-media/tecnologias')
local adaptador = reqscript('internal/terra-media/df_adaptador')
local tema = reqscript('internal/terra-media/tema')
local idioma = reqscript('internal/terra-media/idioma')

local t = texto.t
local L, ler = idioma.L, idioma.ler

local function mp() return reqscript('internal/terra-media/multiplayer') end
local function controle() return reqscript('terra-media') end

local LARGURA = 108
local COL = 44                 -- largura da lista
local PERCENTUAIS = {mineracao = true, metalurgia = true, equipamento = true, agricultura = true, comercio = true,
                     floresta = true, recrutamento = true, militar = true, forca = true, defesa = true, renda = true,
                     pesquisa = true, marcha = true, producao = true}

-- "+10% mineração, +5 felicidade"
function descrever_efeitos(ef)
    local partes = {}
    local chaves = {}
    for k in pairs(ef or {}) do chaves[#chaves + 1] = k end
    table.sort(chaves)
    for _, k in ipairs(chaves) do
        local v = ef[k]
        if PERCENTUAIS[k] then v = math.floor(v * 100 + 0.5) end
        partes[#partes + 1] = L('tec.efeito.' .. k, {v = (v > 0 and '+' or '') .. v})
    end
    return table.concat(partes, ', ')
end

local function quebrar(s, largura)
    local linhas, atual = {}, ''
    for palavra in t(s):gmatch('%S+') do
        if #atual > 0 and #atual + #palavra + 1 > largura then
            linhas[#linhas + 1] = atual
            atual = palavra
        else
            atual = (#atual > 0 and (atual .. ' ') or '') .. palavra
        end
    end
    if #atual > 0 then linhas[#linhas + 1] = atual end
    return linhas
end

JanelaTec = defclass(JanelaTec, tema.Janela)
JanelaTec.ATTRS{frame = {w = LARGURA, h = 48}, resizable = true}

function JanelaTec:init()
    self.frame_title = t(L('tec.titulo'))
    self.contador = 0
    self.ramo = tecnologias.RAMOS[1]
    -- botões do rodapé, lado a lado (a largura depende do idioma; o do ramo, do ramo mais longo)
    local rotulos_ramo = {}
    for _, r in ipairs(tecnologias.RAMOS) do
        rotulos_ramo[#rotulos_ramo + 1] = L('tec.ramo_botao', {ramo = L('tec.ramo.' .. r)})
    end
    local botoes = {
        tema.Botao{frame = {t = 0}, key = 'CUSTOM_CTRL_P', label = L('tec.pesquisar'), cor = COLOR_YELLOW,
                   enabled = function() return self:motivo() == nil end,
                   motivo = function() return self:motivo() end,
                   on_activate = function() self:pesquisar() end},
        tema.Botao{frame = {t = 0}, key = 'CUSTOM_R', label = function()
                       return L('tec.ramo_botao', {ramo = L('tec.ramo.' .. self.ramo)}) end,
                   rotulos = rotulos_ramo,
                   enabled = function() return self:estado().esp == nil end,
                   motivo = function() return L('tec.motivo.ja_especializado') end,
                   on_activate = function()
                       local rs = tecnologias.RAMOS
                       for i, r in ipairs(rs) do if r == self.ramo then self.ramo = rs[i % #rs + 1] break end end
                   end},
        tema.Botao{frame = {t = 0}, key = 'CUSTOM_CTRL_S', label = L('tec.especializar'),
                   enabled = function() return self:estado().esp == nil and self:em_partida() end,
                   motivo = function() return self:em_partida() and L('tec.motivo.ja_especializado') or L('erro.so_partida') end,
                   on_activate = function() self:especializar() end},
        tema.Botao{frame = {t = 0}, key = 'LEAVESCREEN', label = L('geral.fechar'),
                   on_activate = function() self.parent_view:dismiss() end},
    }
    tema.enfileirar(botoes)
    local botoes_rodape = widgets.Panel{frame = {b = 0, l = 0, r = 0, h = 1}, subviews = botoes}
    self:addviews{
        tema.Brasao{frame = {t = 0, l = 0}, reino = function() return self:eu() end},
        widgets.Label{view_id = 'cabecalho', frame = {t = 0, l = 8, r = 0, h = 4}, auto_height = false, text = ''},
        tema.Secao{frame = {t = 5, l = 0, w = COL}, texto = L('tec.arvore')},
        widgets.List{view_id = 'lista', frame = {t = 6, l = 0, w = COL, b = 9},
                     on_select = function(_, c) self.sel = c and c.id self:mostrar() end},
        tema.Secao{frame = {t = 5, l = COL + 2, r = 0}, texto = L('tec.detalhes')},
        widgets.Label{view_id = 'detalhe', frame = {t = 6, l = COL + 2, r = 0, b = 9}, auto_height = false, text = ''},
        tema.Secao{frame = {b = 8, l = 0, r = 0, h = 1}, texto = L('tec.estruturas')},
        widgets.Label{view_id = 'estruturas', frame = {b = 3, l = 0, r = 0, h = 5}, auto_height = false, text = ''},
        botoes_rodape,

    }
    self:atualizar()
end

function JanelaTec:sala() return mp().estado().sala or {} end
function JanelaTec:eu()
    local e = mp().estado()
    return (e.eu and e.eu.reino) or (controle().obter_estado() or {}).reino
end
function JanelaTec:em_partida() return self:sala().fase == 'jogo' end
function JanelaTec:partida() return self:sala().partida or {} end
function JanelaTec:estado()
    return (self:partida().tec or {})[self:eu()] or {feitas = {}}
end
function JanelaTec:censo() return (controle().obter_estado() or {}).ultimo_censo or {} end

function JanelaTec:contexto(com_recursos)
    local c = self:censo()
    return {reino = self:eu(), estado = self:estado(), estruturas = self.estruturas or {}, pop = c.populacao or {},
            rec = com_recursos and (c.recursos or {}) or nil}
end

-- motivo (texto) de não poder pesquisar a selecionada, ou nil
function JanelaTec:motivo()
    if not self:em_partida() then return L('erro.so_partida') end
    if self:partida().tecnologias == false then return L('erro.tec.desligadas') end
    if not self.sel then return L('tec.escolha') end
    local ok, m = tecnologias.pode_pesquisar(self.sel, self:contexto(true))
    if not ok then return ler(m) end
end

function JanelaTec:atualizar()
    self.estruturas = adaptador.contar_estruturas()
    local eu = self:eu()
    local r = reinos.obter(eu)
    local e = self:estado()
    -- cabeçalho
    local cab = {}
    if r then
        cab[#cab + 1] = {text = t(r.nome), pen = tema.cor_reino(eu)}
        cab[#cab + 1] = {text = t(' — ' .. L('tec.n_feitas', {n = tecnologias.quantas(e), total = #tecnologias.do_reino(eu)})),
                         pen = COLOR_GREY}
        cab[#cab + 1] = NEWLINE
    end
    cab[#cab + 1] = {text = t(L('tec.especializacao') .. ' '), pen = COLOR_GREY}
    cab[#cab + 1] = {text = t(e.esp and L('tec.ramo.' .. e.esp) or L('tec.sem_especializacao')),
                     pen = e.esp and COLOR_LIGHTCYAN or COLOR_YELLOW}
    if e.esp then cab[#cab + 1] = {text = t('  ' .. descrever_efeitos(tecnologias.EFEITO_ESPECIALIZACAO[e.esp])), pen = COLOR_DARKGREY} end
    cab[#cab + 1] = NEWLINE
    if e.atual then
        local f = math.min(1, (e.atual.progresso or 0) / math.max(1, e.atual.total or 1))
        local n = math.floor(f * 30)
        cab[#cab + 1] = {text = t(L('tec.pesquisando', {tec = L('tec.' .. e.atual.id .. '.nome')}) .. ' '), pen = COLOR_WHITE}
        cab[#cab + 1] = {text = '[' .. ('='):rep(n) .. ('-'):rep(30 - n) .. ']', pen = COLOR_YELLOW}
        cab[#cab + 1] = {text = (' %d/%d'):format(math.floor(e.atual.progresso or 0), e.atual.total or 0), pen = COLOR_GREY}
    elseif not self:em_partida() then
        cab[#cab + 1] = {text = t(L('tec.sem_partida')), pen = COLOR_YELLOW}
    else
        cab[#cab + 1] = {text = t(L('tec.nenhuma_pesquisa')), pen = COLOR_GREY}
    end
    self.subviews.cabecalho:setText(cab)

    -- lista: [x] feita, [>] em andamento, [ ] disponível, [-] falta algo
    local escolhas = {}
    local ctx = self:contexto(true)
    local secao
    for _, tc in ipairs(tecnologias.do_reino(eu)) do
        local grupo = tc.raca and 'povo' or 'comum'
        if grupo ~= secao then
            secao = grupo
            escolhas[#escolhas + 1] = {text = {{text = t(L('tec.grupo.' .. grupo)), pen = COLOR_LIGHTCYAN}}}
        end
        local marca, cor
        if e.feitas[tc.id] then marca, cor = '[x] ', COLOR_LIGHTGREEN
        elseif e.atual and e.atual.id == tc.id then marca, cor = '[>] ', COLOR_YELLOW
        elseif tecnologias.pode_pesquisar(tc.id, ctx) then marca, cor = '[ ] ', COLOR_WHITE
        else marca, cor = '[-] ', COLOR_DARKGREY end
        escolhas[#escolhas + 1] = {id = tc.id, text = {{text = marca, pen = cor},
            {text = t(L('tec.' .. tc.id .. '.nome')):sub(1, COL - 14), pen = tc.legado and COLOR_YELLOW or cor},
            {text = t(' ' .. L('tec.ramo_curto.' .. tc.ramo)), pen = COLOR_DARKGREY}}}
    end
    local lista = self.subviews.lista
    local i = lista:getSelected()
    lista:setChoices(escolhas)
    if i and i <= #escolhas then lista:setSelected(i) else lista:setSelected(2) end
    local _, c = lista:getSelected()
    self.sel = c and c.id
    self:mostrar()

    -- estruturas da fortaleza
    local tk = {}
    for k, es in ipairs(tecnologias.ESTRUTURAS) do
        local tem = (self.estruturas[es.id] or 0) > 0
        local s = (tem and '[x] ' or '[ ] ') .. t(L('estrutura.' .. es.id))
        tk[#tk + 1] = {text = ('%-24s'):format(s):sub(1, 24), pen = tem and COLOR_LIGHTGREEN or COLOR_GREY}
        if k % 4 == 0 then tk[#tk + 1] = NEWLINE end
    end
    tk[#tk + 1] = NEWLINE
    tk[#tk + 1] = {text = t(L('tec.estruturas_ajuda')), pen = COLOR_DARKGREY}
    self.subviews.estruturas:setText(tk)
end

function JanelaTec:mostrar()
    local tk = {}
    local w = LARGURA - COL - 8
    local function linha(s, cor) tk[#tk + 1] = {text = t(s):sub(1, w), pen = cor or COLOR_WHITE} tk[#tk + 1] = NEWLINE end
    local function bloco(s, cor) for _, l in ipairs(quebrar(s, w)) do tk[#tk + 1] = {text = l, pen = cor} tk[#tk + 1] = NEWLINE end end
    local tc = self.sel and tecnologias.obter(self.sel)
    if not tc then self.subviews.detalhe:setText('') return end
    local e = self:estado()
    local c = self:censo()
    local rec, pop = c.recursos or {}, c.populacao or {}
    linha(L('tec.' .. tc.id .. '.nome'), tc.legado and COLOR_YELLOW or COLOR_LIGHTCYAN)
    linha(L('tec.linha_ramo', {ramo = L('tec.ramo.' .. tc.ramo), dias = tecnologias.dias(tc.id, e.esp)}), COLOR_GREY)
    if tc.legado then bloco(L('tec.legado_explica'), COLOR_YELLOW) end
    bloco(L('tec.' .. tc.id .. '.texto'), COLOR_GREY)
    tk[#tk + 1] = NEWLINE
    linha(L('tec.requisitos'), COLOR_WHITE)
    for _, r in ipairs(tc.requer or {}) do
        local ok = e.feitas[r] ~= nil
        linha('  ' .. (ok and '+ ' or '- ') .. L('tec.' .. r .. '.nome'), ok and COLOR_LIGHTGREEN or COLOR_LIGHTRED)
    end
    if tc.minimo then
        local feitas = tecnologias.quantas(e)
        local ok = feitas >= tc.minimo
        linha('  ' .. (ok and '+ ' or '- ') .. L('tec.req_minimo', {n = tc.minimo, tem = feitas}),
              ok and COLOR_LIGHTGREEN or COLOR_LIGHTRED)
    end
    for _, s in ipairs(tc.estruturas or {}) do
        local ok = ((self.estruturas or {})[s] or 0) > 0
        linha('  ' .. (ok and '+ ' or '- ') .. L('tec.req_estrutura', {estrutura = L('estrutura.' .. s),
            predio = L('estrutura.' .. s .. '.df')}), ok and COLOR_LIGHTGREEN or COLOR_LIGHTRED)
    end
    for f, q in pairs(tc.especialistas or {}) do
        local ok = (pop[f] or 0) >= q
        linha('  ' .. (ok and '+ ' or '- ') .. L('tec.req_especialistas', {n = q, funcao = L('pop.' .. f), tem = pop[f] or 0}),
              ok and COLOR_LIGHTGREEN or COLOR_LIGHTRED)
    end
    if tc.adultos then
        local adultos = (pop.total or 0) - (pop.criancas or 0)
        local ok = adultos >= tc.adultos
        linha('  ' .. (ok and '+ ' or '- ') .. L('tec.req_adultos', {n = tc.adultos, tem = adultos}),
              ok and COLOR_LIGHTGREEN or COLOR_LIGHTRED)
    end
    if #(tc.requer or {}) + #(tc.estruturas or {}) == 0 and not next(tc.especialistas or {}) and not tc.adultos then
        linha('  ' .. L('tec.sem_requisitos'), COLOR_GREY)
    end
    linha(L('tec.custo'), COLOR_WHITE)
    local custo = tecnologias.custo(tc.id, e.esp)
    local nomes = {}
    for k in pairs(custo) do nomes[#nomes + 1] = k end
    table.sort(nomes)
    for _, k in ipairs(nomes) do
        local ok = (rec[k] or 0) >= custo[k]
        linha('  ' .. (ok and '+ ' or '- ') .. L('tec.linha_custo', {n = custo[k], recurso = L('recurso.' .. k),
            tem = math.floor(rec[k] or 0)}), ok and COLOR_LIGHTGREEN or COLOR_LIGHTRED)
    end
    linha(L('tec.efeitos'), COLOR_WHITE)
    bloco('  ' .. descrever_efeitos(tc.efeitos), COLOR_LIGHTCYAN)
    if tc.receitas then bloco('  ' .. L('tec.libera_receitas', {n = #tc.receitas}), COLOR_LIGHTCYAN) end
    if tc.habilidade then
        bloco('  ' .. L('tec.treina', {grupo = L('pop.' .. tc.habilidade.grupo), n = tc.habilidade.niveis}), COLOR_LIGHTCYAN)
    end
    self.subviews.detalhe:setText(tk)
end

function JanelaTec:pesquisar()
    local tc = tecnologias.obter(self.sel)
    if not tc then return end
    local txt = L('tec.confirmar', {tec = L('tec.' .. tc.id .. '.nome'), dias = tecnologias.dias(tc.id, self:estado().esp)})
    tema.confirmar(L('tec.titulo'), txt, L('tec.pesquisar'), function()
        local ok, err = mp().pesquisar(tc.id)
        if not ok then tema.mensagem(L('tec.titulo'), ler(err), COLOR_LIGHTRED) return end
        self:atualizar()
    end, COLOR_YELLOW)
end

function JanelaTec:especializar()
    local txt = L('tec.confirmar_especializacao', {ramo = L('tec.ramo.' .. self.ramo),
        efeito = descrever_efeitos(tecnologias.EFEITO_ESPECIALIZACAO[self.ramo])})
    tema.confirmar(L('tec.especializacao'), txt, L('tec.especializar'), function()
        local ok, err = mp().especializar(self.ramo)
        if not ok and err then tema.mensagem(L('tec.titulo'), ler(err), COLOR_LIGHTRED) end
    end, COLOR_YELLOW)
end

function JanelaTec:onRenderBody(dc)
    self.contador = self.contador + 1
    if self.contador % 120 == 0 then self:atualizar() end
    JanelaTec.super.onRenderBody(self, dc)
end

TelaTec = defclass(TelaTec, gui.ZScreen)
TelaTec.ATTRS{focus_path = 'terra-media/tecnologias'}
function TelaTec:init() self:addviews{JanelaTec{}} end
function TelaTec:onDismiss() view = nil end

if dfhack_flags.module then return end
if not dfhack.isMapLoaded() or not dfhack.world.isFortressMode() then
    qerror(t(L('erro.carregue_fortaleza')))
end
view = view and view:raise() or TelaTec{}:show()
