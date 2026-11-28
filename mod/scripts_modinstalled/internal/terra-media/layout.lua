--@ module = true
-- Verificador de layout das telas do mod (INT-02, INT-08).
-- Monta uma tela num tamanho de grade qualquer (sem precisar mudar a janela do DF) e percorre a árvore de
-- widgets procurando o que o jogador veria cortado ou fora do lugar:
--   fora_da_tela  - widget visível que passa da borda da grade
--   fora_do_pai   - widget visível que sai da área do widget que o contém (o DF recorta: some um pedaço)
--   texto_cortado - linha de texto (Label, HotkeyLabel, botão do tema, item de lista) mais larga que o widget
--   deslocado     - widget com l + w além do pai (o DFHack o empurra para dentro, por cima do vizinho)
--   botoes_sobrepostos - dois botões do tema irmãos ocupando a mesma célula (clique ambíguo)
--   texto_sobreposto - texto quebrado (cresce com o texto) por cima de um widget vizinho (v0.16)
-- Não lê df.*: só a árvore de widgets do DFHack.

local gui = require('gui')
local widgets = require('gui.widgets')

-- Grades das resoluções-alvo (INT-08). Com INTERFACE_SCALING_TO_DESIRED_GRID (padrão do DF: 170x64), o DF
-- escolhe a escala para caber essa grade; sem ela (100%), a célula da interface tem 8x12 pixels.
GRADES = {
    {id = '1366x768',        w = 170, h = 64},    -- 100% e grade desejada coincidem (célula 8x12)
    {id = '1920x1080',       w = 240, h = 90},    -- 100%
    {id = '1920x1080 grade', w = 192, h = 67},    -- grade desejada: célula 10x16 (medido no DF)
    {id = '2560x1080',       w = 320, h = 90},    -- 100% (ultrawide)
    {id = '2560x1080 grade', w = 256, h = 67},    -- medido no DF
}

-- menor grade que o mod promete suportar (a menor das resoluções-alvo)
MINIMA = {w = 170, h = 64}

-- v é instância de cls (ou de uma subclasse)?
local function eh(v, cls)
    local c = getmetatable(v)
    while c do
        if c == cls then return true end
        c = rawget(c, 'super')
    end
    return false
end

local function visivel(v)
    local vis = v.visible
    if type(vis) == 'function' then
        local ok, r = pcall(vis)
        vis = not ok or r
    end
    return vis ~= false
end

local function nome(v)
    local cls = v._type or getmetatable(v)
    local n = v.view_id or ''
    local tipo = '?'
    for _, par in ipairs({{'Botao', 'Botao'}, {'List', widgets.List}, {'HotkeyLabel', widgets.HotkeyLabel},
                          {'WrappedLabel', widgets.WrappedLabel}, {'Label', widgets.Label},
                          {'Window', widgets.Window}, {'Panel', widgets.Panel}}) do
        local c = par[2]
        if type(c) == 'string' then
            if v.largura_tecla ~= nil and v.subviews and v.subviews.rot then tipo = c break end
        elseif eh(v, c) then tipo = par[1] break end
    end
    if tipo == '?' and v.texto ~= nil then tipo = 'Secao' end
    return n ~= '' and (tipo .. '#' .. n) or tipo
end

-- retângulo global (frame_rect é relativo ao retângulo do pai)
local function retangulo(v)
    local r, p = v.frame_rect, v.frame_parent_rect
    if not r or not p then return nil end
    return {x1 = p.x1 + r.x1, y1 = p.y1 + r.y1, x2 = p.x1 + r.x2, y2 = p.y1 + r.y2}
end

local function cruzam(a, b)
    return a.x1 <= b.x2 and b.x1 <= a.x2 and a.y1 <= b.y2 and b.y1 <= a.y2
end

-- texto visível mais largo que o widget?
local function largura_texto(v)
    if eh(v, widgets.WrappedLabel) then return nil end   -- quebra a linha sozinho
    if eh(v, widgets.Label) then
        local ok, w = pcall(v.getTextWidth, v)
        if ok then return w end
    end
    return nil
end

local function rotulo_botao(b)
    local l = b.label
    if type(l) == 'function' then local ok, r = pcall(l) l = ok and r or '?' end
    local r = retangulo(b)
    return ('"%s"@%d..%d,%d'):format(tostring(l), r.x1, r.x2, r.y1)
end

-- texto da linha mais larga de um Label (para o relatório)
local function linha_mais_larga(v)
    local melhor, mw = '', -1
    for _, linha in ipairs(v.text_lines or {}) do
        local partes = {}
        for _, tk in ipairs(linha) do
            local s = type(tk) == 'string' and tk or (type(tk) == 'table' and tk.text) or ''
            if type(s) == 'function' then local ok, r = pcall(s) s = ok and tostring(r or '') or '' end
            partes[#partes + 1] = tostring(s)
        end
        local s = table.concat(partes)
        if #s > mw then melhor, mw = s, #s end
    end
    return melhor
end

local function largura_lista(v)
    local maior, qual = 0, ''

    for _, c in ipairs(v.choices or {}) do
        local w = c.text_width
        if not w then
            local txt = c.text
            if type(txt) == 'string' then w = #txt
            elseif type(txt) == 'table' then
                w = 0
                for _, tk in ipairs(txt) do
                    local s = type(tk) == 'string' and tk or (type(tk) == 'table' and tk.text) or ''
                    if type(s) == 'function' then s = '' end
                    w = w + math.max(#tostring(s), tk.width or 0)
                end
            end
        end
        if (w or 0) > maior then
            maior = w
            qual = type(c.text) == 'string' and c.text or ''
            if type(c.text) == 'table' then
                local p = {}
                for _, tk in ipairs(c.text) do p[#p + 1] = type(tk) == 'table' and tostring(tk.text or '') or tostring(tk) end
                qual = table.concat(p)
            end
        end
    end
    return maior, qual
end

-- percorre a árvore; `problemas` recebe {tipo=, caminho=, detalhe=}
local function verificar_view(v, caminho, tela, problemas)
    if not visivel(v) then return end
    local r = retangulo(v)
    local aqui = caminho .. '/' .. nome(v)
    if r and r.x2 >= r.x1 and r.y2 >= r.y1 then
        local p = v.frame_parent_rect
        if r.x1 < 0 or r.y1 < 0 or r.x2 >= tela.w or r.y2 >= tela.h then
            problemas[#problemas + 1] = {tipo = 'fora_da_tela', caminho = aqui,
                detalhe = ('%d,%d..%d,%d em %dx%d'):format(r.x1, r.y1, r.x2, r.y2, tela.w, tela.h)}
        elseif not eh(v, widgets.Scrollbar) and
               (r.x1 < p.x1 or r.y1 < p.y1 or r.x2 > p.x2 or r.y2 > p.y2) then
            problemas[#problemas + 1] = {tipo = 'fora_do_pai', caminho = aqui,
                detalhe = ('%d,%d..%d,%d fora de %d,%d..%d,%d'):format(r.x1, r.y1, r.x2, r.y2,
                    p.x1, p.y1, p.x2, p.y2)}
        end
        -- l + w maior que o pai: o DFHack empurra o widget para dentro, por cima do vizinho
        local f = v.frame or {}
        if f.l and f.w and f.l + f.w > p.width and r.x1 - p.x1 ~= f.l then
            problemas[#problemas + 1] = {tipo = 'deslocado', caminho = aqui,
                detalhe = ('l=%d w=%d num pai de %d'):format(f.l, f.w, p.width)}
        end
        local body = v.frame_body
        local disponivel = body and body.width or (r.x2 - r.x1 + 1)
        local precisa, qual = largura_texto(v), nil
        if eh(v, widgets.List) then
            precisa, qual = largura_lista(v)
            disponivel = disponivel - 1            -- coluna da barra de rolagem
        end
        if precisa and precisa > disponivel then
            qual = qual or linha_mais_larga(v)
            problemas[#problemas + 1] = {tipo = 'texto_cortado', caminho = aqui,
                detalhe = ('precisa %d, tem %d: "%s"'):format(precisa, disponivel, qual)}
        end

    end
    -- v0.16: texto quebrado (WrappedLabel cresce com o texto) por cima de um vizinho visível: a linha a mais
    -- some atrás dele ou o cobre
    local irmaos = {}
    for _, f in ipairs(v.subviews or {}) do
        if visivel(f) and f.frame_rect and retangulo(f) then irmaos[#irmaos + 1] = f end
    end
    for _, a in ipairs(irmaos) do
        if eh(a, widgets.WrappedLabel) then
            for _, b in ipairs(irmaos) do
                -- vizinho sem altura (ex.: título de seção do tema) ocupa só a primeira linha na tela
                local rb = retangulo(b)
                local fb = b.frame or {}
                if not fb.h and not fb.b then rb = {x1 = rb.x1, y1 = rb.y1, x2 = rb.x2, y2 = rb.y1} end
                if b ~= a and cruzam(retangulo(a), rb) then
                    problemas[#problemas + 1] = {tipo = 'texto_sobreposto', caminho = aqui .. '/' .. nome(a),
                        detalhe = 'cobre ' .. nome(b)}
                end
            end
        end
    end
    -- botões do tema irmãos sobrepostos
    local botoes = {}
    for _, f in ipairs(v.subviews or {}) do
        if visivel(f) and f.largura_tecla ~= nil and f.frame_rect then botoes[#botoes + 1] = f end
    end
    for i = 1, #botoes do
        for j = i + 1, #botoes do
            if cruzam(retangulo(botoes[i]), retangulo(botoes[j])) then
                problemas[#problemas + 1] = {tipo = 'botoes_sobrepostos', caminho = aqui,
                    detalhe = rotulo_botao(botoes[i]) .. ' x ' .. rotulo_botao(botoes[j])}
            end
        end
    end
    for _, f in ipairs(v.subviews or {}) do verificar_view(f, aqui, tela, problemas) end
end

-- refaz o layout da tela (objeto Lua de gui.Screen) numa grade w x h e devolve a lista de problemas
function verificar(tela_obj, w, h)
    local ws = dfhack.screen.getWindowSize
    -- telas que consultam o tamanho da janela (o mapa) veem a grade do teste
    dfhack.screen.getWindowSize = function() return w, h end
    local ok, erro = pcall(function()
        tela_obj:onResize(w, h)
        -- textos dinâmicos se recalculam ao desenhar: um quadro e o layout de novo
        pcall(tela_obj.render, tela_obj, gui.Painter.new(gui.ViewRect{rect = gui.mkdims_wh(0, 0, w, h)}))
        tela_obj:onResize(w, h)
    end)
    dfhack.screen.getWindowSize = ws
    if not ok then return {{tipo = 'erro', caminho = '', detalhe = tostring(erro)}} end
    local problemas = {}
    for _, v in ipairs(tela_obj.subviews or {}) do
        verificar_view(v, '', {w = w, h = h}, problemas)
    end
    return problemas
end

-- widget solto (overlay) no próprio tamanho: o que passar da moldura dele é cortado
function verificar_widget(w)
    local f = w.frame or {}
    local W, H = f.w or MINIMA.w, f.h or MINIMA.h
    local ok, erro = pcall(function()
        w:updateLayout(gui.ViewRect{rect = gui.mkdims_wh(0, 0, W, H)})
        pcall(w.render, w, gui.Painter.new(gui.ViewRect{rect = gui.mkdims_wh(0, 0, W, H)}))
        w:updateLayout(gui.ViewRect{rect = gui.mkdims_wh(0, 0, W, H)})
    end)
    if not ok then return {{tipo = 'erro', caminho = '', detalhe = tostring(erro)}} end
    local problemas = {}
    for _, v in ipairs(w.subviews or {}) do verificar_view(v, '', {w = W, h = H}, problemas) end
    return problemas
end

-- listas da tela (inclusive dentro de FilteredList)
local function listas(v, out)
    out = out or {}
    if eh(v, widgets.List) then out[#out + 1] = v end
    for _, f in ipairs(v.subviews or {}) do listas(f, out) end
    return out
end

-- seleciona cada item de cada lista (o detalhe ao lado muda) e verifica; até `max` itens por lista
function verificar_listas(tela_obj, w, h, max)
    local problemas, vistos = {}, {}
    for _, lista in ipairs(listas(tela_obj)) do
        local n = math.min(#(lista.choices or {}), max or 40)
        for i = 1, n do
            local ok = pcall(function()
                lista:setSelected(i)
                if lista.on_select then lista.on_select(i, lista.choices[i]) end
            end)
            if ok then
                for _, p in ipairs(verificar(tela_obj, w, h)) do
                    local chave = p.tipo .. p.caminho .. p.detalhe
                    if not vistos[chave] then
                        vistos[chave] = true
                        p.detalhe = p.detalhe .. (' [%s #%d]'):format(lista.view_id or 'lista', i)
                        problemas[#problemas + 1] = p
                    end
                end
            end
        end
    end
    return problemas
end

-- roda `abrir()` (que deve mostrar uma tela) e devolve o objeto Lua da tela mostrada
function capturar(abrir)
    local original = gui.Screen.show
    local pegou
    gui.Screen.show = function(self, ...)
        pegou = pegou or self
        return original(self, ...)
    end
    local ok, erro = pcall(abrir)
    gui.Screen.show = original
    if not ok then return nil, erro end
    return pegou
end

function resumo(problemas)
    local linhas = {}
    for _, p in ipairs(problemas) do
        linhas[#linhas + 1] = ('%s %s (%s)'):format(p.tipo, p.caminho, p.detalhe)
    end
    return table.concat(linhas, '\n')
end
