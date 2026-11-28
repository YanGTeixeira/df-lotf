-- Tesouros (Terra-média: Reinos) — v0.13: artefatos únicos, materiais, equipamentos e receitas do reino
--@ module = true

--[====[
terra-media/tesouros
====================
Os artefatos únicos da Terceira Era (quem tem, onde estão, efeitos, história e como obter) e o que o seu povo
sabe fazer com os materiais da Terra-média: equipamentos próprios e receitas (forja, alquimia, culinária...),
com a tecnologia que libera cada uma.
]====]

local gui = require('gui')
local widgets = require('gui.widgets')
local texto = reqscript('internal/terra-media/texto')
local reinos = reqscript('internal/terra-media/reinos')
local tema = reqscript('internal/terra-media/tema')
local idioma = reqscript('internal/terra-media/idioma')
local itens = reqscript('internal/terra-media/itens')
local estruturas = reqscript('internal/terra-media/estruturas')
local mapa = reqscript('internal/terra-media/mapa')
local adaptador = reqscript('internal/terra-media/df_adaptador')

local t = texto.t
local L = idioma.L

local LARGURA, COL = 100, 34

local function controle() return reqscript('terra-media') end
local function estado_mp()
    local ok, mp = pcall(reqscript, 'internal/terra-media/multiplayer')
    return ok and mp.estado and mp.estado() or {}
end
local function sala() return estado_mp().sala or {} end

local function nome_reino(id)
    local r = id and reinos.obter(id)
    return r and r.nome or tostring(id)
end

-- quebra um texto em linhas de até `largura` colunas
local function quebrar(txt, largura)
    local linhas, atual = {}, ''
    for palavra in tostring(txt):gmatch('%S+') do
        if #atual > 0 and #t(atual) + 1 + #t(palavra) > largura then
            linhas[#linhas + 1] = atual
            atual = palavra
        else
            atual = (#atual > 0 and (atual .. ' ') or '') .. palavra
        end
    end
    if #atual > 0 then linhas[#linhas + 1] = atual end
    return linhas
end

local PERCENTUAIS = {forca = true, defesa = true, pesquisa = true, renda = true, marcha = true, producao = true}

-- "Força +10%, Moral +6" a partir de uma tabela de efeitos
function texto_efeitos(ef)
    local partes = {}
    for _, k in ipairs({'forca', 'defesa', 'moral', 'felicidade', 'saude', 'pesquisa', 'renda', 'marcha'}) do
        local v = tonumber((ef or {})[k])
        if v and v ~= 0 then
            local s = PERCENTUAIS[k] and ('%+d%%'):format(math.floor(v * 100 + 0.5)) or ('%+d'):format(v)
            partes[#partes + 1] = L('efeito.' .. k, {v = s})
        end
    end
    return table.concat(partes, ', ')
end

JanelaTesouros = defclass(JanelaTesouros, tema.Janela)
JanelaTesouros.ATTRS{frame = {w = LARGURA, h = 46}, resizable = true}

function JanelaTesouros:init()
    self.frame_title = t(L('tesouros.titulo'))
    self.contador = 0
    self:addviews{
        tema.Secao{frame = {t = 0, l = 0, w = COL}, texto = L('tesouros.artefatos')},
        widgets.List{view_id = 'lista', frame = {t = 1, l = 0, w = COL, h = 8},
                     on_select = function(_, c) if c then self:mostrar(c.id) end end},
        widgets.Label{view_id = 'detalhe', frame = {t = 0, l = COL + 2, r = 0, h = 15}, auto_height = false, text = ''},
        tema.Secao{frame = {t = 16, l = 0, r = 0}, texto = L('tesouros.oficina')},
        widgets.Label{view_id = 'oficina', frame = {t = 17, l = 0, r = 0, b = 2}, auto_height = false, text = ''},
        tema.Botao{frame = {b = 0, r = 0}, key = 'LEAVESCREEN', label = L('geral.fechar'),
                   on_activate = function() self.parent_view:dismiss() end},
    }
    self:atualizar()
end

function JanelaTesouros:eu()
    local e = estado_mp()
    return (e.eu and e.eu.reino) or (controle().obter_estado() or {}).reino
end

function JanelaTesouros:registro()
    local p = sala().partida
    return (p and p.artefatos) or {}
end

function JanelaTesouros:atualizar()
    local reg = self:registro()
    local escolhas = {}
    for _, a in ipairs(itens.ARTEFATOS) do
        local e = reg[a.id] or {}
        local dono = e.dono and nome_reino(e.dono) or L('tesouros.sem_dono')
        escolhas[#escolhas + 1] = {id = a.id, text = {
            {text = t(L('artefato.' .. a.id .. '.nome')):sub(1, 20), pen = e.dono and COLOR_YELLOW or COLOR_GREY},
            {text = ' ' .. t(dono):sub(1, COL - 22), pen = e.dono and tema.cor_reino(e.dono) or COLOR_DARKGREY}}}
    end
    local lista = self.subviews.lista
    local i = lista:getSelected() or 1
    lista:setChoices(escolhas)
    lista:setSelected(math.min(i, #escolhas))
    self:mostrar(escolhas[math.min(i, #escolhas)].id)
    self:atualizar_oficina()
end

function JanelaTesouros:mostrar(id)
    local a = itens.artefato(id)
    if not a then return end
    local e = self:registro()[id] or {}
    local largura = LARGURA - COL - 8
    local tk = {}
    local function linha(s, cor) tk[#tk + 1] = {text = t(s), pen = cor or COLOR_WHITE} tk[#tk + 1] = NEWLINE end
    local function paragrafo(s, cor) for _, l in ipairs(quebrar(s, largura)) do linha(l, cor) end end
    linha(L('artefato.' .. id .. '.nome'), COLOR_YELLOW)
    if e.dono then
        linha(L(e.fragmentos and 'tesouros.fragmentos_com' or 'tesouros.com', {reino = nome_reino(e.dono)}),
              tema.cor_reino(e.dono))
        if e.dono == self:eu() and adaptador.jogo_carregado() then
            local na = adaptador.artefatos_na_fortaleza()[id]
            linha(L(na and 'tesouros.na_fortaleza' or 'tesouros.fora_da_fortaleza'), COLOR_GREY)
        end
    else
        local onde = a.origem.estrutura
        local est
        for _, x in ipairs((sala().partida or {}).estruturas_mapa or {}) do if x.id == onde then est = x end end
        if est and (not est.oculto or (est.revelado_para and est.revelado_para == self:eu())) then
            linha(L('tesouros.onde', {estrutura = L(estruturas.chave_nome(est)), regiao = mapa.regiao(est.regiao).nome}),
                  COLOR_GREY)
        else
            linha(L('tesouros.perdido'), COLOR_DARKGREY)
        end
    end
    paragrafo(L('tesouros.efeitos', {lista = texto_efeitos(a.efeitos)}), COLOR_LIGHTGREEN)
    if a.especial then paragrafo(L('artefato.' .. id .. '.especial'), COLOR_LIGHTCYAN) end
    tk[#tk + 1] = NEWLINE
    paragrafo(L('artefato.' .. id .. '.historia'), COLOR_GREY)
    tk[#tk + 1] = NEWLINE
    paragrafo(L('tesouros.como') .. ' ' .. L('artefato.' .. id .. '.obter'), COLOR_WHITE)
    self.subviews.detalhe:setText(tk)
end

-- equipamentos e receitas do meu povo, com a tecnologia que libera cada receita
function JanelaTesouros:atualizar_oficina()
    local eu = self:eu()
    local tk = {}
    local function linha(partes)
        for _, p in ipairs(partes) do tk[#tk + 1] = {text = t(p[1]), pen = p[2] or COLOR_WHITE} end
        tk[#tk + 1] = NEWLINE
    end
    if not eu then
        linha({{L('tesouros.sem_reino'), COLOR_DARKGREY}})
        self.subviews.oficina:setText(tk)
        return
    end
    local feitas = ((((sala().partida or {}).tec or {})[eu]) or {}).feitas or {}
    local tec_ativas = (sala().partida or {}).tecnologias ~= false
    linha({{L('tesouros.equipamentos'), COLOR_LIGHTCYAN}})
    local eqs = itens.equipamentos_de(eu)
    for _, e in ipairs(eqs) do
        linha({{'  ' .. L('item.equip.' .. e.id), COLOR_WHITE},
               {'  ' .. L('tesouros.bonus_equip', {v = math.floor(e.bonus * 100 + 0.5)}), COLOR_GREY}})
    end
    if #eqs == 0 then linha({{'  ' .. L('geral.nenhuma'), COLOR_DARKGREY}}) end
    linha({{L('tesouros.receitas'), COLOR_LIGHTCYAN}})
    for _, r in ipairs(itens.receitas_de(eu)) do
        local ok = not r.tecnologia or not tec_ativas or feitas[r.tecnologia] ~= nil
        local estado = ok and L('tesouros.liberada')
            or L('tesouros.requer', {tec = L('tec.' .. r.tecnologia .. '.nome')})
        linha({{'  ' .. L('item.categoria.' .. r.categoria) .. ': ', COLOR_GREY},
               {L('item.receita.' .. r.id), ok and COLOR_WHITE or COLOR_DARKGREY},
               {'  ' .. estado, ok and COLOR_LIGHTGREEN or COLOR_DARKGREY}})
    end
    linha({{L('tesouros.materiais'), COLOR_LIGHTCYAN}})
    for _, l in ipairs(quebrar(L('tesouros.materiais_texto'), LARGURA - 6)) do linha({{'  ' .. l, COLOR_GREY}}) end
    self.subviews.oficina:setText(tk)
end

function JanelaTesouros:onRenderFrame(dc, rect)
    JanelaTesouros.super.onRenderFrame(self, dc, rect)
    self.contador = self.contador + 1
    if self.contador % 120 == 0 then self:atualizar() end
end

TelaTesouros = defclass(TelaTesouros, gui.ZScreen)
TelaTesouros.ATTRS{focus_path = 'terra-media/tesouros'}

function TelaTesouros:init()
    self:addviews{JanelaTesouros{}}
end

function TelaTesouros:onDismiss() view = nil end

if dfhack_flags.module then return end

if not dfhack.isMapLoaded() or not dfhack.world.isFortressMode() then
    qerror(texto.t(L('erro.carregue_fortaleza')))
end
view = view and view:raise() or TelaTesouros{}:show()
