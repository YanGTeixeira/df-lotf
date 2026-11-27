-- Diplomacia e comércio (Terra-média: Reinos)
--@ module = true

--[====[
terra-media/diplomacia
======================
Relações com os outros reinos (guerra, paz, aliança, passagem), propostas, caravanas e trocas de mercadorias.
Só funciona numa partida multiplayer em andamento.
]====]

local gui = require('gui')
local widgets = require('gui.widgets')
local dialogs = require('gui.dialogs')
local texto = reqscript('internal/terra-media/texto')
local reinos = reqscript('internal/terra-media/reinos')
local mapa = reqscript('internal/terra-media/mapa')
local diplo = reqscript('internal/terra-media/diplomacia')
local adaptador = reqscript('internal/terra-media/df_adaptador')
local tema = reqscript('internal/terra-media/tema')
local idioma = reqscript('internal/terra-media/idioma')

local t, num = texto.t, texto.numero
local L, ler = idioma.L, idioma.ler

local function mp() return reqscript('internal/terra-media/multiplayer') end

local function nome_reino(id)
    local r = id and reinos.obter(id)
    return r and r.nome or tostring(id)
end

-- nome de um tipo de proposta / tratado no idioma atual
local function nome_proposta(tipo) return L('proposta.' .. tostring(tipo)) end
local function nome_tratado(tipo) return L('tratado.' .. tostring(tipo)) end

-- dias (inteiros) até um tick, pelo meu relógio
local function dias_ate(tick)
    local agora = adaptador.tick_absoluto()
    if not (tick and agora) then return nil end
    return math.max(0, math.ceil((tick - agora) / adaptador.TICKS_POR_DIA))
end

local function estado_relacao(r)
    if r.estado == 'guerra' then return L('relacao.guerra'), COLOR_RED end
    if r.vassalo then return L('relacao.vassalagem'), COLOR_LIGHTMAGENTA end
    if r.alianca then return L('relacao.alianca'), COLOR_LIGHTGREEN end
    if r.passagem then return L('relacao.passagem'), COLOR_GREEN end
    return L('relacao.paz'), COLOR_WHITE
end

local function cor_reputacao(rep)
    if rep >= 70 then return COLOR_LIGHTGREEN end
    if rep >= 40 then return COLOR_WHITE end
    if rep >= 20 then return COLOR_YELLOW end
    return COLOR_RED
end

-- barra "=====-----" de 0 a 100
local function barra(valor, largura)
    local n = math.max(0, math.min(largura, math.floor(valor / 100 * largura + 0.5)))
    return ('='):rep(n), ('-'):rep(largura - n)
end

-- quebra texto em linhas de até `largura` colunas (já convertido para a fonte do DF)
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

-- "3 barras de ferro, 2 barris de vinho" (nomes podem ser texto ou mensagem do catálogo, no caso da IA)
local function descrever_linhas(lista)
    local r = {}
    for _, l in ipairs(lista or {}) do r[#r + 1] = l.quantidade .. ' ' .. ler(l.nome or l.chave) end
    return table.concat(r, ', ')
end

local function descrever_troca(p)
    return descrever_linhas(p.oferta), descrever_linhas(p.pedido)
end

-- acordo: o que quem propõe manda por mês, o que recebe por mês
local function descrever_acordo(p)
    return descrever_linhas(p.entrega), descrever_linhas(p.recebe)
end

local function nome_regiao(id)
    local r = id and mapa.regiao(id)
    return r and r.nome or tostring(id)
end

-- termos de ultimato, tributo, vassalagem, cessão e chamado (DIP-05..07), em uma frase
local function descrever_guerra(p)
    local v = {carga = descrever_linhas(p.linhas), n = p.meses or 0, regiao = nome_regiao(p.regiao),
               inimigo = nome_reino(p.inimigo), paga = nome_reino(p.paga), vassalo = nome_reino(p.vassalo),
               cedente = nome_reino(p.cedente), prazo = diplo.PRAZO_ULTIMATO}
    if p.tipo == 'ultimato' then return L(p.exige == 'regiao' and 'proposta.termos.ultimato_regiao'
                                          or 'proposta.termos.ultimato_tributo', v) end
    if p.tipo == 'tributo' or p.tipo == 'vassalagem' or p.tipo == 'cessao' or p.tipo == 'chamado' then
        return L('proposta.termos.' .. p.tipo, v)
    end
end

MESES_REPETIR = {0, 3, 6, 12}

-------------------------------------------------------------------------------
-- Janela de carga (enviar caravana / propor troca)
-------------------------------------------------------------------------------

JanelaCarga = defclass(JanelaCarga, tema.Janela)
JanelaCarga.ATTRS{
    frame = {w = 100, h = 42},
    resizable = true,
    destino = DEFAULT_NIL,
    modo = 'caravana',          -- 'caravana' | 'troca'
}

function JanelaCarga:init()
    self.frame_title = t(L(self.modo == 'troca' and 'carga.titulo_troca' or 'carga.titulo_caravana', {reino = nome_reino(self.destino)}))
    self.meus = adaptador.listar_mercadorias()
    self.oferta = {}     -- chave -> quantidade
    self.pedido = {}     -- chave -> quantidade
    self.meses = 0       -- troca repetida todo mês por N meses = acordo comercial (DIP-04)
    self.contador = 0
    if self.modo == 'troca' then mp().pedir_mercado(self.destino) end
    local troca = self.modo == 'troca'
    local largura = troca and 47 or 96
    local dias = mapa.dias_entre_reinos(self:eu(), self.destino)
    self:addviews{
        widgets.Label{frame = {t = 0, l = 0, r = 0, h = 3}, auto_height = false, text = tema.tokens({
            {L(troca and 'carga.instrucao_troca' or 'carga.instrucao_caravana'), COLOR_WHITE}, NEWLINE,
            {L('carga.viagem', {dias = dias and L('geral.dias', {n = math.ceil(dias)}) or '?',
                                reino = nome_reino(self.destino)}), COLOR_GREY}, NEWLINE,
            {troca and L('carga.voltam') or '', COLOR_GREY}})},
        tema.Secao{frame = {t = 4, l = 0, w = largura}, texto = L('carga.suas')},
        widgets.List{view_id = 'meus', frame = {t = 5, l = 0, w = largura, b = 7},
                     on_submit = function(_, c) self:digitar(self.oferta, c) end},
        widgets.Panel{
            frame = {t = 4, l = 49, r = 0, b = 7},
            visible = troca,
            subviews = {
                tema.Secao{frame = {t = 0, l = 0, r = 0}, texto = L('carga.pedir_de', {reino = nome_reino(self.destino)})},
                widgets.List{view_id = 'deles', frame = {t = 1, l = 0, r = 0, b = 0},
                             on_submit = function(_, c) self:digitar(self.pedido, c) end},
            },
        },
        widgets.Label{view_id = 'resumo', frame = {b = 4, l = 0, r = 0, h = 2}, text = '', auto_height = false},
        widgets.Label{frame = {b = 2, l = 0, r = 0}, text = tema.tokens({
            {L('carga.tecla_setas'), COLOR_LIGHTGREEN}, {L('carga.ajuda_setas') .. '   ', COLOR_GREY},
            {L('carga.tecla_shift'), COLOR_LIGHTGREEN}, {': -10/+10   ', COLOR_GREY},
            {'Enter', COLOR_LIGHTGREEN}, {L('carga.ajuda_enter') .. '   ', COLOR_GREY},
            {troca and 'Tab' or '', COLOR_LIGHTGREEN}, {troca and L('carga.ajuda_tab') or '', COLOR_GREY}})},
        tema.Botao{frame = {b = 0, l = 0}, key = 'CUSTOM_CTRL_E',
                   label = L(troca and 'carga.enviar_proposta' or 'carga.despachar'),
                   cor = COLOR_YELLOW, on_activate = function() self:confirmar() end},
        tema.Botao{frame = {b = 0, l = 32}, key = 'LEAVESCREEN', label = L('geral.cancelar'),
                   on_activate = function() self.parent_view:dismiss() end},
        tema.Botao{frame = {b = 0, l = 50, w = 4 + #t(L('carga.repetir', {n = 12}))}, key = 'CUSTOM_CTRL_R', visible = troca,
                   label = function()
                       return self.meses > 0 and L('carga.repetir', {n = self.meses}) or L('carga.repetir_nao')
                   end,
                   cor = function() return self.meses > 0 and COLOR_LIGHTCYAN or COLOR_GREY end,
                   on_activate = function()
                       for i, m in ipairs(MESES_REPETIR) do
                           if m == self.meses then self.meses = MESES_REPETIR[i % #MESES_REPETIR + 1] break end
                       end
                       self:atualizar()
                   end},
    }
    self.foco = 'meus'
    self:atualizar()
end

function JanelaCarga:eu()
    local e = mp().estado()
    return e.eu and e.eu.reino
end

function JanelaCarga:digitar(tabela, c)
    if not (c and c.chave) then return end
    dialogs.showInputPrompt(t(L('carga.quantidade')), t(L('carga.quantos', {max = c.maximo})), COLOR_WHITE,
        tostring(tabela[c.chave] or 0), function(txt)
            local n = math.floor(tonumber(txt) or 0)
            tabela[c.chave] = math.max(0, math.min(c.maximo, n))
            self:atualizar()
        end)
end

function JanelaCarga:somar(delta)
    local lista = self.subviews[self.foco]
    local _, c = lista:getSelected()
    if not (c and c.chave) then return end
    local tabela = self.foco == 'meus' and self.oferta or self.pedido
    tabela[c.chave] = math.max(0, math.min(c.maximo, (tabela[c.chave] or 0) + delta))
    self:atualizar()
end

function JanelaCarga:focar(id)
    self.foco = id
    self.subviews.meus.active = id == 'meus'
    self.subviews.deles.active = id == 'deles'
end

function JanelaCarga:onInput(keys)
    if keys.KEYBOARD_CURSOR_RIGHT then self:somar(1) return true end
    if keys.KEYBOARD_CURSOR_LEFT then self:somar(-1) return true end
    if keys.KEYBOARD_CURSOR_RIGHT_FAST then self:somar(10) return true end
    if keys.KEYBOARD_CURSOR_LEFT_FAST then self:somar(-10) return true end
    if keys.CHANGETAB and self.modo == 'troca' then
        self:focar(self.foco == 'meus' and 'deles' or 'meus')
        return true
    end
    -- clicar numa lista também muda o foco
    if keys._MOUSE_L and self.modo == 'troca' then
        for _, id in ipairs({'meus', 'deles'}) do
            if self.subviews[id]:getMousePos() then self:focar(id) end
        end
    end
    return JanelaCarga.super.onInput(self, keys)
end

local function linhas(grupos, escolhidos, nome_em_utf8, largura)
    local choices = {}
    for _, g in ipairs(grupos) do
        local q = escolhidos[g.chave] or 0
        local nome = nome_em_utf8 and t(ler(g.nome)) or g.nome
        local preco = ' ' .. num(g.valor // math.max(1, g.quantidade)) .. '$'
        nome = nome:sub(1, largura - 12 - #preco)
        choices[#choices + 1] = {
            text = {{text = ('%3d/%-3d '):format(q, g.quantidade), pen = q > 0 and COLOR_LIGHTGREEN or COLOR_DARKGREY},
                    {text = nome, pen = q > 0 and COLOR_WHITE or COLOR_GREY},
                    {text = preco, pen = COLOR_DARKGREY}},
            chave = g.chave, maximo = g.quantidade, nome = g.nome, valor_unit = g.valor / math.max(1, g.quantidade),
        }
    end
    if #choices == 0 then choices[1] = {text = {{text = t(L('carga.nada')), pen = COLOR_DARKGREY}}} end
    return choices
end

function JanelaCarga:atualizar()
    local function trocar(lista, choices)
        local i = lista:getSelected()
        lista:setChoices(choices)
        if i and i <= #choices then lista:setSelected(i) end
    end
    local largura = self.modo == 'troca' and 47 or 96
    trocar(self.subviews.meus, linhas(self.meus, self.oferta, false, largura))
    local valor_oferta, valor_pedido, n_oferta, n_pedido = 0, 0, 0, 0
    for _, g in ipairs(self.meus) do
        local q = self.oferta[g.chave] or 0
        valor_oferta = valor_oferta + q * g.valor / math.max(1, g.quantidade)
        n_oferta = n_oferta + q
    end
    local tk = {{text = t(L('carga.oferecendo') .. ' '), pen = COLOR_GREY},
                {text = t(L('carga.itens_valor', {n = n_oferta, valor = num(math.floor(valor_oferta))})), pen = COLOR_WHITE}}
    if self.modo == 'troca' then
        self.deles = mp().mercado_de(self.destino) or self.deles or {}
        trocar(self.subviews.deles, linhas(self.deles, self.pedido, true, 47))
        for _, g in ipairs(self.deles) do
            local q = self.pedido[g.chave] or 0
            valor_pedido = valor_pedido + q * g.valor / math.max(1, g.quantidade)
            n_pedido = n_pedido + q
        end
        tk[#tk + 1] = {text = t('     ' .. L('carga.pedindo') .. ' '), pen = COLOR_GREY}
        tk[#tk + 1] = {text = t(L('carga.itens_valor', {n = n_pedido, valor = num(math.floor(valor_pedido))})), pen = COLOR_WHITE}
        tk[#tk + 1] = NEWLINE
        if #self.deles == 0 then
            tk[#tk + 1] = {text = t(L('carga.aguardando_lista', {reino = nome_reino(self.destino)})), pen = COLOR_YELLOW}
        elseif valor_pedido > 0 and n_oferta > 0 then
            local saldo = valor_oferta - valor_pedido
            tk[#tk + 1] = {text = t(L('carga.balanco') .. ' '), pen = COLOR_GREY}
            tk[#tk + 1] = {text = t((saldo >= 0 and '+' or '') .. num(math.floor(saldo)) .. '$ '
                .. L(saldo >= 0 and 'carga.generosa' or 'carga.vantajosa')),
                pen = saldo >= 0 and COLOR_LIGHTGREEN or COLOR_YELLOW}
        end
        if self.meses > 0 then
            tk[#tk + 1] = {text = t('   ' .. L('carga.acordo_explica', {n = self.meses})), pen = COLOR_LIGHTCYAN}
        end
    end
    self.subviews.resumo:setText(tk)
end

function JanelaCarga:onRenderBody(dc)
    -- a lista do outro reino chega pela rede
    if self.modo == 'troca' and (not self.deles or #self.deles == 0) then
        self.contador = self.contador + 1
        if self.contador % 30 == 0 then self:atualizar() end
    end
    JanelaCarga.super.onRenderBody(self, dc)
end

function JanelaCarga:confirmar()
    local selecao = {}
    for chave, q in pairs(self.oferta) do if q > 0 then selecao[#selecao + 1] = {chave = chave, quantidade = q} end end
    if #selecao == 0 then
        tema.mensagem(L('carga.carga'), L('carga.escolha_uma'), COLOR_YELLOW)
        return
    end
    local pedido = {}
    if self.modo == 'troca' then
        for _, g in ipairs(self.deles or {}) do
            local q = self.pedido[g.chave] or 0
            if q > 0 then
                pedido[#pedido + 1] = {chave = g.chave, nome = g.nome, quantidade = q,
                                       valor_unit = g.valor / math.max(1, g.quantidade)}
            end
        end
        if #pedido == 0 then
            tema.mensagem(L('proposta.troca_titulo'), L('carga.escolha_pedido'), COLOR_YELLOW)
            return
        end
    end
    if self.modo == 'troca' and self.meses > 0 then
        -- acordo: nada sai da fortaleza agora; cada lado manda a sua parte uma vez por mês
        local entrega = {}
        for _, g in ipairs(self.meus) do
            local q = self.oferta[g.chave] or 0
            if q > 0 then
                entrega[#entrega + 1] = {chave = g.chave, nome = texto.para_utf8(g.nome), quantidade = q,
                                         valor_unit = g.valor / math.max(1, g.quantidade)}
            end
        end
        if not mp().propor(self.destino, 'acordo', nil, nil, {entrega = entrega, recebe = pedido, meses = self.meses}) then
            tema.mensagem(L('carga.carga'), L('carga.sem_conexao'), COLOR_RED)
            return
        end
        self.parent_view:dismiss()
        return
    end
    local itens, err = adaptador.retirar_mercadorias(selecao, texto.para_utf8)
    if not itens then
        tema.mensagem(L('carga.carga'), ler(err), COLOR_RED)
        return
    end
    local ok
    if self.modo == 'troca' then ok = mp().propor(self.destino, 'troca', itens, pedido)
    else ok = mp().enviar_caravana(self.destino, itens) end
    if not ok then
        tema.mensagem(L('carga.carga'), L('carga.sem_conexao'), COLOR_RED)
        return
    end
    self.parent_view:dismiss()
end

TelaCarga = defclass(TelaCarga, gui.ZScreen)
TelaCarga.ATTRS{focus_path = 'terra-media/carga', destino = DEFAULT_NIL, modo = 'caravana'}
function TelaCarga:init() self:addviews{JanelaCarga{destino = self.destino, modo = self.modo}} end

-------------------------------------------------------------------------------
-- Janela principal
-------------------------------------------------------------------------------

local LARG_ESQ = 48
local LARGURA = 104

JanelaDiplomacia = defclass(JanelaDiplomacia, tema.Janela)
JanelaDiplomacia.ATTRS{
    frame = {w = LARGURA, h = 50},
    resizable = true,
}

function JanelaDiplomacia:init()
    self.frame_title = t(L('diplo.titulo'))
    self.contador = 0
    local function rel() return self:relacao_atual() end
    local function em_paz() local r = rel() return r ~= nil and r.estado ~= 'guerra' end
    local function nome_alvo() return nome_reino(self:alvo()) end
    local function sem_partida() return not rel() and L('diplo.sem_partida_motivo') end

    local acoes = {
        {'CUSTOM_C', L('diplo.acao_caravana'), function() self:carga('caravana') end, em_paz,
         function() return sem_partida() or L('diplo.motivo_guerra_caravana', {reino = nome_alvo()}) end},
        {'CUSTOM_T', L('diplo.acao_troca'), function() self:carga('troca') end, em_paz,
         function() return sem_partida() or L('diplo.motivo_guerra_troca', {reino = nome_alvo()}) end},
        {'CUSTOM_S', L('diplo.acao_passagem'), function() self:propor('passagem') end,
         function() local r = rel() return em_paz() and not r.alianca and not r.passagem end,
         function() local r = rel() return sem_partida()
             or (r.estado == 'guerra' and L('diplo.motivo_em_guerra'))
             or L('diplo.motivo_ja_passagem') end},
        {'CUSTOM_A', L('diplo.acao_alianca'), function() self:propor('alianca') end,
         function() local r = rel() return em_paz() and not r.alianca end,
         function() local r = rel() return sem_partida()
             or (r.estado == 'guerra' and L('diplo.motivo_em_guerra')) or L('diplo.motivo_ja_aliados') end},
        {'CUSTOM_P', L('diplo.acao_paz'), function() self:propor('paz') end,
         function() local r = rel() return r ~= nil and r.estado == 'guerra' end,
         function() return sem_partida() or L('diplo.motivo_ja_paz') end},
        {'CUSTOM_SHIFT_S', L('diplo.acao_romper_passagem'), function() self:romper('passagem') end,
         function() local r = rel() return r ~= nil and r.passagem and not r.alianca end,
         function() return sem_partida() or L('diplo.motivo_sem_passagem') end},
        {'CUSTOM_SHIFT_A', L('diplo.acao_romper_alianca'), function() self:romper('alianca') end,
         function() local r = rel() return r ~= nil and r.alianca end,
         function() return sem_partida() or L('diplo.motivo_sem_alianca') end},
        {'CUSTOM_SHIFT_G', L('diplo.acao_guerra'), function() self:guerra() end, em_paz,
         function() return sem_partida() or L('diplo.motivo_ja_guerra') end, COLOR_RED},
        {'CUSTOM_G', L('diplo.acao_tratados'), function() self:tratados() end, function() return rel() ~= nil end,
         sem_partida, COLOR_YELLOW},
    }
    local botoes = {}
    for i, a in ipairs(acoes) do
        botoes[#botoes + 1] = tema.Botao{frame = {t = i - 1, l = 0, w = 38}, key = a[1], label = a[2],
            on_activate = a[3], enabled = a[4], motivo = a[5], cor = a[6] or COLOR_WHITE}
    end

    local D = LARG_ESQ + 2
    self:addviews{
        tema.Brasao{frame = {t = 0, l = 0}, reino = function() local _, _, eu = self:estado() return eu end},
        widgets.Label{view_id = 'cabecalho', frame = {t = 0, l = 8, w = LARG_ESQ - 8, h = 4}, text = '',
                      auto_height = false},
        tema.Secao{frame = {t = 5, l = 0, w = LARG_ESQ}, texto = L('diplo.reinos')},
        widgets.List{view_id = 'reinos', frame = {t = 6, l = 0, w = LARG_ESQ, h = 4},
                     on_select = function() self:atualizar_detalhe() end},
        widgets.Label{frame = {t = 11, l = 0, w = LARG_ESQ}, text = tema.tokens({
            {L('diplo.escolha_reino'), COLOR_DARKGREY}})},
        -- reino selecionado
        tema.Brasao{frame = {t = 0, l = D}, reino = function() return self:alvo() end},
        widgets.Label{view_id = 'detalhe', frame = {t = 0, l = D + 8, r = 0, h = 5}, text = '', auto_height = false},
        tema.Secao{frame = {t = 5, l = D, r = 0}, texto = function()
            local alvo = self:alvo()
            return alvo and L('diplo.acoes_com', {reino = nome_reino(alvo)}) or L('diplo.acoes')
        end},
        widgets.Panel{frame = {t = 6, l = D, w = 38, h = #botoes}, subviews = botoes},
        widgets.Label{view_id = 'dica', frame = {t = 16, l = D, r = 0, h = 3}, text = '', auto_height = false},
        -- listas
        tema.Secao{frame = {t = 19, l = 0, r = 0}, texto = function()
            local n = self.n_recebidas or 0
            return L(n > 0 and 'diplo.propostas_esperando' or 'diplo.propostas', {n = n})
        end},
        widgets.List{view_id = 'propostas', frame = {t = 20, l = 0, r = 0, h = 5},
                     on_submit = function(_, c) self:abrir_proposta(c) end,
                     on_double_click = function(_, c) self:abrir_proposta(c) end},
        tema.Secao{frame = {t = 26, l = 0, r = 0}, texto = L('geral.caravanas_caminho')},
        widgets.Label{view_id = 'caravanas', frame = {t = 27, l = 0, r = 0, h = 4}, text = '', auto_height = false},
        tema.Secao{frame = {t = 32, l = 0, r = 0}, texto = L('diplo.noticias')},
        widgets.Label{view_id = 'noticias', frame = {t = 33, l = 0, r = 0, b = 2}, text = '', auto_height = false},
        tema.Botao{frame = {b = 0, l = 0}, key = 'CUSTOM_M', label = L('diplo.ver_mapa'),
                   on_activate = function() dfhack.run_script('terra-media/mapa') end},
    }
    self:atualizar()
end

function JanelaDiplomacia:estado()
    local e = mp().estado()
    local pub = e.sala and e.sala.diplomacia
    return e, pub, e.eu and e.eu.reino
end

function JanelaDiplomacia:alvo()
    local lista = self.subviews and self.subviews.reinos
    if not lista then return nil end
    local _, c = lista:getSelected()
    return c and c.id
end

function JanelaDiplomacia:relacao_atual()
    local _, pub, eu = self:estado()
    local alvo = self:alvo()
    if not (pub and eu and alvo) then return nil end
    return diplo.relacao_publica(pub, eu, alvo)
end

function JanelaDiplomacia:atualizar()
    local e, pub, eu = self:estado()
    if not (pub and eu) then
        self.subviews.cabecalho:setText(tema.tokens({{L('diplo.sem_partida'), COLOR_YELLOW}, NEWLINE,
            {L('diplo.sem_partida_1'), COLOR_GREY}, NEWLINE,
            {L('diplo.sem_partida_2'), COLOR_GREY}}))
        return
    end
    local rep = (pub.reputacao or {})[eu] or diplo.REPUTACAO_INICIAL
    local cheio, vazio = barra(rep, 20)
    local cab = {
        {text = t(nome_reino(eu)), pen = tema.cor_reino(eu)}, NEWLINE,
        {text = t(L('diplo.reputacao') .. ' '), pen = COLOR_GREY}, {text = cheio, pen = cor_reputacao(rep)},
        {text = vazio, pen = COLOR_DARKGREY}, {text = ' ' .. rep, pen = cor_reputacao(rep)}, NEWLINE,
    }
    if not e.conectado then cab[#cab + 1] = {text = t(L('diplo.sem_conexao')), pen = COLOR_RED} end
    self.subviews.cabecalho:setText(cab)

    -- reinos
    local donos = {}
    for _, j in ipairs(e.sala.jogadores or {}) do if j.reino then donos[j.reino] = j end end
    local choices = {}
    local participantes = (e.sala.regras and e.sala.regras.reinos) or reinos.ORDEM
    for _, id in ipairs(participantes) do
        if id ~= eu then
            local r = diplo.relacao_publica(pub, eu, id)
            local est, cor = estado_relacao(r)
            local j = donos[id]
            local quem = j and (j.nome .. (j.conectado and '' or (' (' .. L('sala.est_ia') .. ')'))) or L('sala.est_ia')
            choices[#choices + 1] = {
                text = {{text = ('%-12s'):format(t(nome_reino(id))), pen = tema.cor_reino(id)},
                        {text = ('%-15s'):format(t(est)), pen = cor},
                        {text = t(quem):sub(1, 18), pen = COLOR_GREY}},
                id = id, dono = j,
            }
        end
    end
    local lista = self.subviews.reinos
    local i = lista:getSelected()
    lista:setChoices(choices)
    if i and i <= #choices then lista:setSelected(i) end
    self:atualizar_detalhe()

    -- propostas
    local ps, recebidas = {}, 0
    for _, p in ipairs(pub.propostas or {}) do
        if p.de == eu or p.para == eu then
            local entrada = p.para == eu
            if entrada then recebidas = recebidas + 1 end
            local desc = entrada and L('diplo.recebida', {reino = nome_reino(p.de), tipo = nome_proposta(p.tipo)})
                or L('diplo.enviada', {reino = nome_reino(p.para), tipo = nome_proposta(p.tipo)})
            if p.tipo == 'troca' then
                local of, pe = descrever_troca(p)
                desc = desc .. ': ' .. L('diplo.troca_por', {oferta = of, pedido = pe})
            elseif p.tipo == 'acordo' then
                local en, re = descrever_acordo(p)
                desc = desc .. ': ' .. L('diplo.acordo_por', {entrega = en, recebe = re, n = p.meses or 0})
            elseif descrever_guerra(p) then
                desc = desc .. ': ' .. descrever_guerra(p)
            end
            ps[#ps + 1] = {text = {{text = entrada and '! ' or '  ', pen = COLOR_YELLOW},
                                   {text = t(desc):sub(1, LARGURA - 10), pen = entrada and COLOR_WHITE or COLOR_GREY}},
                           proposta = p, entrada = entrada}
        end
    end
    if #ps == 0 then ps[1] = {text = {{text = t(L('diplo.nenhuma_proposta')), pen = COLOR_DARKGREY}}} end
    self.n_recebidas = recebidas
    local lp = self.subviews.propostas
    local ip = lp:getSelected()
    lp:setChoices(ps)
    if ip and ip <= #ps then lp:setSelected(ip) end

    -- caravanas
    local cv = {}
    for _, c in ipairs(pub.caravanas or {}) do
        if c.de == eu or c.para == eu then
            local d = dias_ate(c.chegada_tick)
            local quando = c.para == eu and (d and L('diplo.chega_em', {n = d}) or L('diplo.a_caminho'))
                or L('diplo.marcha_de', {n = math.ceil(c.dias or 0)})
            cv[#cv + 1] = {text = t(nome_reino(c.de)), pen = tema.cor_reino(c.de)}
            cv[#cv + 1] = {text = ' > ', pen = COLOR_GREY}
            cv[#cv + 1] = {text = t(nome_reino(c.para)), pen = tema.cor_reino(c.para)}
            cv[#cv + 1] = {text = t('   ' .. L('diplo.caravana_linha', {n = c.itens, valor = num(c.valor or 0), quando = quando})), pen = COLOR_WHITE}
            cv[#cv + 1] = NEWLINE
        end
    end
    for _, ac in ipairs(pub.acordos or {}) do
        if ac.de == eu or ac.para == eu then
            local outro = ac.de == eu and ac.para or ac.de
            local manda, recebe = descrever_linhas(ac.de == eu and ac.entrega or ac.recebe),
                                  descrever_linhas(ac.de == eu and ac.recebe or ac.entrega)
            local chave = ac.vassalagem and 'diplo.vassalagem_linha' or (ac.tributo and 'diplo.tributo_linha')
                or 'diplo.acordo_linha'
            cv[#cv + 1] = {text = t(L(chave, {reino = nome_reino(outro), manda = manda, recebe = recebe,
                                              n = ac.restantes or 0,
                                              quem = nome_reino(ac.de), carga = descrever_linhas(ac.entrega)}))
                                              :sub(1, LARGURA - 6),
                           pen = COLOR_LIGHTCYAN}
            cv[#cv + 1] = NEWLINE
        end
    end
    if #cv == 0 then cv[1] = {text = t(L('geral.nenhuma')), pen = COLOR_DARKGREY} end
    self.subviews.caravanas:setText(cv)

    -- notícias (mais recentes primeiro)
    local nt = {}
    local ns = pub.noticias or {}
    for k = #ns, math.max(1, #ns - 14), -1 do
        nt[#nt + 1] = {text = '- ', pen = COLOR_BROWN}
        local txt = idioma.eh_mensagem(ns[k]) and ler(ns[k]) or (mp().com_nomes(ns[k]):gsub('alianca', 'aliança'))   -- antigas: texto
        nt[#nt + 1] = {text = t(txt):sub(1, LARGURA - 8), pen = k == #ns and COLOR_WHITE or COLOR_GREY}
        nt[#nt + 1] = NEWLINE
    end
    if #nt == 0 then nt[1] = {text = t(L('diplo.nada_ainda')), pen = COLOR_DARKGREY} end
    self.subviews.noticias:setText(nt)
end

function JanelaDiplomacia:atualizar_detalhe()
    local alvo = self:alvo()
    local r = self:relacao_atual()
    local _, pub, eu = self:estado()
    if not (alvo and r) then
        self.subviews.detalhe:setText('')
        self.subviews.dica:setText('')
        return
    end
    local est, cor = estado_relacao(r)
    local rep = (pub.reputacao or {})[alvo] or diplo.REPUTACAO_INICIAL
    local dias = mapa.dias_entre_reinos(eu, alvo)
    local reino = reinos.obter(alvo)
    self.subviews.detalhe:setText({
        {text = t(reino.nome), pen = tema.cor_reino(alvo)}, {text = t(' - ' .. reino.titulo), pen = COLOR_GREY}, NEWLINE,
        {text = t(L('diplo.relacao') .. ' '), pen = COLOR_GREY}, {text = t(est), pen = cor}, NEWLINE,
        {text = t(L('diplo.reputacao_deles') .. ' '), pen = COLOR_GREY}, {text = tostring(rep), pen = cor_reputacao(rep)}, NEWLINE,
        {text = t(L('diplo.marcha_capitais') .. ' '), pen = COLOR_GREY},
        {text = t(dias and L('geral.dias', {n = math.ceil(dias)}) or '-'), pen = COLOR_LIGHTCYAN},
    })
    local dica
    if r.estado == 'guerra' then
        dica = L('diplo.dica_guerra')
    elseif r.alianca then
        dica = L('diplo.dica_alianca', {n = -diplo.REP.romper_alianca})
    elseif r.passagem then
        dica = L('diplo.dica_passagem')
    else
        dica = L('diplo.dica_paz', {passagem = diplo.IA_MIN_REPUTACAO.passagem, alianca = diplo.IA_MIN_REPUTACAO.alianca})
    end
    local tk = {}
    for _, l in ipairs(quebrar(dica, LARGURA - LARG_ESQ - 8)) do
        tk[#tk + 1] = {text = l, pen = COLOR_DARKGREY}
        tk[#tk + 1] = NEWLINE
    end
    self.subviews.dica:setText(tk)
end

function JanelaDiplomacia:guerra()
    local alvo = self:alvo()
    if not alvo then return end
    local r = self:relacao_atual() or {}
    local custo = -diplo.REP.guerra
    if r.alianca then custo = -diplo.REP.guerra_aliado elseif r.passagem then custo = -diplo.REP.guerra_passagem end
    tema.confirmar(L('diplo.acao_guerra'),
        L(r.alianca and 'diplo.confirmar_guerra_aliado' or 'diplo.confirmar_guerra', {reino = nome_reino(alvo), n = custo}),
        L('diplo.acao_guerra'), function() mp().declarar_guerra(alvo) end, COLOR_RED)
end

function JanelaDiplomacia:propor(tipo)
    local alvo = self:alvo()
    if not alvo then return end
    if mp().propor(alvo, tipo) then
        local j
        for _, c in ipairs(self.subviews.reinos:getChoices()) do if c.id == alvo then j = c.dono end end
        if not (j and j.conectado) then
            tema.mensagem(L('diplo.proposta_enviada'), L('diplo.ia_responde_hora', {reino = nome_reino(alvo)}))
        end
    else
        tema.mensagem(L('diplo.proposta'), L('diplo.sem_conexao_sala'), COLOR_RED)
    end
end

function JanelaDiplomacia:romper(tratado)
    local alvo = self:alvo()
    if not alvo then return end
    local custo = tratado == 'alianca' and -diplo.REP.romper_alianca or -diplo.REP.romper_passagem
    tema.confirmar(L('diplo.romper_titulo'), L('diplo.romper_confirmar', {tratado = nome_tratado(tratado),
        reino = nome_reino(alvo), n = custo}), L('diplo.romper'),
        function() mp().romper_tratado(alvo, tratado) end, COLOR_YELLOW)
end

function JanelaDiplomacia:tratados()
    local alvo = self:alvo()
    if alvo then dfhack.run_script('terra-media/tratados', alvo) end
end

function JanelaDiplomacia:carga(modo)
    local alvo = self:alvo()
    if alvo then TelaCarga{destino = alvo, modo = modo}:show() end
end

local function aceitar_troca(p)
    local tem = adaptador.contar_mercadorias()
    local faltas = {}
    for _, l in ipairs(p.pedido or {}) do
        if (tem[l.chave] or 0) < l.quantidade then
            faltas[#faltas + 1] = L('diplo.falta_item', {n = l.quantidade, nome = ler(l.nome or l.chave), tem = tem[l.chave] or 0})
        end
    end
    if #faltas > 0 then
        tema.mensagem(L('proposta.troca_titulo'), L('diplo.faltam', {lista = table.concat(faltas, ', ')}), COLOR_RED)
        return
    end
    local itens, err = adaptador.retirar_mercadorias(p.pedido, texto.para_utf8)
    if not itens then tema.mensagem(L('proposta.troca_titulo'), ler(err), COLOR_RED) return end
    if not mp().responder_proposta(p.id, true, itens) then
        tema.mensagem(L('proposta.troca_titulo'), L('diplo.sem_conexao_voltaram'), COLOR_RED)
    end
end

function JanelaDiplomacia:abrir_proposta(c)
    if not (c and c.proposta) then return end
    local p = c.proposta
    if not c.entrada then
        tema.escolher(L('diplo.sua_proposta'), L(p.tipo == 'troca' and 'diplo.sua_proposta_troca' or 'diplo.sua_proposta_texto',
                {tipo = nome_proposta(p.tipo), reino = nome_reino(p.para)}),
            {{label = L('diplo.cancelar_proposta'), key = 'CUSTOM_C', fn = function() mp().cancelar_proposta(p.id) end},
             {label = L('geral.fechar'), key = 'LEAVESCREEN'}})
        return
    end
    local txt = L('diplo.recebida', {reino = nome_reino(p.de), tipo = nome_proposta(p.tipo)}) .. '.'
    if p.tipo == 'troca' then
        local of, pe = descrever_troca(p)
        txt = txt .. '\n\n' .. L('diplo.detalhe_troca', {oferta = of, valor = num(p.valor_oferta or 0), pedido = pe})
    elseif p.tipo == 'acordo' then
        local en, re = descrever_acordo(p)
        txt = txt .. '\n\n' .. L('diplo.detalhe_acordo', {entrega = en, recebe = re, n = p.meses or 0,
                                                          custo = -diplo.REP.acordo_quebrado})
    elseif descrever_guerra(p) then
        txt = txt .. '\n\n' .. descrever_guerra(p) .. '\n\n' .. L('proposta.consequencia.' .. p.tipo,
            {prazo = diplo.PRAZO_ULTIMATO, custo = -diplo.REP.recusar_chamado, reino = nome_reino(p.de)})
    elseif p.tipo == 'paz' then
        txt = txt .. '\n\n' .. L('diplo.detalhe_paz', {n = diplo.REP.paz})
    elseif p.tipo == 'alianca' then
        txt = txt .. '\n\n' .. L('diplo.detalhe_alianca')
    else
        txt = txt .. '\n\n' .. L('diplo.detalhe_passagem')
    end
    tema.escolher(L('diplo.proposta_de', {reino = nome_reino(p.de)}), txt, {
        {label = L('diplo.aceitar'), key = 'CUSTOM_A', cor = COLOR_LIGHTGREEN, fn = function()
            if p.tipo == 'troca' then aceitar_troca(p) else mp().responder_proposta(p.id, true) end
        end},
        {label = L('diplo.recusar'), key = 'CUSTOM_R', cor = COLOR_RED, fn = function() mp().responder_proposta(p.id, false) end},
        {label = L('diplo.depois'), key = 'LEAVESCREEN'},
    }, COLOR_WHITE, 70)
end

function JanelaDiplomacia:onRenderBody(dc)
    self.contador = self.contador + 1
    if self.contador % 20 == 0 then self:atualizar() end
    JanelaDiplomacia.super.onRenderBody(self, dc)
end

TelaDiplomacia = defclass(TelaDiplomacia, gui.ZScreen)
TelaDiplomacia.ATTRS{focus_path = 'terra-media/diplomacia'}
function TelaDiplomacia:init() self:addviews{JanelaDiplomacia{}} end
function TelaDiplomacia:onDismiss() view = nil end

if dfhack_flags.module then return end

if not dfhack.isMapLoaded() or not dfhack.world.isFortressMode() then
    qerror(t(L('erro.carregue_fortaleza')))
end
view = view and view:raise() or TelaDiplomacia{}:show()
