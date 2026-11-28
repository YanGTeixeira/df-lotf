--@ module = true
-- Tema visual do mod: texturas da arte (mod/arte), moldura, cores e widgets temáticos.
-- Tudo que é desenho fica aqui; as telas só montam widgets. Sem modo gráfico, cai para texto.

local gui = require('gui')
local widgets = require('gui.widgets')
local arte = reqscript('internal/terra-media/mapa_arte')
local texto = reqscript('internal/terra-media/texto')
local idioma = reqscript('internal/terra-media/idioma')
local animacao = reqscript('internal/terra-media/animacao')

local t = texto.t
local L = idioma.L
local dscreen = dfhack.screen

-- texturas carregadas sobrevivem a recarregar o script (o env é recriado, package.loaded não)
local CACHE = package.loaded['terra-media/texturas'] or {}
package.loaded['terra-media/texturas'] = CACHE

-------------------------------------------------------------------------------
-- Cores
-------------------------------------------------------------------------------

COR = {
    titulo = COLOR_YELLOW, secao = COLOR_BROWN, texto = COLOR_WHITE, suave = COLOR_GREY,
    apagado = COLOR_DARKGREY, bom = COLOR_LIGHTGREEN, ruim = COLOR_RED, aviso = COLOR_YELLOW,
    info = COLOR_LIGHTCYAN,
}
COR_REINO = {
    erebor = COLOR_YELLOW, gondor = COLOR_LIGHTCYAN, lothlorien = COLOR_LIGHTGREEN, mordor = COLOR_RED,
}
COR_NEUTRA = COLOR_GREY

function cor_reino(id) return COR_REINO[id] or COR_NEUTRA end

-------------------------------------------------------------------------------
-- Texturas
-------------------------------------------------------------------------------

-- arte com texto desenhado (mapa, estandarte) tem um arquivo por idioma: {arquivos = {pt=, en=}}
function arquivo_do_idioma(def)
    local a = def.arquivos
    return a and (a[idioma.atual()] or a[idioma.PADRAO]) or def.arquivo
end

function graficos()
    return dfhack.screen.inGraphicsMode()
end

-- pasta do mod instalado (onde fica arte/)
function raiz_mod()
    if CACHE.raiz then return CACHE.raiz end
    local p = dfhack.internal.findScript('internal/terra-media/tema.lua')
    if not p then return nil end
    CACHE.raiz = p:gsub('[/\\]scripts_modinstalled[/\\].*$', '')
    return CACHE.raiz
end

-- handles de um arquivo de arte fatiado em peças de tw x th pixels
function tileset(arquivo, tw, th)
    local chave = ('%s@%dx%d'):format(arquivo, tw, th)
    local raiz = raiz_mod()
    -- a pasta do mod muda ao carregar/sair de um mundo (mods/ x data/installed_mods/)
    local c = CACHE[chave]
    if c then return c end
    if not raiz then return nil end
    local ok, h = pcall(dfhack.textures.loadTileset, raiz .. '/arte/' .. arquivo, tw, th, true)
    if not ok or not h or #h == 0 then return nil end
    CACHE[chave] = h
    return h
end

function texpos(arquivo, tw, th, i)
    local h = tileset(arquivo, tw, th)
    local handle = h and h[i]
    return handle and dfhack.textures.getTexposByHandle(handle) or nil
end

local CW, CH = arte.CELULA_PX.w, arte.CELULA_PX.h

-- índice (1-based) de um marcador pelo nome
local INDICE_MARCADOR = {}
for i, n in ipairs(arte.MARCADORES) do INDICE_MARCADOR[n] = i end

function tp_marcador(nome)
    local i = INDICE_MARCADOR[nome]
    return i and texpos(arte.ARQUIVO_MARCADORES, CW, CH, i)
end

-- pinta um bloco de w x h células tirado de uma imagem com `colunas` células por linha
function pintar_bloco(arquivo, colunas, origem_x, origem_y, x, y, w, h, rect)
    local hs = tileset(arquivo, CW, CH)
    if not hs then return false end
    for cy = 0, h - 1 do
        local sy = y + cy
        if not rect or (sy >= rect.y1 and sy <= rect.y2) then
            for cx = 0, w - 1 do
                local sx = x + cx
                if not rect or (sx >= rect.x1 and sx <= rect.x2) then
                    local handle = hs[(origem_y + cy) * colunas + origem_x + cx + 1]
                    if handle then
                        dscreen.paintTile(dfhack.pen.parse{tile = dfhack.textures.getTexposByHandle(handle),
                            ch = 32, write_to_lower = true}, sx, sy)
                    end
                end
            end
        end
    end
    return true
end

-- área visível (absoluta) de um Painter
function recorte(dc)
    return {x1 = dc.clip_x1, y1 = dc.clip_y1, x2 = dc.clip_x2, y2 = dc.clip_y2}
end

-- pinta uma peça transparente por cima do que já está na célula
function pintar_sobre(tp, sx, sy)
    if tp then dscreen.paintTile(dfhack.pen.parse{tile = tp, ch = 32, keep_lower = true}, sx, sy) end
end

-------------------------------------------------------------------------------
-- Moldura (mesmo formato das molduras do DFHack: atlas 7x3)
-------------------------------------------------------------------------------

local function tp_moldura(i)
    return texpos(arte.ARQUIVO_MOLDURA, 16, 24, i)
end

local function caneta(i, ch)
    return dfhack.pen.parse{tile = function() return tp_moldura(i) end, ch = ch, fg = COLOR_BROWN, bg = COLOR_BLACK}
end

function MOLDURA()
    local f = {
        frame_pen = dfhack.pen.parse{ch = 206, fg = COLOR_BROWN, bg = COLOR_BLACK},
        title_pen = dfhack.pen.parse{fg = COLOR_BLACK, bg = COLOR_BROWN},
        inactive_title_pen = dfhack.pen.parse{fg = COLOR_BROWN, bg = COLOR_BLACK},
        signature_pen = false,
        paused_pen = dfhack.pen.parse{fg = COLOR_RED, bg = COLOR_BLACK},
        t_frame_pen = caneta(2, 205), l_frame_pen = caneta(8, 186), b_frame_pen = caneta(16, 205),
        r_frame_pen = caneta(10, 186), lt_frame_pen = caneta(1, 201), lb_frame_pen = caneta(15, 200),
        rt_frame_pen = caneta(3, 187), rb_frame_pen = caneta(17, 188),
        tTi_frame_pen = caneta(21, 203), bTi_frame_pen = caneta(20, 202), lTi_frame_pen = caneta(19, 204),
        rTi_frame_pen = caneta(18, 185), tTe_frame_pen = caneta(11, 203), bTe_frame_pen = caneta(12, 202),
        lTe_frame_pen = caneta(13, 204), rTe_frame_pen = caneta(14, 185),
        v_frame_pen = caneta(5, 179), h_frame_pen = caneta(6, 196), x_frame_pen = caneta(4, 197),
    }
    return f
end

-------------------------------------------------------------------------------
-- Widgets
-------------------------------------------------------------------------------

-- Janela com a moldura do mod
Janela = defclass(Janela, widgets.Window)
Janela.ATTRS{frame_style = MOLDURA, frame_inset = 1}

-- Título de seção: "~ Texto ~~~~~~~~"
Secao = defclass(Secao, widgets.Widget)
Secao.ATTRS{texto = '', frame = {h = 1}}

function Secao:onRenderBody(dc)
    local s = t(type(self.texto) == 'function' and self.texto() or self.texto)
    local w = self.frame_body.width
    dc:seek(0, 0):string('~ ', COLOR_BROWN):string(s, COLOR_YELLOW):string(' ', COLOR_BROWN)
    local resto = w - #s - 3
    if resto > 0 then dc:string(('~'):rep(resto), COLOR_BROWN) end
end

-- Botão clicável com atalho; desabilitado aparece apagado (e explica o motivo ao clicar)
Botao = defclass(Botao, widgets.Panel)
Botao.ATTRS{
    label = '',
    key = DEFAULT_NIL,
    on_activate = DEFAULT_NIL,
    enabled = DEFAULT_NIL,       -- função ou booleano
    motivo = DEFAULT_NIL,        -- função: texto exibido quando desabilitado e clicado
    cor = COLOR_WHITE,           -- cor ou função
    rotulos = DEFAULT_NIL,       -- rótulo variável (função): lista dos rótulos possíveis, para a largura
    frame = {h = 1},
}

function Botao:init()
    -- cópia própria: o padrão do ATTRS é UMA tabela compartilhada por todas as instâncias
    -- (sem isso, posicionar um botão move todos os outros criados sem frame)
    self.frame = copyall(self.frame or {})
    if not self.frame.h and not (self.frame.t and self.frame.b) then self.frame.h = 1 end
    self.largura_tecla = 0
    if self.key then
        local ok, s = pcall(dfhack.screen.getKeyDisplay, df.interface_key[self.key])
        self.largura_tecla = ok and s and (#s + 1) or 2
    end
    if not self.frame.w and not (self.frame.l and self.frame.r) then
        if type(self.label) == 'string' then
            self.frame.w = #t(self.label) + self.largura_tecla + 2
        elseif self.rotulos then
            -- rótulo variável: largura do mais longo dos rótulos possíveis (a área clicável não passa do botão)
            local w = 0
            for _, r in ipairs(self.rotulos) do w = math.max(w, #t(r)) end
            self.frame.w = w + self.largura_tecla + 2
        end
    end
    self:addviews{
        widgets.HotkeyLabel{
            view_id = 'rot',
            frame = {t = 0, l = 1, r = 1},
            key = self.key,
            key_sep = ' ',
            label = type(self.label) == 'function' and function() return t(self.label()) end or t(self.label),
            text_pen = type(self.cor) == 'function' and self.cor() or self.cor,
            text_hpen = dfhack.pen.parse{fg = COLOR_BLACK, bg = COLOR_YELLOW},
            enabled = self.enabled,
            on_activate = function() self:ativar() end,
        },
    }
end

function Botao:habilitado()
    local e = self.enabled
    if type(e) == 'function' then return e() end
    return e == nil or e
end

function Botao:ativar()
    if not self:habilitado() then return end
    if self.on_activate then self.on_activate() end
end

function Botao:onInput(keys)
    if keys._MOUSE_L and self:getMousePos() and not self:habilitado() and self.motivo then
        local m = self.motivo()
        if m then mensagem(L('geral.indisponivel'), idioma.ler(m), COLOR_YELLOW) end
        return true
    end
    return Botao.super.onInput(self, keys)
end

function Botao:onRenderBody(dc)
    if type(self.cor) == 'function' then self.subviews.rot.text_pen = self.cor() end
    local cor = self:habilitado() and COLOR_BROWN or COLOR_DARKGREY
    local w = self.frame_body.width
    if type(self.label) == 'function' then   -- rótulo variável: o colchete acompanha o texto
        w = math.min(w, #t(self.label()) + self.largura_tecla + 2)
    end
    dc:seek(0, 0):char('[', cor)
    dc:seek(w - 1, 0):char(']', cor)
end

-- põe os botões lado a lado a partir da coluna x (1 coluna entre eles); devolve a coluna seguinte
function enfileirar(botoes, x)
    x = x or 0
    for _, bt in ipairs(botoes) do
        bt.frame.l = x
        x = x + (bt.frame.w or 0) + 1
    end
    return x
end

-- Bloco de imagem (atlas de células 20x32). Sem gráficos, não desenha nada.
Imagem = defclass(Imagem, widgets.Widget)
Imagem.ATTRS{
    arquivo = DEFAULT_NIL,
    colunas = 1,          -- células por linha no arquivo
    origem = {x = 0, y = 0},
    largura = 1, altura = 1,
}

function Imagem:origem_atual() return self.origem end

function Imagem:onRenderBody(dc)
    if not graficos() then return end
    local o = self:origem_atual()
    if not o then return end
    pintar_bloco(self.arquivo, self.colunas, o.x, o.y, dc.x1, dc.y1, self.largura, self.altura, recorte(dc))
end

-- Brasão de um reino (6x4 células). `reino` pode ser função.
local INDICE_BRASAO = {}
for i, n in ipairs(arte.BRASOES) do INDICE_BRASAO[n] = i end

Brasao = defclass(Brasao, Imagem)
Brasao.ATTRS{reino = DEFAULT_NIL}

function Brasao:init()
    self.arquivo = arte.ARQUIVO_BRASOES
    self.largura, self.altura = arte.BRASAO_CELULAS.w, arte.BRASAO_CELULAS.h
    self.colunas = arte.BRASAO_CELULAS.w * #arte.BRASOES
    self.frame = self.frame or {}
    self.frame.w, self.frame.h = self.largura, self.altura
end

function Brasao:origem_atual()
    local r = self.reino
    if type(r) == 'function' then r = r() end
    local i = INDICE_BRASAO[r or 'neutro'] or INDICE_BRASAO.neutro
    -- v0.15 (ART-06): de tempos em tempos uma faixa de luz cruza o escudo
    local q = animacao.quadro_brilho(dfhack.getTickCount(), arte.BRASAO_QUADROS or 1)
    return {x = (i - 1) * arte.BRASAO_CELULAS.w, y = q * arte.BRASAO_CELULAS.h}
end

-- Estandarte com o nome do mod
Estandarte = defclass(Estandarte, Imagem)

function Estandarte:init()
    self.arquivo = arquivo_do_idioma(arte.ESTANDARTE)
    self.largura, self.altura, self.colunas = arte.ESTANDARTE.w, arte.ESTANDARTE.h, arte.ESTANDARTE.w
    self.frame = self.frame or {}
    self.frame.w, self.frame.h = self.largura, self.altura
end

-- v0.15 (ART-06): a faixa tremula (quadros um embaixo do outro no arquivo)
function Estandarte:origem_atual()
    return {x = 0, y = animacao.quadro_estandarte(dfhack.getTickCount(), arte.ESTANDARTE.quadros or 1) * self.altura}
end

function Estandarte:onRenderBody(dc)
    if graficos() then return Estandarte.super.onRenderBody(self, dc) end
    local nome = t(L('mod.nome'))
    dc:seek(math.max(0, (self.largura - #nome) // 2), 1):string(nome, COLOR_YELLOW)
end

-- converte uma lista de partes {texto, cor} em tokens de Label (texto já em UTF-8)
function tokens(partes)
    local tk = {}
    for _, p in ipairs(partes) do
        if p == NEWLINE then tk[#tk + 1] = NEWLINE
        elseif type(p) == 'string' then tk[#tk + 1] = t(p)
        else tk[#tk + 1] = {text = t(p[1]), pen = p[2]} end
    end
    return tk
end

-------------------------------------------------------------------------------
-- Diálogos com a moldura do mod
-------------------------------------------------------------------------------

JanelaDialogo = defclass(JanelaDialogo, Janela)
JanelaDialogo.ATTRS{
    texto = '',          -- string (UTF-8) ou tokens
    cor = COLOR_WHITE,
    botoes = {},         -- {{label=, key=, cor=, fn=}}
    largura = 60,
}

function JanelaDialogo:init()
    local corpo
    if type(self.texto) == 'table' then
        corpo = widgets.Label{frame = {t = 0, l = 0, r = 0}, text = self.texto}
    else
        corpo = widgets.WrappedLabel{frame = {t = 0, l = 0, r = 0}, text_to_wrap = t(self.texto), text_pen = self.cor}
    end
    local vistas = {corpo}
    local x = 0
    for _, b in ipairs(self.botoes) do
        local bt = Botao{frame = {b = 0, l = x}, label = b.label, key = b.key, cor = b.cor or COLOR_WHITE,
            on_activate = function()
                self.parent_view:dismiss()
                if b.fn then b.fn() end
            end}
        x = x + bt.frame.w + 1
        vistas[#vistas + 1] = bt
    end
    self:addviews(vistas)
    -- altura pelo texto
    local linhas
    if type(self.texto) == 'table' then
        linhas = 1
        for _, tk in ipairs(self.texto) do if tk == NEWLINE then linhas = linhas + 1 end end
    else
        linhas = #require('utils').split_string(t(self.texto), '\n')
        linhas = linhas + #t(self.texto) // (self.largura - 4)
    end
    self.frame = {w = math.max(self.largura, x + 4), h = math.min(40, linhas + 6)}
end

TelaDialogo = defclass(TelaDialogo, gui.ZScreenModal)
TelaDialogo.ATTRS{focus_path = 'terra-media/dialogo', titulo = '', texto = '', cor = COLOR_WHITE, botoes = {},
                  largura = 60, force_pause = false}

function TelaDialogo:init()
    self:addviews{JanelaDialogo{frame_title = t(self.titulo), texto = self.texto, cor = self.cor,
                                botoes = self.botoes, largura = self.largura}}
end

function mensagem(titulo, txt, cor)
    return TelaDialogo{titulo = titulo, texto = txt, cor = cor or COLOR_WHITE,
                       botoes = {{label = L('geral.ok'), key = 'SELECT'}}}:show()
end

-- botoes: lista de {label, key, cor, fn}; Esc fecha sem fazer nada
function escolher(titulo, txt, botoes, cor, largura)
    return TelaDialogo{titulo = titulo, texto = txt, cor = cor or COLOR_WHITE, botoes = botoes,
                       largura = largura or 60}:show()
end

function confirmar(titulo, txt, rotulo_sim, ao_confirmar, cor)
    return escolher(titulo, txt, {
        {label = rotulo_sim or L('geral.confirmar'), key = 'CUSTOM_S', cor = cor or COLOR_WHITE, fn = ao_confirmar},
        {label = L('geral.cancelar'), key = 'LEAVESCREEN'},
    }, cor)
end

-------------------------------------------------------------------------------
-- Cartão de reino: brasão + nome + povo; clicável
-------------------------------------------------------------------------------

CartaoReino = defclass(CartaoReino, widgets.Panel)
CartaoReino.ATTRS{
    reino = DEFAULT_NIL,
    selecionado = DEFAULT_NIL,   -- função -> id do reino destacado
    rodape = DEFAULT_NIL,        -- função -> {texto, cor} mostrado abaixo do povo (ex.: "ocupado")
    ao_clicar = DEFAULT_NIL,
}

function CartaoReino:init()
    local reinos = reqscript('internal/terra-media/reinos')
    local r = reinos.obter(self.reino)
    self.frame = self.frame or {}
    self.frame.w, self.frame.h = 16, 8
    local function centro(s) return math.max(0, (16 - #t(s)) // 2) end
    self:addviews{
        Brasao{frame = {t = 0, l = 5}, reino = self.reino},
        widgets.Label{frame = {t = 4, l = centro(r.nome)}, text = {{text = t(r.nome), pen = cor_reino(self.reino)}}},
        widgets.Label{frame = {t = 5, l = centro(r.povo)}, text = {{text = t(r.povo), pen = COLOR_GREY}}},
        widgets.Label{view_id = 'rodape', frame = {t = 6, l = 0, w = 16, h = 1}, auto_height = false, text = ''},
    }
end

function CartaoReino:onRenderBody(dc)
    if self.rodape then
        local r = self.rodape()
        local s = r and t(r[1]) or ''
        self.subviews.rodape:setText({{text = (' '):rep(math.max(0, (16 - #s) // 2)) .. s, pen = r and r[2] or COLOR_GREY}})
    end
    if self.selecionado and self.selecionado() == self.reino then
        dc:seek(0, self.frame_body.height - 1):string(('~'):rep(self.frame_body.width), COLOR_YELLOW)
    end
end

function CartaoReino:onInput(keys)
    if keys._MOUSE_L and self:getMousePos() then
        if self.ao_clicar then self.ao_clicar(self.reino) end
        return true
    end
    return CartaoReino.super.onInput(self, keys)
end

-------------------------------------------------------------------------------
-- Idioma
-------------------------------------------------------------------------------

-- alterna para o próximo idioma, recria os overlays (botões/indicadores) e chama `depois`
-- (normalmente: a tela fecha e se reabre, já no idioma novo)
function trocar_idioma(depois)
    idioma.definir(idioma.proximo())
    dfhack.timeout(1, 'frames', function()
        pcall(function() require('plugins.overlay').rescan() end)
        if depois then depois() end
    end)
end

-- botão "Idioma: Português" (o rótulo já aparece no idioma atual)
function BotaoIdioma(attrs)
    attrs = attrs or {}
    local depois = attrs.depois
    attrs.depois = nil
    attrs.label = attrs.label or function() return L('idioma.botao') end
    attrs.on_activate = function() trocar_idioma(depois) end
    attrs.cor = attrs.cor or COLOR_LIGHTCYAN
    attrs.frame = attrs.frame or {}
    if not attrs.frame.w then
        -- largura do rótulo mais longo entre os idiomas, para nada mudar de lugar ao trocar
        local w = 0
        for _, id in ipairs(idioma.IDIOMAS) do w = math.max(w, #t(idioma.bruto('idioma.botao', id) or '')) end
        attrs.frame.w = w + (attrs.key and 4 or 2)
    end
    return Botao(attrs)
end
