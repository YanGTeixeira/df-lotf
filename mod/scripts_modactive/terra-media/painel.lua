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
local censo = reqscript('internal/terra-media/censo')
local estado_mod = reqscript('internal/terra-media/estado')

local t, num = texto.t, texto.numero

local function controle()
    return reqscript('terra-media')
end

local ROTULOS_POP = {
    {'trabalhadores', 'Trabalhadores'}, {'mineiros', 'Mineiros'}, {'metalurgicos', 'Metalúrgicos'},
    {'artesaos', 'Artesãos'}, {'soldados', 'Soldados'}, {'nobres', 'Nobres'}, {'criancas', 'Crianças'},
}
local ROTULOS_REC = {
    {'alimentos', 'Alimentos'}, {'bebida', 'Bebida'}, {'madeira', 'Madeira'}, {'pedra', 'Pedra'},
    {'minerio', 'Minério'}, {'ferro', 'Ferro/aço'}, {'ouro', 'Ouro'}, {'mithril', 'Mithril'},
    {'outros_metais', 'Outros metais'}, {'armas', 'Armas'}, {'armaduras', 'Armaduras'}, {'roupas', 'Roupas'}, {'tecido', 'Tecido'},
    {'gemas', 'Gemas'},
}
local ROTULOS_IND = {
    {'economia', 'Economia'}, {'militar', 'Poder militar'}, {'recrutamento', 'Recrutamento'},
    {'mineracao', 'Mineração'}, {'metalurgia', 'Metalurgia'}, {'agricultura', 'Agricultura'},
}

-- monta uma linha "rótulo ..... valor (+variação)"
local function linha(tokens, rotulo, valor, variacao, largura)
    local r = t(rotulo)
    local v = num(valor)
    tokens[#tokens + 1] = {text = r, pen = COLOR_GREY}
    tokens[#tokens + 1] = {text = (' '):rep(math.max(1, largura - #r - #v)) .. v, pen = COLOR_WHITE}
    if variacao and variacao ~= 0 then
        tokens[#tokens + 1] = {text = (' %s%s'):format(variacao > 0 and '+' or '', num(variacao)),
                               pen = variacao > 0 and COLOR_GREEN or COLOR_RED}
    end
    tokens[#tokens + 1] = NEWLINE
end

local function titulo(tokens, s)
    tokens[#tokens + 1] = NEWLINE
    tokens[#tokens + 1] = {text = t(s), pen = COLOR_YELLOW}
    tokens[#tokens + 1] = NEWLINE
end

-------------------------------------------------------------------------------
-- Janela
-------------------------------------------------------------------------------

PainelReino = defclass(PainelReino, widgets.Window)
PainelReino.ATTRS{
    frame_title = 'Terra-media: Reino',
    frame = {w = 56, h = 46},
    frame_inset = 1,
    resizable = true,
}

function PainelReino:init()
    self.frame_title = t('Terra-média: Reino')
    local escolhas = {}
    for _, id in ipairs(reinos.ORDEM) do
        local r = reinos.REINOS[id]
        escolhas[#escolhas + 1] = {
            text = {{text = t(r.nome), pen = COLOR_WHITE}, ' - ', {text = t(r.povo), pen = COLOR_GREY}},
            id = id,
        }
    end

    self:addviews{
        widgets.Panel{
            view_id = 'escolha',
            visible = function() return not controle().obter_reino() end,
            subviews = {
                widgets.WrappedLabel{
                    frame = {t = 0, l = 0},
                    text_to_wrap = t('Escolha o reino que esta fortaleza representa. '
                        .. 'A escolha define as forças e fraquezas do seu povo.'),
                },
                widgets.List{
                    view_id = 'lista',
                    frame = {t = 3, l = 0, h = 6},
                    choices = escolhas,
                    on_select = function(_, choice) self:mostrar_descricao(choice.id) end,
                    on_submit = function(_, choice) self:confirmar(choice.id) end,
                },
                widgets.WrappedLabel{
                    view_id = 'descricao',
                    frame = {t = 10, l = 0},
                    text_to_wrap = '',
                },
                widgets.HotkeyLabel{
                    frame = {b = 0, l = 0},
                    key = 'SELECT',
                    label = t('Confirmar reino'),
                    on_activate = function()
                        local _, choice = self.subviews.lista:getSelected()
                        if choice then self:confirmar(choice.id) end
                    end,
                },
            },
        },
        widgets.Panel{
            view_id = 'resumo_painel',
            visible = function() return controle().obter_reino() ~= nil end,
            subviews = {
                widgets.Label{view_id = 'resumo', frame = {t = 0, l = 0}, auto_height = false},
                widgets.HotkeyLabel{
                    frame = {b = 0, l = 0},
                    key = 'CUSTOM_R',
                    label = t('Atualizar censo'),
                    on_activate = function() controle().atualizar_censo(); self:atualizar() end,
                },
            },
        },
    }

    local e = controle().obter_estado()
    if e and e.sugestao then
        for i, c in ipairs(escolhas) do
            if c.id == e.sugestao then self.subviews.lista:setSelected(i) end
        end
    end
    local _, sel = self.subviews.lista:getSelected()
    if sel then self:mostrar_descricao(sel.id) end
    self:atualizar()
end

function PainelReino:mostrar_descricao(id)
    local r = reinos.obter(id)
    if not r or not self.subviews.descricao then return end
    local mods = {}
    for _, par in ipairs({{'mineracao', 'Mineração'}, {'metalurgia', 'Metalurgia'}, {'agricultura', 'Agricultura'},
                          {'militar', 'Militar'}, {'recrutamento', 'Recrutamento'}, {'comercio', 'Comércio'}}) do
        local v = r.modificadores[par[1]] or 1.0
        mods[#mods + 1] = ('%s %+d%%'):format(par[2], math.floor((v - 1) * 100 + 0.5))
    end
    self.subviews.descricao.text_to_wrap = t(r.titulo .. '. ' .. r.descricao .. '\n\n' .. table.concat(mods, ', '))
    -- durante o init a janela ainda não tem layout; o primeiro layout já usa o texto novo
    if self.frame_body then self:updateLayout() end
end

function PainelReino:confirmar(id)
    local mp = reqscript('internal/terra-media/multiplayer')
    if mp.estado().papel then
        -- em uma sala, o reino é escolhido pelo servidor (evita dois jogadores com o mesmo reino)
        mp.escolher_reino(id)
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
    local tk = {}
    tk[#tk + 1] = {text = t(r.nome), pen = COLOR_LIGHTCYAN}
    tk[#tk + 1] = {text = t(' — ' .. r.titulo), pen = COLOR_CYAN}
    tk[#tk + 1] = NEWLINE
    if c and c.fortaleza then
        tk[#tk + 1] = {text = t(('%s, %s'):format(c.fortaleza.site_nome, c.fortaleza.mundo)), pen = COLOR_GREY}
        tk[#tk + 1] = NEWLINE
        tk[#tk + 1] = {text = t(('Ano %d, dia %d'):format(c.data.ano, c.data.tick // 1200 + 1)), pen = COLOR_GREY}
        tk[#tk + 1] = NEWLINE
    end
    if not c then
        tk[#tk + 1] = t('Sem censo ainda.')
        self.subviews.resumo:setText(tk)
        return
    end
    local W = 28
    titulo(tk, ('População: %d'):format(c.populacao.total))
    for _, p in ipairs(ROTULOS_POP) do
        linha(tk, p[2], c.populacao[p[1]], estado_mod.variacao(e, 'populacao', p[1]), W)
    end
    titulo(tk, 'Recursos')
    for _, p in ipairs(ROTULOS_REC) do
        linha(tk, p[2], c.recursos[p[1]], estado_mod.variacao(e, 'recursos', p[1]), W)
    end
    titulo(tk, 'Índices estratégicos')
    for _, p in ipairs(ROTULOS_IND) do
        linha(tk, p[2], c.indices[p[1]], nil, W)
    end
    tk[#tk + 1] = NEWLINE
    local dias = c.abastecimento_dias
    tk[#tk + 1] = {text = t('Abastecimento estimado: '), pen = COLOR_GREY}
    tk[#tk + 1] = {text = t(dias and (num(dias) .. ' dias') or '-'),
                   pen = (dias or 0) < 30 and COLOR_LIGHTRED or COLOR_LIGHTGREEN}
    self.subviews.resumo:setText(tk)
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
-- Botão no mapa da fortaleza (overlay)
-------------------------------------------------------------------------------

BotaoReino = defclass(BotaoReino, overlay.OverlayWidget)
BotaoReino.ATTRS{
    desc = 'Botoes do mod Terra-media: painel do reino, sala multiplayer, mapa e diplomacia.',
    default_pos = {x = 2, y = -7},
    default_enabled = true,
    viewscreens = 'dwarfmode/Default',
    frame = {w = 37, h = 3},
    frame_style = gui.FRAME_MEDIUM,
    frame_background = gui.CLEAR_PEN,
}

function BotaoReino:init()
    self:addviews{
        widgets.TextButton{
            frame = {t = 0, l = 0},
            label = 'Reino',
            on_activate = function() dfhack.run_script('terra-media/painel') end,
        },
        widgets.TextButton{
            frame = {t = 0, l = 8},
            label = 'Sala',
            on_activate = function() dfhack.run_script('terra-media/sala') end,
        },
        widgets.TextButton{
            frame = {t = 0, l = 15},
            label = 'Mapa',
            on_activate = function() dfhack.run_script('terra-media/mapa') end,
        },
        widgets.TextButton{
            frame = {t = 0, l = 22},
            label = 'Diplomacia',
            on_activate = function() dfhack.run_script('terra-media/diplomacia') end,
        },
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
