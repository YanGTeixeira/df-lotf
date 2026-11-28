-- Povo e eventos (Terra-média: Reinos): bem-estar do reino, regras da raça e acontecimentos
--@ module = true

--[====[
terra-media/povo
================
Mostra as necessidades do seu povo, a felicidade, a moral e a produtividade que resultam delas, as regras
próprias da sua raça (ativas ou não), os efeitos temporários de eventos e guerra e os últimos acontecimentos
da partida.
]====]

local gui = require('gui')
local widgets = require('gui.widgets')
local texto = reqscript('internal/terra-media/texto')
local reinos = reqscript('internal/terra-media/reinos')
local racas = reqscript('internal/terra-media/racas')
local tema = reqscript('internal/terra-media/tema')
local idioma = reqscript('internal/terra-media/idioma')

local t = texto.t
local L, ler = idioma.L, idioma.ler

local LARGURA = 86

local function controle() return reqscript('terra-media') end

-- barra ASCII "[#######---]" (funciona em qualquer fonte do DF)
local function barra(v, largura)
    v = math.max(0, math.min(100, v or 0))
    local cheio = math.floor(v / 100 * largura + 0.5)
    return '[' .. ('#'):rep(cheio) .. ('-'):rep(largura - cheio) .. ']'
end

local function cor_valor(v)
    if v >= 65 then return COLOR_LIGHTGREEN elseif v >= 40 then return COLOR_YELLOW end
    return COLOR_LIGHTRED
end

-- quebra um texto em linhas de até `largura` colunas (o Label não quebra sozinho)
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

local function nome_reino(id)
    local r = id and reinos.obter(id)
    return r and r.nome or tostring(id)
end

JanelaPovo = defclass(JanelaPovo, tema.Janela)
JanelaPovo.ATTRS{frame = {w = LARGURA, h = 50}, resizable = true}

function JanelaPovo:init()
    self.frame_title = t(L('povo.titulo'))
    self.contador = 0
    self:addviews{
        tema.Brasao{frame = {t = 0, l = 0}, reino = function() return (controle().obter_estado() or {}).reino end},
        widgets.Label{view_id = 'cabecalho', frame = {t = 0, l = 8, r = 0, h = 4}, auto_height = false, text = ''},
        tema.Secao{frame = {t = 5, l = 0, r = 0}, texto = L('povo.necessidades')},
        widgets.Label{view_id = 'necessidades', frame = {t = 6, l = 0, r = 0, h = 5}, auto_height = false, text = ''},
        tema.Secao{frame = {t = 12, l = 0, r = 0}, texto = L('povo.regras')},
        widgets.Label{view_id = 'regras', frame = {t = 13, l = 0, r = 0, h = 12}, auto_height = false, text = ''},
        tema.Secao{frame = {t = 26, l = 0, r = 0}, texto = L('povo.efeitos')},
        widgets.Label{view_id = 'efeitos', frame = {t = 27, l = 0, r = 0, h = 5}, auto_height = false, text = ''},
        tema.Secao{frame = {t = 33, l = 0, r = 0}, texto = L('povo.acontecimentos')},
        widgets.Label{view_id = 'acontecimentos', frame = {t = 34, l = 0, r = 0, b = 2}, auto_height = false, text = ''},
        tema.Botao{frame = {b = 0, l = 0}, key = 'CUSTOM_R', label = L('painel.atualizar'),
                   on_activate = function() controle().atualizar_censo(); self:atualizar() end},
    }
    self:atualizar()
end

function JanelaPovo:atualizar()
    local e = controle().obter_estado()
    local r = controle().obter_reino()
    if not (e and r) then return end
    local bem, partida = controle().bem_estar()
    local cab = {{text = t(r.nome), pen = tema.cor_reino(e.reino)}, {text = t(' — ' .. r.povo), pen = COLOR_GREY},
                 NEWLINE}
    if not bem then
        cab[#cab + 1] = {text = t(L('painel.sem_censo')), pen = COLOR_GREY}
        self.subviews.cabecalho:setText(cab)
        return
    end
    local function valor(rotulo, v, sufixo, cor)
        cab[#cab + 1] = {text = t(L(rotulo) .. ' '), pen = COLOR_GREY}
        cab[#cab + 1] = {text = t(tostring(v) .. (sufixo or '')), pen = cor}
        cab[#cab + 1] = {text = '   '}
    end
    valor('povo.felicidade', bem.felicidade, nil, cor_valor(bem.felicidade))
    valor('povo.moral', bem.moral, nil, cor_valor(bem.moral))
    local prod = math.floor((bem.produtividade or 1) * 100 + 0.5)
    valor('povo.produtividade', prod, '%', prod >= 100 and COLOR_LIGHTGREEN or prod >= 85 and COLOR_YELLOW or COLOR_LIGHTRED)
    cab[#cab + 1] = NEWLINE
    cab[#cab + 1] = {text = t(L(partida and 'povo.fonte_partida' or 'povo.fonte_local')), pen = COLOR_DARKGREY}
    self.subviews.cabecalho:setText(cab)

    -- necessidades (as que o povo não tem aparecem apagadas)
    local pesos = racas.povo(e.reino).pesos
    local tk = {}
    for _, k in ipairs(racas.NECESSIDADES) do
        local v = (bem.necessidades or {})[k] or 0
        local precisa = (pesos[k] or 0) > 0
        local rot = t(L('povo.nec.' .. k))
        tk[#tk + 1] = {text = rot .. (' '):rep(math.max(1, 16 - #rot)), pen = precisa and COLOR_GREY or COLOR_DARKGREY}
        tk[#tk + 1] = {text = barra(v, 30) .. (' %3d  '):format(v), pen = precisa and cor_valor(v) or COLOR_DARKGREY}
        tk[#tk + 1] = {text = t(precisa and L('povo.peso', {n = pesos[k]}) or L('povo.nao_precisa')), pen = COLOR_DARKGREY}
        tk[#tk + 1] = NEWLINE
    end
    self.subviews.necessidades:setText(tk)

    -- regras próprias da raça
    tk = {}
    for _, rg in ipairs(bem.regras or {}) do
        tk[#tk + 1] = {text = rg.ativa and '* ' or '  ', pen = COLOR_YELLOW}
        tk[#tk + 1] = {text = t(L('raca.regra.' .. rg.id .. '.nome')), pen = rg.ativa and COLOR_WHITE or COLOR_GREY}
        tk[#tk + 1] = NEWLINE
        for _, l in ipairs(quebrar(L('raca.regra.' .. rg.id .. '.texto', {valor = rg.valor or 0, limite = rg.limite or 0}), LARGURA - 10)) do
            tk[#tk + 1] = {text = '    ' .. t(l), pen = COLOR_DARKGREY}
            tk[#tk + 1] = NEWLINE
        end
    end
    self.subviews.regras:setText(tk)

    -- efeitos temporários
    tk = {}
    local dia = partida and partida.dia or 0
    local lista = partida and partida.efeitos and partida.efeitos[e.reino] or {}
    for _, ef in ipairs(lista) do
        if not ef.ate or ef.ate > dia then
            local partes = {}
            for _, k in ipairs({'felicidade', 'moral', 'produtividade', 'saude'}) do
                local v = tonumber(ef[k])
                if v and v ~= 0 then
                    if k == 'produtividade' then v = math.floor(v * 100 + 0.5) end
                    partes[#partes + 1] = L('povo.efeito.' .. k, {v = (v > 0 and '+' or '') .. v})
                end
            end
            tk[#tk + 1] = {text = t(ef.nome and L(ef.nome) or '?'), pen = COLOR_WHITE}
            tk[#tk + 1] = {text = t('  ' .. table.concat(partes, ', ')), pen = COLOR_GREY}
            if ef.ate then tk[#tk + 1] = {text = t('  ' .. L('geral.dias', {n = ef.ate - dia})), pen = COLOR_DARKGREY} end
            tk[#tk + 1] = NEWLINE
        end
    end
    if #tk == 0 then tk = {{text = t(L('povo.sem_efeitos')), pen = COLOR_DARKGREY}} end
    self.subviews.efeitos:setText(tk)

    -- acontecimentos (os mais recentes primeiro)
    tk = {}
    local ac = partida and partida.acontecimentos or {}
    local linhas = 0
    for i = #ac, 1, -1 do
        if linhas >= 12 then break end
        local a = ac[i]
        local dia = L('povo.dia', {n = a.dia or 0}) .. ' '
        local quem = a.reino and (nome_reino(a.reino) .. ': ') or ''
        tk[#tk + 1] = {text = t(dia), pen = COLOR_DARKGREY}
        if a.reino then tk[#tk + 1] = {text = t(quem), pen = tema.cor_reino(a.reino)} end
        local cor = (a.reino == e.reino or not a.reino) and COLOR_WHITE or COLOR_GREY
        for j, l in ipairs(quebrar(ler({k = a.k, p = a.p}), LARGURA - 6 - #t(dia .. quem))) do
            if j > 1 then tk[#tk + 1] = {text = (' '):rep(#t(dia .. quem))} end
            tk[#tk + 1] = {text = t(l), pen = cor}
            tk[#tk + 1] = NEWLINE
            linhas = linhas + 1
        end
    end
    if #tk == 0 then tk = {{text = t(L(partida and 'povo.sem_acontecimentos' or 'povo.sem_partida')), pen = COLOR_DARKGREY}} end
    self.subviews.acontecimentos:setText(tk)
end

function JanelaPovo:onRenderFrame(dc, rect)
    JanelaPovo.super.onRenderFrame(self, dc, rect)
    self.contador = self.contador + 1
    if self.contador % 60 == 0 then self:atualizar() end
end

TelaPovo = defclass(TelaPovo, gui.ZScreen)
TelaPovo.ATTRS{focus_path = 'terra-media/povo'}

function TelaPovo:init()
    self:addviews{JanelaPovo{}}
end

function TelaPovo:onDismiss() view = nil end

if dfhack_flags.module then return end

if not dfhack.isMapLoaded() or not dfhack.world.isFortressMode() then
    qerror(texto.t(L('erro.carregue_fortaleza')))
end
if not controle().obter_reino() then
    qerror(texto.t(L('erro.mod_inativo')))
end
view = view and view:raise() or TelaPovo{}:show()
