-- Painel do reino (Terra-média: Reinos)
--@ module = true

--[====[
terra-media/painel
==================
Abre o painel do seu reino: escolha do reino, população, recursos e índices estratégicos.
]====]

local gui = require('gui')
local widgets = require('gui.widgets')
local overlay = require('plugins.overlay')
local texto = reqscript('internal/terra-media/texto')
local reinos = reqscript('internal/terra-media/reinos')
local estado_mod = reqscript('internal/terra-media/estado')
local tema = reqscript('internal/terra-media/tema')

local t, num = texto.t, texto.numero

local function controle()
    return reqscript('terra-media')
end

local function mp() return reqscript('internal/terra-media/multiplayer') end

local ROTULOS_POP = {
    {'trabalhadores', 'Trabalhadores'}, {'mineiros', 'Mineiros'}, {'metalurgicos', 'Metalúrgicos'},
    {'artesaos', 'Artesãos'}, {'soldados', 'Soldados'}, {'nobres', 'Nobres'}, {'criancas', 'Crianças'},
}
local ROTULOS_REC = {
    {'alimentos', 'Alimentos'}, {'bebida', 'Bebida'}, {'madeira', 'Madeira'}, {'pedra', 'Pedra'},
    {'minerio', 'Minério'}, {'ferro', 'Ferro/aço'}, {'ouro', 'Ouro'}, {'mithril', 'Mithril'},
    {'outros_metais', 'Outros metais'}, {'armas', 'Armas'}, {'armaduras', 'Armaduras'}, {'roupas', 'Roupas'},
    {'tecido', 'Tecido'}, {'gemas', 'Gemas'},
}
local ROTULOS_IND = {
    {'economia', 'Economia'}, {'militar', 'Poder militar'}, {'recrutamento', 'Recrutamento'},
    {'mineracao', 'Mineração'}, {'metalurgia', 'Metalurgia'}, {'agricultura', 'Agricultura'},
}
local ROTULOS_MOD = {
    {'mineracao', 'Mineração'}, {'metalurgia', 'Metalurgia'}, {'equipamento', 'Equipamento'},
    {'agricultura', 'Agricultura'}, {'militar', 'Militar'}, {'recrutamento', 'Recrutamento'},
    {'comercio', 'Comércio'},
}

-- "rótulo ...... valor (+variação)"
local function linha(tokens, rotulo, valor, variacao, largura)
    local r = t(rotulo)
    local v = num(math.floor((valor or 0) + 0.5))
    tokens[#tokens + 1] = {text = r, pen = COLOR_GREY}
    tokens[#tokens + 1] = {text = (' '):rep(math.max(1, largura - #r - #v)) .. v, pen = COLOR_WHITE}
    if variacao and variacao ~= 0 then
        tokens[#tokens + 1] = {text = (' %s%s'):format(variacao > 0 and '+' or '', num(variacao)),
                               pen = variacao > 0 and COLOR_GREEN or COLOR_RED}
    end
    tokens[#tokens + 1] = NEWLINE
end

-------------------------------------------------------------------------------
-- Janela
-------------------------------------------------------------------------------

PainelReino = defclass(PainelReino, tema.Janela)
PainelReino.ATTRS{
    frame = {w = 76, h = 34},
    resizable = true,
}

function PainelReino:init()
    self.frame_title = t('Seu reino')
    local e = controle().obter_estado()
    self.escolhido = (e and e.sugestao) or reinos.ORDEM[1]

    local cartoes = {}
    for i, id in ipairs(reinos.ORDEM) do
        cartoes[#cartoes + 1] = tema.CartaoReino{frame = {t = 4, l = (i - 1) * 18}, reino = id,
            selecionado = function() return self.escolhido end,
            ao_clicar = function(rid) self:mostrar_descricao(rid) end}
    end

    local escolha = {
        tema.Secao{frame = {t = 0, l = 0, r = 0}, texto = 'Escolha seu reino'},
        widgets.WrappedLabel{frame = {t = 1, l = 0, r = 0},
            text_to_wrap = t('Esta fortaleza será a capital do reino escolhido. Cada povo tem forças e fraquezas. '
                .. 'Clique num brasão (ou use as setas).'),
            text_pen = COLOR_GREY},
    }
    for _, c in ipairs(cartoes) do escolha[#escolha + 1] = c end
    escolha[#escolha + 1] = widgets.Label{view_id = 'descricao', frame = {t = 13, l = 0, r = 0, b = 2},
                                          auto_height = false, text = ''}
    escolha[#escolha + 1] = tema.Botao{frame = {b = 0, l = 0}, key = 'SELECT', label = 'Confirmar reino',
                                       on_activate = function() self:confirmar(self.escolhido) end}

    self:addviews{
        widgets.Panel{
            view_id = 'escolha',
            visible = function() return not controle().obter_reino() end,
            subviews = escolha,
        },
        widgets.Panel{
            view_id = 'resumo_painel',
            visible = function() return controle().obter_reino() ~= nil end,
            subviews = {
                tema.Brasao{frame = {t = 0, l = 0}, reino = function() return (controle().obter_estado() or {}).reino end},
                widgets.Label{view_id = 'cabecalho', frame = {t = 0, l = 8, r = 0, h = 4}, auto_height = false},
                tema.Secao{frame = {t = 5, l = 0, w = 34}, texto = function() return self.titulo_pop or 'População' end},
                widgets.Label{view_id = 'pop', frame = {t = 6, l = 0, w = 34, h = 8}, auto_height = false},
                tema.Secao{frame = {t = 5, l = 37, r = 0}, texto = 'Recursos'},
                widgets.Label{view_id = 'rec', frame = {t = 6, l = 37, r = 0, h = 15}, auto_height = false},
                tema.Secao{frame = {t = 15, l = 0, w = 34}, texto = 'Índices estratégicos'},
                widgets.Label{view_id = 'ind', frame = {t = 16, l = 0, w = 34, h = 7}, auto_height = false},
                tema.Secao{frame = {t = 23, l = 0, r = 0}, texto = 'Abastecimento'},
                widgets.Label{view_id = 'abast', frame = {t = 24, l = 0, r = 0, h = 2}, auto_height = false},
                widgets.Label{view_id = 'vazio', frame = {t = 6, l = 0, r = 0, h = 2}, auto_height = false},
                tema.Botao{frame = {b = 0, l = 0}, key = 'CUSTOM_R', label = 'Atualizar censo',
                    on_activate = function() controle().atualizar_censo(); self:atualizar() end},
                tema.Botao{frame = {b = 0, l = 21}, key = 'CUSTOM_M', label = 'Mapa',
                    on_activate = function() dfhack.run_script('terra-media/mapa') end},
                tema.Botao{frame = {b = 0, l = 31}, key = 'CUSTOM_D', label = 'Diplomacia',
                    on_activate = function() dfhack.run_script('terra-media/diplomacia') end},
            },
        },
    }
    self:mostrar_descricao(self.escolhido)
    self:atualizar()
end

function PainelReino:mostrar_descricao(id)
    local r = reinos.obter(id)
    if not r then return end
    self.escolhido = id
    local tk = {{text = t(r.nome .. ' — ' .. r.titulo), pen = tema.cor_reino(id)}, NEWLINE,
                {text = t(r.povo), pen = COLOR_GREY}, NEWLINE, NEWLINE}
    -- descrição quebrada à mão (Label não quebra linhas)
    local larg, atual = 70, ''
    for palavra in r.descricao:gmatch('%S+') do
        if #atual + #palavra + 1 > larg then
            tk[#tk + 1] = {text = t(atual), pen = COLOR_WHITE}; tk[#tk + 1] = NEWLINE
            atual = palavra
        else
            atual = (#atual > 0 and (atual .. ' ') or '') .. palavra
        end
    end
    tk[#tk + 1] = {text = t(atual), pen = COLOR_WHITE}
    tk[#tk + 1] = NEWLINE
    tk[#tk + 1] = NEWLINE
    for i, par in ipairs(ROTULOS_MOD) do
        local v = math.floor(((r.modificadores[par[1]] or 1.0) - 1) * 100 + 0.5)
        local cor = v > 0 and COLOR_LIGHTGREEN or v < 0 and COLOR_RED or COLOR_GREY
        tk[#tk + 1] = {text = ('%-14s'):format(t(par[2])), pen = COLOR_GREY}
        tk[#tk + 1] = {text = ('%+4d%%   '):format(v), pen = cor}
        if i % 3 == 0 then tk[#tk + 1] = NEWLINE end
    end
    if self.subviews.descricao then self.subviews.descricao:setText(tk) end
end

function PainelReino:onInput(keys)
    if self.subviews.escolha.visible ~= false and not controle().obter_reino() then
        local passo = keys.KEYBOARD_CURSOR_LEFT and -1 or keys.KEYBOARD_CURSOR_RIGHT and 1
        if passo then
            local i = 1
            for k, id in ipairs(reinos.ORDEM) do if id == self.escolhido then i = k end end
            i = (i - 1 + passo) % #reinos.ORDEM + 1
            self:mostrar_descricao(reinos.ORDEM[i])
            return true
        end
    end
    return PainelReino.super.onInput(self, keys)
end

function PainelReino:confirmar(id)
    if not id then return end
    if mp().estado().papel then
        -- em uma sala, o reino é escolhido pelo servidor (evita dois jogadores com o mesmo reino)
        mp().escolher_reino(id)
    else
        controle().escolher_reino(id)
    end
    self:atualizar()
end

function PainelReino:atualizar()
    local e = controle().obter_estado()
    local r = controle().obter_reino()
    if not e or not r then return end
    local c = e.ultimo_censo
    local cab = {{text = t(r.nome), pen = tema.cor_reino(e.reino)}, {text = t(' — ' .. r.titulo), pen = COLOR_GREY},
                 NEWLINE, {text = t(r.povo), pen = COLOR_GREY}, NEWLINE}
    if c and c.fortaleza then
        cab[#cab + 1] = {text = t(('%s, %s'):format(c.fortaleza.site_nome, c.fortaleza.mundo)), pen = COLOR_WHITE}
        cab[#cab + 1] = NEWLINE
        cab[#cab + 1] = {text = t(('Ano %d, dia %d'):format(c.data.ano, c.data.tick // 1200 + 1)), pen = COLOR_GREY}
    end
    self.subviews.cabecalho:setText(cab)
    local tem = c ~= nil
    for _, id in ipairs({'pop', 'rec', 'ind', 'abast'}) do self.subviews[id].visible = tem end
    if not c then
        self.subviews.vazio:setText({{text = t('Ainda sem censo. Ele roda todo dia de jogo, ou use "Atualizar censo".'),
                                      pen = COLOR_GREY}})
        return
    end
    self.subviews.vazio:setText('')
    self.titulo_pop = ('População: %d'):format(c.populacao.total)
    local W = 26
    local tk = {}
    for _, p in ipairs(ROTULOS_POP) do linha(tk, p[2], c.populacao[p[1]], estado_mod.variacao(e, 'populacao', p[1]), W) end
    self.subviews.pop:setText(tk)
    tk = {}
    for _, p in ipairs(ROTULOS_REC) do linha(tk, p[2], c.recursos[p[1]], estado_mod.variacao(e, 'recursos', p[1]), W) end
    self.subviews.rec:setText(tk)
    tk = {}
    for _, p in ipairs(ROTULOS_IND) do linha(tk, p[2], c.indices[p[1]], nil, W) end
    self.subviews.ind:setText(tk)
    local dias = c.abastecimento_dias
    self.subviews.abast:setText({
        {text = t('Comida e bebida para '), pen = COLOR_GREY},
        {text = t(dias and (num(dias) .. ' dias') or '-'), pen = (dias or 0) < 30 and COLOR_RED or COLOR_LIGHTGREEN},
        {text = t(dias and dias < 30 and '  — estoque baixo!' or ''), pen = COLOR_RED},
    })
end

-------------------------------------------------------------------------------
-- Tela
-------------------------------------------------------------------------------

PainelTela = defclass(PainelTela, gui.ZScreen)
PainelTela.ATTRS{focus_path = 'terra-media/painel'}

function PainelTela:init()
    self:addviews{PainelReino{}}
end

function PainelTela:onDismiss()
    view = nil
end

-------------------------------------------------------------------------------
-- Barra de botões no mapa da fortaleza (overlay)
-------------------------------------------------------------------------------

-- propostas recebidas esperando resposta
local function propostas_pendentes()
    local ok, n = pcall(function()
        local e = mp().estado()
        local pub = e.sala and e.sala.diplomacia
        local eu = e.eu and e.eu.reino
        local q = 0
        for _, p in ipairs(pub and pub.propostas or {}) do if p.para == eu then q = q + 1 end end
        return q
    end)
    return ok and n or 0
end

BotaoReino = defclass(BotaoReino, overlay.OverlayWidget)
BotaoReino.ATTRS{
    desc = 'Botoes do mod Terra-media: painel do reino, sala multiplayer, mapa e diplomacia.',
    default_pos = {x = 2, y = -7},
    default_enabled = true,
    viewscreens = 'dwarfmode/Default',
    frame = {w = 48, h = 3},
    frame_style = tema.MOLDURA,
    frame_background = gui.CLEAR_PEN,
}

function BotaoReino:init()
    self:addviews{
        tema.Botao{frame = {t = 0, l = 0, w = 7}, label = 'Reino',
                   on_activate = function() dfhack.run_script('terra-media/painel') end},
        tema.Botao{frame = {t = 0, l = 8, w = 6}, label = 'Sala',
                   on_activate = function() dfhack.run_script('terra-media/sala') end},
        tema.Botao{frame = {t = 0, l = 15, w = 6}, label = 'Mapa',
                   on_activate = function() dfhack.run_script('terra-media/mapa') end},
        tema.Botao{frame = {t = 0, l = 22, w = 24},
                   label = function()
                       local n = propostas_pendentes()
                       return n > 0 and ('Diplomacia (' .. n .. ' nova' .. (n > 1 and 's' or '') .. ')') or 'Diplomacia'
                   end,
                   cor = function() return propostas_pendentes() > 0 and COLOR_YELLOW or COLOR_WHITE end,
                   on_activate = function() dfhack.run_script('terra-media/diplomacia') end},
    }
end

OVERLAY_WIDGETS = {botao = BotaoReino}

if dfhack_flags.module then return end

if not dfhack.isMapLoaded() or not dfhack.world.isFortressMode() then
    qerror('Carregue uma fortaleza primeiro.')
end
if not controle().obter_estado() then
    qerror('O mod Terra-media nao esta ativo nesta fortaleza.')
end
view = view and view:raise() or PainelTela{}:show()
