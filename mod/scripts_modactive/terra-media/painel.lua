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
local idioma = reqscript('internal/terra-media/idioma')
local censo = reqscript('internal/terra-media/censo')

local t, num = texto.t, texto.numero
local L = idioma.L

local function controle()
    return reqscript('terra-media')
end

local function mp() return reqscript('internal/terra-media/multiplayer') end

-- {campo, chave do texto}
local ROTULOS_POP, ROTULOS_REC, ROTULOS_IND, ROTULOS_MOD = {}, {}, {}, {}
for _, k in ipairs({'trabalhadores', 'mineiros', 'metalurgicos', 'artesaos', 'soldados', 'nobres', 'criancas'}) do
    ROTULOS_POP[#ROTULOS_POP + 1] = {k, 'pop.' .. k}
end
for _, k in ipairs({'alimentos', 'bebida', 'madeira', 'pedra', 'minerio', 'ferro', 'ouro', 'mithril', 'outros_metais',
                    'armas', 'armaduras', 'roupas', 'tecido', 'gemas'}) do
    ROTULOS_REC[#ROTULOS_REC + 1] = {k, 'recurso.' .. k}
end
for _, k in ipairs({'economia', 'militar', 'recrutamento', 'mineracao', 'metalurgia', 'agricultura'}) do
    ROTULOS_IND[#ROTULOS_IND + 1] = {k, 'indice.' .. k}
end
for _, k in ipairs({'mineracao', 'metalurgia', 'equipamento', 'agricultura', 'militar', 'recrutamento', 'comercio'}) do
    ROTULOS_MOD[#ROTULOS_MOD + 1] = {k, 'modificador.' .. k}
end

-- "rótulo ...... valor (+variação)"
local function linha(tokens, rotulo, valor, variacao, largura)
    local r = t(L(rotulo))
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
    frame = {w = 94, h = 34},
    resizable = true,
}

function PainelReino:init()
    self.frame_title = t(L('painel.titulo'))
    local e = controle().obter_estado()
    self.escolhido = (e and e.sugestao) or reinos.ORDEM[1]

    local cartoes = {}
    for i, id in ipairs(reinos.ORDEM) do
        cartoes[#cartoes + 1] = tema.CartaoReino{frame = {t = 4, l = (i - 1) * 18}, reino = id,
            selecionado = function() return self.escolhido end,
            ao_clicar = function(rid) self:mostrar_descricao(rid) end}
    end

    -- botões do rodapé (lado a lado; a largura depende do idioma)
    local botoes, x = {
        tema.Botao{key = 'CUSTOM_R', label = L('painel.atualizar'),
            on_activate = function() controle().atualizar_censo(); self:atualizar() end},
        tema.Botao{key = 'CUSTOM_M', label = L('botao.mapa'),
            on_activate = function() dfhack.run_script('terra-media/mapa') end},
        tema.Botao{key = 'CUSTOM_D', label = L('botao.diplomacia'),
            on_activate = function() dfhack.run_script('terra-media/diplomacia') end},
        tema.Botao{key = 'CUSTOM_E', label = L('botao.exercito'),
            on_activate = function() dfhack.run_script('terra-media/exercito') end},
        tema.Botao{key = 'CUSTOM_P', label = L('botao.placar'),
            on_activate = function() dfhack.run_script('terra-media/placar') end},
        tema.BotaoIdioma{key = 'CUSTOM_SHIFT_L', depois = reabrir},
    }, 0
    for _, bt in ipairs(botoes) do bt.frame.t = 0 end
    x = tema.enfileirar(botoes)

    local escolha = {
        tema.Secao{frame = {t = 0, l = 0, r = 0}, texto = L('painel.escolha')},
        widgets.WrappedLabel{frame = {t = 1, l = 0, r = 0},
            text_to_wrap = t(L('painel.escolha_texto')),
            text_pen = COLOR_GREY},
    }
    for _, c in ipairs(cartoes) do escolha[#escolha + 1] = c end
    escolha[#escolha + 1] = widgets.Label{view_id = 'descricao', frame = {t = 13, l = 0, r = 0, b = 2},
                                          auto_height = false, text = ''}
    escolha[#escolha + 1] = tema.Botao{frame = {b = 0, l = 0}, key = 'SELECT', label = L('painel.confirmar'),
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
                -- povo e eventos (v0.10): necessidades, regras da raça, acontecimentos
                tema.Botao{frame = {t = 1, r = 0}, key = 'CUSTOM_V', label = L('botao.povo'), cor = COLOR_YELLOW,
                           on_activate = function() dfhack.run_script('terra-media/povo') end},
                -- tecnologias (v0.11): árvore, pesquisa, estruturas e especialização
                tema.Botao{frame = {t = 2, r = 0}, key = 'CUSTOM_T', label = L('botao.tecnologias'), cor = COLOR_LIGHTCYAN,
                           on_activate = function() dfhack.run_script('terra-media/tecnologias') end},
                -- tesouros (v0.13): artefatos, equipamentos e receitas do povo
                tema.Botao{frame = {t = 3, r = 0}, key = 'CUSTOM_U', label = L('botao.tesouros'), cor = COLOR_YELLOW,
                           on_activate = function() dfhack.run_script('terra-media/tesouros') end},
                tema.Secao{frame = {t = 5, l = 0, w = 34}, texto = function() return self.titulo_pop or L('painel.populacao') end},
                widgets.Label{view_id = 'pop', frame = {t = 6, l = 0, w = 34, h = 8}, auto_height = false},
                tema.Secao{frame = {t = 5, l = 37, r = 0}, texto = L('painel.recursos')},
                widgets.Label{view_id = 'rec', frame = {t = 6, l = 37, r = 0, h = 15}, auto_height = false},
                tema.Secao{frame = {t = 15, l = 0, w = 34}, texto = L('painel.indices')},
                widgets.Label{view_id = 'ind', frame = {t = 16, l = 0, w = 34, h = 7}, auto_height = false},
                tema.Secao{frame = {t = 23, l = 0, r = 0}, texto = L('painel.abastecimento')},
                widgets.Label{view_id = 'abast', frame = {t = 24, l = 0, r = 0, h = 4}, auto_height = false},
                widgets.Label{view_id = 'vazio', frame = {t = 6, l = 0, r = 0, h = 2}, auto_height = false},
                widgets.Panel{frame = {b = 0, l = 0, r = 0, h = 1}, subviews = botoes},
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
        tk[#tk + 1] = {text = ('%-14s'):format(t(L(par[2]))), pen = COLOR_GREY}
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
        cab[#cab + 1] = {text = t(L('geral.data', {ano = c.data.ano, dia = c.data.tick // 1200 + 1})), pen = COLOR_GREY}
    end
    self.subviews.cabecalho:setText(cab)
    local tem = c ~= nil
    for _, id in ipairs({'pop', 'rec', 'ind', 'abast'}) do self.subviews[id].visible = tem end
    if not c then
        self.subviews.vazio:setText({{text = t(L('painel.sem_censo')),
                                      pen = COLOR_GREY}})
        return
    end
    self.subviews.vazio:setText('')
    self.titulo_pop = L('painel.populacao_n', {n = c.populacao.total})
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
    local sem_fome = dias and dias >= censo.DIAS_SEM_FOME     -- v0.17: povo que não come (Mordor)
    self.subviews.abast:setText({
        {text = t(L('painel.comida_para') .. ' '), pen = COLOR_GREY},
        {text = t(sem_fome and L('painel.sem_fome') or (dias and L('geral.dias', {n = num(dias)}) or '-')),
         pen = (dias or 0) < 30 and COLOR_RED or COLOR_LIGHTGREEN},
        {text = t(dias and dias < 30 and ('  ' .. L('painel.estoque_baixo')) or ''), pen = COLOR_RED},
        NEWLINE,
        -- onde a fortaleza fica no mundo do DF e a região do mapa estratégico (MUN-06)
        {text = t(e.local_df and L('painel.local_df', {x = e.local_df.x, y = e.local_df.y,
                  regiao = e.local_df.regiao and L('regiao.' .. e.local_df.regiao) or '-'}) or ''), pen = COLOR_GREY},
    })
    -- v0.12: batalha dentro da fortaleza em curso
    local ok, bat = pcall(function() return reqscript('internal/terra-media/multiplayer').batalhas_em_curso() end)
    if ok and #bat > 0 then
        local linhas = {}
        for _, b in ipairs(bat) do
            linhas[#linhas + 1] = {text = t(L('painel.batalha', {reino = L('reino.' .. b.de), vivos = b.vivos,
                total = b.total, dias = b.dias, limite = b.limite or 0})), pen = COLOR_LIGHTRED}
            linhas[#linhas + 1] = NEWLINE
        end
        local atual = {}
        for _, x in ipairs(self.subviews.abast.text) do atual[#atual + 1] = x end
        atual[#atual + 1] = NEWLINE
        for _, x in ipairs(linhas) do atual[#atual + 1] = x end
        self.subviews.abast:setText(atual)
    end
end

-------------------------------------------------------------------------------
-- Tela
-------------------------------------------------------------------------------

-- fecha e reabre o painel (depois de trocar o idioma)
function reabrir()
    if view then view:dismiss() end
    view = nil
    dfhack.run_script('terra-media/painel')
end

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
    desc = 'Botoes do mod Terra-media: painel do reino, sala multiplayer, mapa, diplomacia e exercito.',
    default_pos = {x = 2, y = -7},
    default_enabled = true,
    viewscreens = 'dwarfmode/Default',
    frame = {w = 62, h = 3},
    frame_style = tema.MOLDURA,
    frame_background = gui.CLEAR_PEN,
}

function BotaoReino:init()
    local function diplomacia()
        local n = propostas_pendentes()
        return n > 0 and L('barra.diplomacia_novas', {n = n}) or L('botao.diplomacia')
    end
    local bts, x = {}, 0
    for _, def in ipairs({{'barra.reino', 'terra-media/painel'}, {'barra.sala', 'terra-media/sala'},
                          {'botao.mapa', 'terra-media/mapa'}}) do
        local bt = tema.Botao{frame = {t = 0, l = x}, label = L(def[1]),
                              on_activate = function() dfhack.run_script(def[2]) end}
        bts[#bts + 1] = bt
        x = x + bt.frame.w + 1
    end
    bts[#bts + 1] = tema.Botao{frame = {t = 0, l = x}, label = L('barra.exercito'),
                               on_activate = function() dfhack.run_script('terra-media/exercito') end}
    x = x + bts[#bts].frame.w + 1
    -- por último: o rótulo da diplomacia muda ("(2 novas)") e o espaço do mais longo fica no fim da barra
    bts[#bts + 1] = tema.Botao{frame = {t = 0, l = x, w = #t(L('barra.diplomacia_novas', {n = 9})) + 2},
                               label = diplomacia,
                               cor = function() return propostas_pendentes() > 0 and COLOR_YELLOW or COLOR_WHITE end,
                               on_activate = function() dfhack.run_script('terra-media/diplomacia') end}
    self:addviews(bts)
end

OVERLAY_WIDGETS = {botao = BotaoReino}

if dfhack_flags.module then return end

if not dfhack.isMapLoaded() or not dfhack.world.isFortressMode() then
    qerror(texto.t(L('erro.carregue_fortaleza')))
end
if not controle().obter_estado() then
    qerror(texto.t(L('erro.mod_inativo')))
end
view = view and view:raise() or PainelTela{}:show()
