-- Mapa estratégico da Terra-média (Terra-média: Reinos)
--@ module = true

--[====[
terra-media/mapa
================
Abre o mapa estratégico: regiões, fronteiras, donos e tempos de marcha a partir da sua capital.
]====]

local gui = require('gui')
local widgets = require('gui.widgets')
local texto = reqscript('internal/terra-media/texto')
local reinos = reqscript('internal/terra-media/reinos')
local mapa = reqscript('internal/terra-media/mapa')
local embarque = reqscript('internal/terra-media/embarque')
local adaptador = reqscript('internal/terra-media/df_adaptador')

local t, num = texto.t, texto.numero

local LARGURA, ALTURA = 62, 34   -- tamanho do desenho (células)

CORES_REINO = {
    erebor = COLOR_YELLOW, gondor = COLOR_LIGHTCYAN, lothlorien = COLOR_LIGHTGREEN, mordor = COLOR_LIGHTRED,
}
local COR_NEUTRA = COLOR_GREY

local function controle() return reqscript('terra-media') end

local function meu_reino()
    local e = controle().obter_estado()
    return e and e.reino or nil
end

-- territórios da partida (da sala, se houver) ou os iniciais
local function territorios_atuais()
    local ok, mp = pcall(reqscript, 'internal/terra-media/multiplayer')
    if ok and mp.estado then
        local e = mp.estado()
        if e and e.sala and type(e.sala.territorios) == 'table' and next(e.sala.territorios) then
            return e.sala.territorios
        end
    end
    return mapa.territorios_iniciais()
end

local function letra(i) return string.char(64 + i) end   -- 1 -> A

local function posicao(r)
    return math.floor(r.x / 100 * (LARGURA - 1) + 0.5), math.floor(r.y / 100 * (ALTURA - 1) + 0.5)
end

local function nome_reino(id)
    local r = id and reinos.obter(id)
    return r and r.nome or 'Neutra'
end

-------------------------------------------------------------------------------
-- Desenho do mapa
-------------------------------------------------------------------------------

Desenho = defclass(Desenho, widgets.Widget)
Desenho.ATTRS{
    territorios = DEFAULT_NIL,
    selecionada = DEFAULT_NIL,   -- função que devolve o id da região selecionada
    ao_clicar = DEFAULT_NIL,
}

function Desenho:onRenderBody(dc)
    local caneta_linha = dfhack.pen.parse{fg = COLOR_DARKGREY, bg = COLOR_BLACK}
    -- fronteiras (linhas pontilhadas)
    for _, f in ipairs(mapa.FRONTEIRAS) do
        local x0, y0 = posicao(mapa.regiao(f[1]))
        local x1, y1 = posicao(mapa.regiao(f[2]))
        local passos = math.max(math.abs(x1 - x0), math.abs(y1 - y0))
        for i = 1, passos - 1 do
            local x = math.floor(x0 + (x1 - x0) * i / passos + 0.5)
            local y = math.floor(y0 + (y1 - y0) * i / passos + 0.5)
            dc:seek(x, y):char('.', caneta_linha)
        end
    end
    -- regiões
    local sel = self.selecionada and self.selecionada()
    for i, r in ipairs(mapa.REGIOES) do
        local x, y = posicao(r)
        local cor = CORES_REINO[self.territorios[r.id]] or COR_NEUTRA
        local pen = r.id == sel and dfhack.pen.parse{fg = COLOR_BLACK, bg = cor}
                    or dfhack.pen.parse{fg = cor, bg = COLOR_BLACK, bold = true}
        dc:seek(x, y):char(letra(i), pen)
    end
end

function Desenho:onInput(keys)
    if not keys._MOUSE_L then return false end
    local mx, my = self:getMousePos()
    if not mx then return false end
    for _, r in ipairs(mapa.REGIOES) do
        local x, y = posicao(r)
        if math.abs(x - mx) <= 1 and y == my then
            if self.ao_clicar then self.ao_clicar(r.id) end
            return true
        end
    end
    return false
end

-------------------------------------------------------------------------------
-- Janela
-------------------------------------------------------------------------------

JanelaMapa = defclass(JanelaMapa, widgets.Window)
JanelaMapa.ATTRS{
    frame_title = 'Terra-media: Mapa',
    frame = {w = LARGURA + 44, h = ALTURA + 16},
    frame_inset = 1,
    resizable = true,
}

function JanelaMapa:init()
    self.frame_title = t('Terra-média: Mapa estratégico')
    self.territorios = territorios_atuais()
    self.reino = meu_reino()
    local inicial = mapa.capital(self.reino) or mapa.REGIOES[1].id

    local itens = {}
    for i, r in ipairs(mapa.REGIOES) do
        local cor = CORES_REINO[self.territorios[r.id]] or COR_NEUTRA
        itens[#itens + 1] = {text = {{text = letra(i) .. ' ', pen = cor}, {text = t(r.nome), pen = COLOR_WHITE}},
                             id = r.id}
    end

    local legenda = {}
    for _, id in ipairs(reinos.ORDEM) do
        legenda[#legenda + 1] = {text = '# ', pen = CORES_REINO[id]}
        legenda[#legenda + 1] = {text = t(reinos.REINOS[id].nome) .. '  ', pen = COLOR_GREY}
    end
    legenda[#legenda + 1] = {text = '# ', pen = COR_NEUTRA}
    legenda[#legenda + 1] = {text = t('Neutra'), pen = COLOR_GREY}

    self:addviews{
        Desenho{
            view_id = 'desenho',
            frame = {t = 0, l = 0, w = LARGURA, h = ALTURA},
            territorios = self.territorios,
            selecionada = function() return self.atual end,
            ao_clicar = function(id) self:selecionar(id) end,
        },
        widgets.Label{frame = {t = ALTURA + 1, l = 0}, text = legenda},
        widgets.List{
            view_id = 'lista',
            frame = {t = 0, l = LARGURA + 2, r = 0, h = ALTURA},
            choices = itens,
            on_select = function(_, c) if c then self:selecionar(c.id, true) end end,
        },
        widgets.Label{view_id = 'detalhe', frame = {t = ALTURA + 3, l = 0, r = 0, h = 6}, auto_height = false},
        widgets.Label{view_id = 'embarque', frame = {t = ALTURA + 10, l = 0, r = 0}, text = self:texto_embarque()},
    }
    self:selecionar(inicial)
end

-- local sugerido de embarque do meu reino no mundo do DF (e onde está a fortaleza)
function JanelaMapa:texto_embarque()
    if not self.reino then return '' end
    local ok, mundo = pcall(adaptador.coletar_mundo)
    if not ok or not mundo then return '' end
    local s = embarque.sugerir(mundo, reinos.ORDEM)[self.reino]
    if not s then return '' end
    local tk = {
        {text = t('Embarque sugerido para ' .. reinos.REINOS[self.reino].nome .. ': '), pen = COLOR_GREY},
        {text = t(('mundo %d,%d (%s)'):format(s.x, s.y, embarque.NOMES_TIPO[s.tipo] or s.tipo)),
         pen = COLOR_LIGHTCYAN},
    }
    if mundo.fortaleza then
        tk[#tk + 1] = {text = t(('   Sua fortaleza: %d,%d'):format(mundo.fortaleza.x, mundo.fortaleza.y)),
                       pen = COLOR_GREY}
    end
    return tk
end

function JanelaMapa:selecionar(id, da_lista)
    self.atual = id
    if not self.subviews.detalhe then return end   -- a lista dispara on_select durante o init
    if not da_lista then
        for i, r in ipairs(mapa.REGIOES) do
            if r.id == id then self.subviews.lista:setSelected(i) end
        end
    end
    local r = mapa.regiao(id)
    local dono = self.territorios[id]
    local tk = {
        {text = t(r.nome), pen = COLOR_YELLOW}, '  ',
        {text = t(mapa.NOMES_TERRENO[r.terreno] or r.terreno), pen = COLOR_GREY}, '  ',
        {text = t('Dono: '), pen = COLOR_GREY}, {text = t(nome_reino(dono)), pen = CORES_REINO[dono] or COR_NEUTRA},
        NEWLINE,
    }
    local viz = {}
    for _, v in ipairs(mapa.VIZINHOS[id]) do viz[#viz + 1] = t(mapa.regiao(v).nome) end
    tk[#tk + 1] = {text = t('Fronteiras: '), pen = COLOR_GREY}
    tk[#tk + 1] = {text = table.concat(viz, ', '), pen = COLOR_WHITE}
    tk[#tk + 1] = NEWLINE
    local capital = mapa.capital(self.reino)
    if capital then
        local dias, caminho = mapa.rota(capital, id)
        local nomes = {}
        for _, c in ipairs(caminho or {}) do nomes[#nomes + 1] = t(mapa.regiao(c).nome) end
        tk[#tk + 1] = {text = t('Marcha a partir da sua capital: '), pen = COLOR_GREY}
        tk[#tk + 1] = {text = t(num(math.ceil(dias or 0)) .. ' dias'), pen = COLOR_LIGHTCYAN}
        if #nomes > 1 then
            tk[#tk + 1] = NEWLINE
            tk[#tk + 1] = {text = t('Rota: '), pen = COLOR_GREY}
            local largura, max = 6, LARGURA + 36
            for i, n in ipairs(nomes) do
                local parte = (i > 1 and ' > ' or '') .. n
                if largura + #parte > max then
                    tk[#tk + 1] = NEWLINE
                    largura = 0
                end
                tk[#tk + 1] = {text = parte, pen = COLOR_WHITE}
                largura = largura + #parte
            end
        end
    else
        tk[#tk + 1] = {text = t('Escolha um reino para ver os tempos de marcha.'), pen = COLOR_GREY}
    end
    self.subviews.detalhe:setText(tk)
end

-------------------------------------------------------------------------------
-- Tela
-------------------------------------------------------------------------------

MapaTela = defclass(MapaTela, gui.ZScreen)
MapaTela.ATTRS{focus_path = 'terra-media/mapa'}

function MapaTela:init()
    self:addviews{JanelaMapa{}}
end

function MapaTela:onDismiss()
    view = nil
end

if dfhack_flags.module then return end

if not dfhack.isMapLoaded() or not dfhack.world.isFortressMode() then
    qerror('Carregue uma fortaleza primeiro.')
end
view = view and view:raise() or MapaTela{}:show()
