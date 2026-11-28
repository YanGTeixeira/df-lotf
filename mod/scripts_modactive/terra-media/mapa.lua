-- Mapa estratégico da Terra-média (Terra-média: Reinos)
--@ module = true

--[====[
terra-media/mapa
================
Abre o mapa estratégico ilustrado: territórios de cada reino, rotas de marcha a partir da sua capital e
caravanas a caminho. Clique numa região (ou escolha na lista) para ver os detalhes.
]====]

local gui = require('gui')
local widgets = require('gui.widgets')
local texto = reqscript('internal/terra-media/texto')
local reinos = reqscript('internal/terra-media/reinos')
local mapa = reqscript('internal/terra-media/mapa')
local arte = reqscript('internal/terra-media/mapa_arte')
local tema = reqscript('internal/terra-media/tema')
local adaptador = reqscript('internal/terra-media/df_adaptador')
local idioma = reqscript('internal/terra-media/idioma')
local partida = reqscript('internal/terra-media/partida')
local estruturas = reqscript('internal/terra-media/estruturas')
local itens_mod = reqscript('internal/terra-media/itens')
local animacao = reqscript('internal/terra-media/animacao')

local t, num = texto.t, texto.numero
local L = idioma.L
local dscreen = dfhack.screen

local LARGURA_LATERAL = 40

local function controle() return reqscript('terra-media') end

local function meu_reino()
    local ok, mp = pcall(reqscript, 'internal/terra-media/multiplayer')
    if ok and mp.estado then
        local e = mp.estado()
        if e and e.eu and e.eu.reino then return e.eu.reino end
    end
    local e = controle().obter_estado()
    return e and e.reino or nil
end

local function estado_sala()
    local ok, mp = pcall(reqscript, 'internal/terra-media/multiplayer')
    if ok and mp.estado then return mp.estado() end
end

-- territórios da partida (da sala, se houver) ou os iniciais
local function territorios_atuais()
    local e = estado_sala()
    if e and e.sala and type(e.sala.territorios) == 'table' and next(e.sala.territorios) then
        return e.sala.territorios
    end
    return mapa.territorios_iniciais()
end

local function caravanas_atuais()
    local e = estado_sala()
    local pub = e and e.sala and e.sala.diplomacia
    return pub and pub.caravanas or {}
end

-- exércitos em campo (v0.9), da visão pública da partida
local function exercitos_atuais()
    local e = estado_sala()
    local p = e and e.sala and e.sala.partida
    return p and p.guerra and p.guerra.exercitos or {}
end

local function nome_reino(id)
    local r = id and reinos.obter(id)
    return r and r.nome or L('mapa.neutra')
end

-- estruturas do mapa (v0.13), da visão pública da partida
local function estruturas_atuais()
    local e = estado_sala()
    local p = e and e.sala and e.sala.partida
    return p and p.estruturas_mapa or {}
end

local function nome_estrutura(e) return L(estruturas.chave_nome(e)) end

local CAPITAIS = {}
for _, id in ipairs(reinos.ORDEM) do CAPITAIS[mapa.capital(id) or ''] = id end

-- células de uma linha (Bresenham), sem as pontas
local function linha_celulas(x0, y0, x1, y1, saida)
    local dx, dy = math.abs(x1 - x0), -math.abs(y1 - y0)
    local sx, sy = x0 < x1 and 1 or -1, y0 < y1 and 1 or -1
    local err = dx + dy
    local x, y = x0, y0
    while true do
        if not (x == x0 and y == y0) and not (x == x1 and y == y1) then saida[#saida + 1] = {x, y} end
        if x == x1 and y == y1 then break end
        local e2 = 2 * err
        if e2 >= dy then err = err + dy; x = x + sx end
        if e2 <= dx then err = err + dx; y = y + sy end
    end
end

-------------------------------------------------------------------------------
-- Desenho do mapa
-------------------------------------------------------------------------------

Desenho = defclass(Desenho, widgets.Widget)
Desenho.ATTRS{
    tamanho = 'grande',
    territorios = DEFAULT_NIL,
    reino = DEFAULT_NIL,
    selecionada = DEFAULT_NIL,   -- função -> id da região selecionada
    ao_clicar = DEFAULT_NIL,
    ao_passar = DEFAULT_NIL,     -- função(id ou nil) quando o mouse muda de região
}

function Desenho:init()
    local tm = arte.TAMANHOS[self.tamanho]
    self.w, self.h = tm.w, tm.h
    self.frame = {t = 0, l = 0, w = self.w, h = self.h}
    self.canetas = {}
    self:preparar()
end

function Desenho:celula_regiao(id)
    local r = mapa.regiao(id)
    return arte.celula(self.tamanho, r.x, r.y)
end

-- grade de peças sobrepostas (tinta de território e bordas), recalculada quando os donos mudam
function Desenho:preparar()
    local terr = self.territorios
    local function dono(cx, cy)
        local reg = arte.regiao_da_celula(self.tamanho, cx, cy)
        return reg and terr[reg], reg
    end
    self.sobre = {}
    self.regiao_em = {}
    for cy = 0, self.h - 1 do
        for cx = 0, self.w - 1 do
            local d, reg = dono(cx, cy)
            self.regiao_em[cy * self.w + cx] = reg
            if d then
                local m = 0
                if dono(cx, cy - 1) ~= d then m = m + 1 end
                if dono(cx, cy + 1) ~= d then m = m + 2 end
                if dono(cx - 1, cy) ~= d then m = m + 4 end
                if dono(cx + 1, cy) ~= d then m = m + 8 end
                self.sobre[cy * self.w + cx] = m > 0 and ('borda_%s_%d'):format(d, m) or ('tinta_' .. d)
            end
        end
    end
    self.marcas = {}
    for _, r in ipairs(mapa.REGIOES) do
        local cx, cy = self:celula_regiao(r.id)
        local cap = CAPITAIS[r.id]
        self.marcas[cy * self.w + cx] = cap and ('escudo_' .. cap) or 'local'
    end
end

-- peça transparente pintada sobre o pergaminho (camada de baixo)
function Desenho:caneta(nome)
    local tp = tema.tp_marcador(nome)
    if not tp then return nil end
    local c = self.canetas[tp]
    if not c then
        c = dfhack.pen.parse{tile = tp, ch = 32, keep_lower = true}
        self.canetas[tp] = c
    end
    return c
end

function Desenho:regiao_no_mouse()
    local mx, my = self:getMousePos()
    if not mx then return nil end
    return self.regiao_em[my * self.w + mx]
end

-- células da rota da minha capital até a região selecionada
function Desenho:rota_celulas(sel)
    local cap = mapa.capital(self.reino)
    if not (cap and sel and cap ~= sel) then return {}, nil end
    local dias, caminho = mapa.rota(cap, sel)
    local cels = {}
    for i = 1, #(caminho or {}) - 1 do
        local x0, y0 = self:celula_regiao(caminho[i])
        local x1, y1 = self:celula_regiao(caminho[i + 1])
        linha_celulas(x0, y0, x1, y1, cels)
    end
    return cels, dias
end

-- posição atual (célula) de uma caravana, pelo meu relógio
function Desenho:posicao_caravana(c)
    if not (c.caminho and #c.caminho >= 2 and c.chegada_tick and c.partida_tick) then return nil end
    local agora = adaptador.tick_absoluto() or c.partida_tick
    local total = math.max(1, c.chegada_tick - c.partida_tick)
    local p = math.max(0, math.min(1, (agora - c.partida_tick) / total))
    -- distância ao longo do caminho (em células)
    local pts, comp = {}, 0
    for i, id in ipairs(c.caminho) do
        local x, y = self:celula_regiao(id)
        pts[i] = {x, y}
        if i > 1 then comp = comp + math.sqrt((x - pts[i - 1][1]) ^ 2 + (y - pts[i - 1][2]) ^ 2) end
    end
    local alvo = comp * p
    for i = 2, #pts do
        local a, b = pts[i - 1], pts[i]
        local seg = math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2)
        if alvo <= seg or i == #pts then
            local k = seg > 0 and math.min(1, alvo / seg) or 0
            return math.floor(a[1] + (b[1] - a[1]) * k + 0.5), math.floor(a[2] + (b[2] - a[2]) * k + 0.5)
        end
        alvo = alvo - seg
    end
end

function Desenho:onRenderBody(dc)
    if not tema.graficos() then return self:desenhar_texto(dc) end
    local tm = arte.TAMANHOS[self.tamanho]
    local rec = tema.recorte(dc)
    if not tema.pintar_bloco(tema.arquivo_do_idioma(tm), self.w, 0, 0, dc.x1, dc.y1, self.w, self.h, rec) then
        return self:desenhar_texto(dc)
    end
    local sel = self.selecionada and self.selecionada()
    local hover = self:regiao_no_mouse()
    if hover ~= self.ultima_hover then
        self.ultima_hover = hover
        if self.ao_passar then self.ao_passar(hover) end
    end
    local function pintar(cx, cy, nome)
        local sx, sy = dc.x1 + cx, dc.y1 + cy
        if sx < rec.x1 or sx > rec.x2 or sy < rec.y1 or sy > rec.y2 then return end
        local c = self:caneta(nome)
        if c then dscreen.paintTile(c, sx, sy) end
    end
    -- territórios, seleção e região sob o mouse
    local especiais = {}
    for cy = 0, self.h - 1 do
        for cx = 0, self.w - 1 do
            local k = cy * self.w + cx
            local reg = self.regiao_em[k]
            if reg and (reg == sel or reg == hover) then
                especiais[k] = 'tinta_destaque'
            elseif self.sobre[k] then
                especiais[k] = self.sobre[k]
            end
        end
    end
    -- marcadores, rota e caravanas: peça combinada com a tinta da célula
    local topo = {}
    local ms = dfhack.getTickCount()
    for i, c in ipairs(self:rota_celulas(sel)) do   -- v0.15 (ART-06): um ponto aceso corre pela rota
        topo[c[2] * self.w + c[1]] = animacao.rota_acesa(i, ms) and 'rota_acesa' or 'rota'
    end
    for k, nome in pairs(self.marcas) do topo[k] = nome end
    for _, cv in ipairs(caravanas_atuais()) do
        local x, y = self:posicao_caravana(cv)
        if x then topo[y * self.w + x] = 'caravana' end
    end
    -- estruturas (v0.13, ART-05): o ícone do tipo/variação à esquerda do marcador da região
    for _, e in ipairs(estruturas_atuais()) do
        if mapa.regiao(e.regiao) then
            local x, y = self:celula_regiao(e.regiao)
            topo[y * self.w + math.max(0, x - 1)] = ('est_%s_%d'):format(e.tipo, e.var or 2)
        end
    end
    -- exército: a flâmula do dono tremulando ao lado da região onde ele está (v0.15, ART-06)
    local q = animacao.quadro_marcha(ms)
    for _, ex in ipairs(exercitos_atuais()) do
        if mapa.regiao(ex.posicao) then
            local x, y = self:celula_regiao(ex.posicao)
            x = math.min(self.w - 1, x + 1)
            topo[y * self.w + x] = ('exercito_%s_%d'):format(ex.reino, q)
        end
    end
    for k, nome in pairs(topo) do
        local fundo = especiais[k]
        if fundo then
            fundo = fundo:gsub('^borda_(%a+)_%d+$', 'tinta_%1')
            especiais[k] = nome .. '+' .. fundo
        else
            especiais[k] = nome
        end
    end
    for k, nome in pairs(especiais) do pintar(k % self.w, k // self.w, nome) end
end

-- sem modo gráfico: o mapa antigo em letras
function Desenho:desenhar_texto(dc)
    local caneta_linha = dfhack.pen.parse{fg = COLOR_DARKGREY, bg = COLOR_BLACK}
    for _, f in ipairs(mapa.FRONTEIRAS) do
        local x0, y0 = self:celula_regiao(f[1])
        local x1, y1 = self:celula_regiao(f[2])
        local cels = {}
        linha_celulas(x0, y0, x1, y1, cels)
        for _, c in ipairs(cels) do dc:seek(c[1], c[2]):char('.', caneta_linha) end
    end
    local sel = self.selecionada and self.selecionada()
    for i, r in ipairs(mapa.REGIOES) do
        local x, y = self:celula_regiao(r.id)
        local cor = tema.cor_reino(self.territorios[r.id])
        local pen = r.id == sel and dfhack.pen.parse{fg = COLOR_BLACK, bg = cor}
                    or dfhack.pen.parse{fg = cor, bg = COLOR_BLACK, bold = true}
        dc:seek(x, y):char(string.char(64 + i), pen)
    end
end

function Desenho:onInput(keys)
    if not keys._MOUSE_L then return false end
    local reg = self:regiao_no_mouse()
    if not reg and not tema.graficos() then
        local mx, my = self:getMousePos()
        if mx then
            for _, r in ipairs(mapa.REGIOES) do
                local x, y = self:celula_regiao(r.id)
                if math.abs(x - mx) <= 1 and y == my then reg = r.id end
            end
        end
    end
    if reg then
        if self.ao_clicar then self.ao_clicar(reg) end
        return true
    end
    return false
end

-------------------------------------------------------------------------------
-- Janela
-------------------------------------------------------------------------------

JanelaMapa = defclass(JanelaMapa, tema.Janela)
JanelaMapa.ATTRS{resizable = false}

function JanelaMapa:init()
    self.frame_title = t(L('mapa.titulo'))
    self.territorios = territorios_atuais()
    self.reino = meu_reino()
    local sw, sh = dscreen.getWindowSize()
    self.tamanho = arte.escolher_tamanho(sw - LARGURA_LATERAL - 8, sh - 7)
    local tm = arte.TAMANHOS[self.tamanho]
    self.frame = {w = tm.w + LARGURA_LATERAL + 5, h = tm.h + 5}
    local inicial = mapa.capital(self.reino) or mapa.REGIOES[1].id

    local itens = {}
    -- sem modo gráfico o mapa marca cada região com uma letra: a lista mostra a mesma letra (a legenda)
    local texto_puro = not tema.graficos()
    for i, r in ipairs(mapa.REGIOES) do
        local dono = self.territorios[r.id]
        local marca = texto_puro and (string.char(64 + i) .. ' ') or '# '
        itens[#itens + 1] = {text = {{text = marca, pen = tema.cor_reino(dono)}, {text = t(r.nome), pen = COLOR_WHITE}},
                             search_key = r.nome:lower(), id = r.id}
    end
    table.sort(itens, function(a, b) return a.search_key < b.search_key end)

    local X0 = tm.w + 1
    local function lateral(v) v.frame.l = X0; v.frame.w = LARGURA_LATERAL; return v end
    self:addviews{
        Desenho{
            view_id = 'desenho',
            tamanho = self.tamanho,
            territorios = self.territorios,
            reino = self.reino,
            selecionada = function() return self.atual end,
            ao_clicar = function(id) self:selecionar(id) end,
            ao_passar = function(id) self:passar(id) end,
        },
        widgets.Label{view_id = 'status', frame = {t = tm.h, l = 0, w = tm.w, h = 1}, auto_height = false, text = ''},
        lateral(tema.Brasao{frame = {t = 0}, reino = function() return self.reino end}),
        widgets.Label{view_id = 'cabecalho', frame = {t = 0, l = X0 + 7, w = LARGURA_LATERAL - 7, h = 4},
                      auto_height = false, text = self:texto_cabecalho()},
        lateral(tema.Secao{frame = {t = 5}, texto = L('mapa.regiao')}),
        lateral(widgets.Label{view_id = 'detalhe', frame = {t = 6, h = 11}, auto_height = false, text = ''}),
        -- v0.13: estruturas da região (MUN-07/08)
        lateral(tema.Secao{frame = {t = 18}, texto = L('mapa.estruturas')}),
        lateral(widgets.Label{view_id = 'estrutura', frame = {t = 19, h = 6}, auto_height = false, text = ''}),
        lateral(tema.Secao{frame = {t = 26}, texto = L('mapa.caravanas_exercitos')}),
        lateral(widgets.Label{view_id = 'caravanas', frame = {t = 27, h = 4}, auto_height = false, text = ''}),
        lateral(tema.Secao{frame = {t = 32}, texto = L('mapa.legenda')}),
        lateral(widgets.Label{frame = {t = 33, h = 3}, auto_height = false, text = self:texto_legenda()}),
        lateral(tema.Secao{frame = {t = 37}, texto = L('mapa.regioes_busca')}),
        lateral(widgets.FilteredList{
            view_id = 'lista',
            frame = {t = 38, b = 4},
            choices = itens,
            on_select = function(_, c) if c then self:selecionar(c.id, true) end end,
        }),
        tema.Botao{frame = {b = 0, l = X0, h = 1}, key = 'CUSTOM_C', label = L('mapa.minha_capital'),
            enabled = function() return mapa.capital(self.reino) ~= nil end,
            motivo = function() return L('mapa.sem_reino_motivo') end,
            on_activate = function() self:selecionar(mapa.capital(self.reino)) end},
        -- expansão (v0.11, IA-07): colonos ocupam uma região livre vizinha
        tema.Botao{frame = {b = 1, l = X0, h = 1}, key = 'CUSTOM_O', label = L('mapa.ocupar'), cor = COLOR_YELLOW,
            enabled = function() return self:motivo_ocupar() == nil end,
            motivo = function() return self:motivo_ocupar() end,
            on_activate = function() self:ocupar() end},
        -- v0.13: expedição e reconstrução da estrutura da região
        tema.Botao{frame = {b = 2, l = X0, h = 1}, key = 'CUSTOM_E', label = L('mapa.expedicao'), cor = COLOR_YELLOW,
            enabled = function() return self:motivo_expedicao() == nil end,
            motivo = function() return self:motivo_expedicao() end,
            on_activate = function() self:expedicao() end},
        tema.Botao{frame = {b = 3, l = X0, h = 1}, key = 'CUSTOM_R', label = L('mapa.reconstruir'), cor = COLOR_YELLOW,
            enabled = function() return self:motivo_reconstruir() == nil end,
            motivo = function() return self:motivo_reconstruir() end,
            on_activate = function() self:reconstruir() end},
    }
    self:selecionar(inicial)
    self.contador = 0
end

-- motivo (texto) de não poder ocupar a região selecionada, ou nil
function JanelaMapa:motivo_ocupar()
    local e = estado_sala()
    local sala = e and e.sala
    if not (sala and sala.fase == 'jogo') then return L('erro.so_partida') end
    local id = self.atual
    if not id then return L('mapa.clique') end
    local terr = sala.territorios or {}
    if terr[id] ~= nil then return L('erro.ocupar.tem_dono') end
    if ((sala.partida or {}).ocupacoes or {})[id] then return L('erro.ocupar.em_andamento') end
    for _, v in ipairs(mapa.VIZINHOS[id] or {}) do
        if terr[v] == self.reino then return nil end
    end
    return L('erro.ocupar.longe')
end

function JanelaMapa:ocupar()
    local id = self.atual
    local partes = {}
    for _, k in ipairs({'alimentos', 'madeira', 'pedra'}) do
        partes[#partes + 1] = L('mapa.custo_item', {n = partida.OCUPAR_CUSTO[k], recurso = L('recurso.' .. k)})
    end
    local dias = math.max(partida.DIAS_OCUPAR_MIN, math.ceil(mapa.rota(mapa.capital(self.reino), id) or 0))
    tema.confirmar(L('mapa.ocupar'), L('mapa.confirmar_ocupar', {regiao = mapa.regiao(id).nome, custo = table.concat(partes, ', '),
        dias = dias}), L('mapa.ocupar'), function()
        local ok, err = reqscript('internal/terra-media/multiplayer').ocupar(id, partida.OCUPAR_CUSTO)
        if not ok then tema.mensagem(L('mapa.ocupar'), idioma.ler(err), COLOR_LIGHTRED) end
    end, COLOR_YELLOW)
end

-- estrutura da região selecionada (a primeira; o mapa tem no máximo uma por região)
function JanelaMapa:estrutura()
    for _, e in ipairs(estruturas_atuais()) do if e.regiao == self.atual then return e end end
end

function JanelaMapa:motivo_expedicao()
    local e = estado_sala()
    local sala = e and e.sala
    if not (sala and sala.fase == 'jogo') then return L('erro.so_partida') end
    local est = self:estrutura()
    if not est then return L('mapa.sem_estrutura') end
    if est.estado ~= 'intacta' then return L('estrutura.motivo.nada_a_explorar') end
    local dono = (sala.territorios or {})[est.regiao]
    if dono and dono ~= self.reino then
        local rel = reqscript('internal/terra-media/diplomacia').relacao_publica(sala.diplomacia, self.reino, dono)
        if rel.estado ~= 'guerra' and not rel.alianca then
            return L('estrutura.motivo.territorio_alheio', {reino = nome_reino(dono)})
        end
    end
end

function JanelaMapa:expedicao()
    local est = self:estrutura()
    if not est then return end
    reqscript('terra-media/exercito').abrir({objetivo = 'expedicao', estrutura = est.id})
end

function JanelaMapa:motivo_reconstruir()
    local e = estado_sala()
    local sala = e and e.sala
    if not (sala and sala.fase == 'jogo') then return L('erro.so_partida') end
    local est = self:estrutura()
    if not est then return L('mapa.sem_estrutura') end
    local ok, motivo = estruturas.pode_reconstruir(est, self.reino, sala.territorios)
    if not ok then return idioma.ler(motivo) end
end

function JanelaMapa:reconstruir()
    local est = self:estrutura()
    if not est then return end
    local custo = estruturas.custo_reconstrucao(est)
    local partes = {}
    for _, k in ipairs({'pedra', 'madeira', 'ferro', 'ouro', 'tecido'}) do
        if custo[k] then partes[#partes + 1] = L('mapa.custo_item', {n = custo[k], recurso = L('recurso.' .. k)}) end
    end
    local dias = estruturas.TIPO[est.tipo].reconstruir.dias
    tema.confirmar(L('mapa.reconstruir'), L('mapa.confirmar_reconstruir', {estrutura = nome_estrutura(est),
        custo = table.concat(partes, ', '), dias = dias}), L('mapa.reconstruir'), function()
        local ok, err = reqscript('internal/terra-media/multiplayer').reconstruir(est.id, custo)
        if not ok then tema.mensagem(L('mapa.reconstruir'), idioma.ler(err), COLOR_LIGHTRED) end
    end, COLOR_YELLOW)
end

-- texto do painel da estrutura da região
function JanelaMapa:texto_estrutura()
    local est = self:estrutura()
    local tk = {}
    -- quebra em linhas da largura do painel lateral
    local function linha(s, cor)
        local atual = ''
        for palavra in tostring(s):gmatch('%S+') do
            if #atual > 0 and #t(atual) + 1 + #t(palavra) > 38 then
                tk[#tk + 1] = {text = t(atual), pen = cor or COLOR_WHITE} tk[#tk + 1] = NEWLINE
                atual = '  ' .. palavra
            else
                atual = (#atual > 0 and (atual .. ' ') or '') .. palavra
            end
        end
        tk[#tk + 1] = {text = t(atual), pen = cor or COLOR_WHITE} tk[#tk + 1] = NEWLINE
    end
    if not est then
        local rec = itens_mod.recursos_da_regiao(self.atual)
        if #rec == 0 then linha(L('mapa.sem_estrutura'), COLOR_DARKGREY) end
    else
        linha(nome_estrutura(est), COLOR_YELLOW)
        local estado = L('estrutura.estado.' .. est.estado)
        if est.estado == 'intacta' then
            estado = estado .. ' - ' .. L('estrutura.guardioes', {n = est.guardioes})
        elseif est.dono then
            estado = estado .. ' - ' .. nome_reino(est.dono)
        end
        linha(L('estrutura.tipo_estado', {tipo = L('estrutura_mapa.tipo.' .. est.tipo), estado = estado}), COLOR_GREY)
        local art = est.artefato or (est.revelado_para == self.reino and est.artefato_revelado)
        if art then linha(L('estrutura.guarda', {artefato = L('artefato.' .. art .. '.nome')}), COLOR_LIGHTCYAN)
        elseif est.oculto then linha(L('estrutura.rumor'), COLOR_DARKGREY) end
        if est.obra then
            local p = (estado_sala() or {}).partida or {}
            linha(L('estrutura.em_obra', {dias = math.max(0, est.obra.fim - (p.dia or 0))}), COLOR_YELLOW)
        end
        linha(L('estrutura.uso.' .. est.tipo), COLOR_DARKGREY)
    end
    local rec = itens_mod.recursos_da_regiao(self.atual)
    if #rec > 0 then
        local nomes, nota = {}, false
        for _, r in ipairs(rec) do
            nomes[#nomes + 1] = L('recurso.' .. r.cat) .. (r.requer and '*' or '')
            nota = nota or r.requer ~= nil
        end
        linha(L('mapa.recursos_raros', {lista = table.concat(nomes, ', ')}), COLOR_LIGHTGREEN)
        if nota then linha(L('mapa.recursos_nota'), COLOR_DARKGREY) end
    end
    return tk
end

function JanelaMapa:texto_cabecalho()
    if not self.reino then
        return tema.tokens({{L('mapa.sem_reino'), tema.COR.aviso}, NEWLINE, {L('mapa.use_reino'), tema.COR.suave}})
    end
    local r = reinos.obter(self.reino)
    local n = 0
    for _, d in pairs(self.territorios) do if d == self.reino then n = n + 1 end end
    return tema.tokens({{r.nome, tema.cor_reino(self.reino)}, NEWLINE, {r.titulo, tema.COR.suave}, NEWLINE,
                        {L('mapa.n_regioes', {n = n}), tema.COR.texto}})
end

function JanelaMapa:texto_legenda()
    local tk = {}
    for i, id in ipairs(reinos.ORDEM) do
        tk[#tk + 1] = {text = '# ', pen = tema.cor_reino(id)}
        tk[#tk + 1] = {text = ('%-12s'):format(t(reinos.REINOS[id].nome)), pen = COLOR_GREY}
        if i == 2 then tk[#tk + 1] = NEWLINE end
    end
    tk[#tk + 1] = NEWLINE
    tk[#tk + 1] = {text = t(L('mapa.legenda_texto')), pen = COLOR_DARKGREY}
    tk[#tk + 1] = NEWLINE
    tk[#tk + 1] = {text = t(L('mapa.legenda_exercito')), pen = COLOR_DARKGREY}   -- v0.15: flâmula = exército
    return tk
end

-- texto curto com a região sob o mouse
function JanelaMapa:passar(id)
    if not id then self.subviews.status:setText('') return end
    local r = mapa.regiao(id)
    local dono = self.territorios[id]
    self.subviews.status:setText(tema.tokens({{r.nome, tema.COR.titulo}, '  ',
        {mapa.NOMES_TERRENO[r.terreno] or r.terreno, tema.COR.suave}, '  ',
        {nome_reino(dono), tema.cor_reino(dono)}, '   ', {L('mapa.clique'), tema.COR.apagado}}))
end

-- quebra uma lista de nomes em linhas que cabem na lateral
local function quebrar(tk, prefixo, nomes, sep, cor)
    local largura = #prefixo
    tk[#tk + 1] = {text = t(prefixo), pen = COLOR_GREY}
    for i, n in ipairs(nomes) do
        local parte = (i > 1 and sep or '') .. t(n)
        if largura + #parte > LARGURA_LATERAL then
            tk[#tk + 1] = NEWLINE
            parte = '  ' .. t(n)
            largura = 0
        end
        tk[#tk + 1] = {text = parte, pen = cor}
        largura = largura + #parte
    end
    tk[#tk + 1] = NEWLINE
end

function JanelaMapa:selecionar(id, da_lista)
    self.atual = id
    if not self.subviews.detalhe then return end   -- a lista dispara on_select durante o init
    if not da_lista then
        local lista = self.subviews.lista
        for i, c in ipairs(lista:getVisibleChoices()) do
            if c.id == id then lista.list:setSelected(i) end
        end
    end
    local r = mapa.regiao(id)
    local dono = self.territorios[id]
    local tk = {
        {text = t(r.nome), pen = COLOR_YELLOW}, NEWLINE,
        {text = t(mapa.NOMES_TERRENO[r.terreno] or r.terreno), pen = COLOR_GREY},
        {text = t(' ' .. L('mapa.custo_marcha', {x = ('%.1f'):format(mapa.CUSTO_TERRENO[r.terreno] or 1)})), pen = COLOR_DARKGREY}, NEWLINE,
        {text = t(L('mapa.dono') .. ' '), pen = COLOR_GREY}, {text = t(nome_reino(dono)), pen = tema.cor_reino(dono)},
    }
    if CAPITAIS[id] then tk[#tk + 1] = {text = t(' ' .. L('mapa.capital')), pen = COLOR_GREY} end
    tk[#tk + 1] = NEWLINE
    local es = estado_sala()
    local oc = es and es.sala and ((es.sala.partida or {}).ocupacoes or {})[id]
    if oc then
        tk[#tk + 1] = {text = t(L('mapa.ocupando', {reino = nome_reino(oc.reino), dias = oc.dias})), pen = COLOR_YELLOW}
        tk[#tk + 1] = NEWLINE
    end
    local viz = {}
    for _, v in ipairs(mapa.VIZINHOS[id]) do viz[#viz + 1] = mapa.regiao(v).nome end
    quebrar(tk, L('mapa.fronteiras') .. ' ', viz, ', ', COLOR_WHITE)
    local capital = mapa.capital(self.reino)
    if capital and capital ~= id then
        local dias, caminho = mapa.rota(capital, id)
        tk[#tk + 1] = {text = t(L('mapa.marcha_capital') .. ' '), pen = COLOR_GREY}
        tk[#tk + 1] = {text = t(L('geral.dias', {n = math.ceil(dias or 0)})), pen = COLOR_LIGHTCYAN}
        tk[#tk + 1] = NEWLINE
        local nomes = {}
        for _, c in ipairs(caminho or {}) do nomes[#nomes + 1] = mapa.regiao(c).nome end
        if #nomes > 1 then quebrar(tk, L('mapa.rota') .. ' ', nomes, ' > ', COLOR_WHITE) end
    elseif capital then
        tk[#tk + 1] = {text = t(L('mapa.sua_capital')), pen = COLOR_LIGHTCYAN}
    else
        tk[#tk + 1] = {text = t(L('mapa.escolha_reino_marchas')), pen = COLOR_GREY}
    end
    self.subviews.detalhe:setText(tk)
    self.subviews.estrutura:setText(self:texto_estrutura())
    self:atualizar_caravanas()
end

function JanelaMapa:atualizar_caravanas()
    local tk = {}
    local agora = adaptador.tick_absoluto()
    for _, ex in ipairs(exercitos_atuais()) do
        if #tk >= 18 then break end
        tk[#tk + 1] = {text = t(nome_reino(ex.reino)), pen = tema.cor_reino(ex.reino)}
        tk[#tk + 1] = {text = t(' ' .. L('mapa.exercito', {n = ex.n, regiao = mapa.regiao(ex.destino).nome,
                                                           dias = ex.dias_restantes})), pen = COLOR_LIGHTRED}
        tk[#tk + 1] = NEWLINE
    end
    for _, c in ipairs(caravanas_atuais()) do
        if #tk >= 30 then break end
        local dias = agora and c.chegada_tick and math.max(0, math.ceil((c.chegada_tick - agora) / 1200))
        tk[#tk + 1] = {text = t(nome_reino(c.de)), pen = tema.cor_reino(c.de)}
        tk[#tk + 1] = {text = ' > ', pen = COLOR_GREY}
        tk[#tk + 1] = {text = t(nome_reino(c.para)), pen = tema.cor_reino(c.para)}
        tk[#tk + 1] = {text = t(dias and ('  ~' .. L('geral.dias', {n = dias})) or ''), pen = COLOR_GREY}
        tk[#tk + 1] = NEWLINE
    end
    if #tk == 0 then tk[1] = {text = t(L('geral.nenhuma')), pen = COLOR_DARKGREY} end
    self.subviews.caravanas:setText(tk)
end

function JanelaMapa:onRenderBody(dc)
    self.contador = self.contador + 1
    if self.contador % 60 == 0 then
        self:atualizar_caravanas()
        if self.atual then self.subviews.estrutura:setText(self:texto_estrutura()) end
    end
    JanelaMapa.super.onRenderBody(self, dc)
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
    qerror(t(L('erro.carregue_fortaleza')))
end
view = view and view:raise() or MapaTela{}:show()
