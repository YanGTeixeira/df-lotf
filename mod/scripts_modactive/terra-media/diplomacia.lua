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

local t, num = texto.t, texto.numero

local function mp() return reqscript('internal/terra-media/multiplayer') end

local function nome_reino(id)
    local r = id and reinos.obter(id)
    return r and r.nome or tostring(id)
end

local NOMES_PROPOSTA = {paz = 'paz', alianca = 'aliança', passagem = 'passagem', troca = 'troca'}

-- dias (inteiros) até um tick, pelo meu relógio
local function dias_ate(tick)
    local agora = adaptador.tick_absoluto()
    if not (tick and agora) then return nil end
    return math.max(0, math.ceil((tick - agora) / adaptador.TICKS_POR_DIA))
end

local function estado_relacao(r)
    if r.estado == 'guerra' then return 'GUERRA', COLOR_LIGHTRED end
    if r.alianca then return 'aliança', COLOR_LIGHTGREEN end
    if r.passagem then return 'paz + passagem', COLOR_GREEN end
    return 'paz', COLOR_WHITE
end

-------------------------------------------------------------------------------
-- Janela de carga (enviar caravana / propor troca)
-------------------------------------------------------------------------------

JanelaCarga = defclass(JanelaCarga, widgets.Window)
JanelaCarga.ATTRS{
    frame = {w = 96, h = 40},
    frame_inset = 1,
    resizable = true,
    destino = DEFAULT_NIL,
    modo = 'caravana',          -- 'caravana' | 'troca'
}

function JanelaCarga:init()
    self.frame_title = t((self.modo == 'troca' and 'Propor troca a ' or 'Enviar caravana a ')
        .. nome_reino(self.destino))
    self.meus = adaptador.listar_mercadorias()
    self.oferta = {}     -- chave -> quantidade
    self.pedido = {}     -- chave -> quantidade
    if self.modo == 'troca' then mp().pedir_mercado(self.destino) end
    local largura = self.modo == 'troca' and 46 or 90
    self:addviews{
        widgets.Label{frame = {t = 0, l = 0}, text = {{text = t('Suas mercadorias (Enter: quantidade)'),
                                                         pen = COLOR_YELLOW}}},
        widgets.List{view_id = 'meus', frame = {t = 1, l = 0, w = largura, b = 6},
                     on_submit = function(_, c) self:quantidade(self.oferta, c) end},
        widgets.Panel{
            frame = {t = 0, l = 48, r = 0, b = 6},
            visible = self.modo == 'troca',
            subviews = {
                widgets.Label{frame = {t = 0, l = 0}, text = {{text = t('Pedir de ' .. nome_reino(self.destino)),
                                                                 pen = COLOR_YELLOW}}},
                widgets.List{view_id = 'deles', frame = {t = 1, l = 0, r = 0, b = 0},
                             on_submit = function(_, c) self:quantidade(self.pedido, c) end},
            },
        },
        widgets.Label{view_id = 'resumo', frame = {b = 3, l = 0, r = 0, h = 2}, text = '', auto_height = false},
        widgets.HotkeyLabel{frame = {b = 1, l = 0}, key = 'CUSTOM_CTRL_E',
                            label = t(self.modo == 'troca' and 'Enviar proposta' or 'Despachar caravana'),
                            on_activate = function() self:confirmar() end},
        widgets.WrappedLabel{frame = {b = 0, l = 0, r = 0},
            text_to_wrap = t('As mercadorias saem da fortaleza agora. Numa troca recusada, elas voltam.'),
            text_pen = COLOR_GREY},
    }
    self:atualizar()
end

function JanelaCarga:quantidade(tabela, c)
    if not c then return end
    dialogs.showInputPrompt(t('Quantidade'), t(('Quantos? (0 a %d)'):format(c.maximo)), COLOR_WHITE,
        tostring(tabela[c.chave] or 0), function(txt)
            local n = math.floor(tonumber(txt) or 0)
            tabela[c.chave] = math.max(0, math.min(c.maximo, n))
            self:atualizar()
        end)
end

local function linhas(grupos, escolhidos, nome_em_utf8)
    local choices = {}
    for _, g in ipairs(grupos) do
        local q = escolhidos[g.chave] or 0
        local nome = nome_em_utf8 and t(g.nome) or g.nome
        choices[#choices + 1] = {
            text = {{text = ('[%3d/%3d] '):format(q, g.quantidade), pen = q > 0 and COLOR_LIGHTGREEN or COLOR_GREY},
                    {text = nome, pen = COLOR_WHITE},
                    {text = ' ' .. num(g.valor // math.max(1, g.quantidade)) .. '$', pen = COLOR_GREY}},
            chave = g.chave, maximo = g.quantidade, nome = g.nome, valor_unit = g.valor / math.max(1, g.quantidade),
        }
    end
    return choices
end

function JanelaCarga:atualizar()
    local function trocar(lista, choices)
        local i = lista:getSelected()
        lista:setChoices(choices)
        if i and i <= #choices then lista:setSelected(i) end
    end
    trocar(self.subviews.meus, linhas(self.meus, self.oferta, false))
    local valor_oferta, valor_pedido = 0, 0
    for _, g in ipairs(self.meus) do valor_oferta = valor_oferta + (self.oferta[g.chave] or 0) * g.valor / math.max(1, g.quantidade) end
    if self.modo == 'troca' then
        self.deles = mp().mercado_de(self.destino) or self.deles or {}
        trocar(self.subviews.deles, linhas(self.deles, self.pedido, true))
        for _, g in ipairs(self.deles) do valor_pedido = valor_pedido + (self.pedido[g.chave] or 0) * g.valor / math.max(1, g.quantidade) end
    end
    local tk = {{text = t('Valor oferecido: '), pen = COLOR_GREY}, {text = num(math.floor(valor_oferta)), pen = COLOR_WHITE}}
    if self.modo == 'troca' then
        tk[#tk + 1] = {text = t('   Valor pedido: '), pen = COLOR_GREY}
        tk[#tk + 1] = {text = num(math.floor(valor_pedido)), pen = COLOR_WHITE}
        if #self.deles == 0 then
            tk[#tk + 1] = NEWLINE
            tk[#tk + 1] = {text = t('Aguardando a lista de mercadorias do outro reino (precisa estar na fortaleza).'),
                           pen = COLOR_GREY}
        end
    end
    self.subviews.resumo:setText(tk)
end

function JanelaCarga:onRenderBody(dc)
    -- a lista do outro reino chega pela rede
    if self.modo == 'troca' and (not self.deles or #self.deles == 0) then
        self.contador = (self.contador or 0) + 1
        if self.contador % 30 == 0 then self:atualizar() end
    end
    JanelaCarga.super.onRenderBody(self, dc)
end

function JanelaCarga:confirmar()
    local selecao = {}
    for chave, q in pairs(self.oferta) do if q > 0 then selecao[#selecao + 1] = {chave = chave, quantidade = q} end end
    if #selecao == 0 then
        dialogs.showMessage(t('Carga'), t('Escolha ao menos uma mercadoria.'), COLOR_YELLOW)
        return
    end
    local pedido = {}
    if self.modo == 'troca' then
        for _, g in ipairs(self.deles or {}) do
            local q = self.pedido[g.chave] or 0
            if q > 0 then pedido[#pedido + 1] = {chave = g.chave, nome = g.nome, quantidade = q} end
        end
        if #pedido == 0 then
            dialogs.showMessage(t('Troca'), t('Escolha o que você quer receber.'), COLOR_YELLOW)
            return
        end
    end
    local itens, err = adaptador.retirar_mercadorias(selecao, texto.para_utf8)
    if not itens then
        dialogs.showMessage(t('Carga'), t(err), COLOR_LIGHTRED)
        return
    end
    local ok
    if self.modo == 'troca' then ok = mp().propor(self.destino, 'troca', itens, pedido)
    else ok = mp().enviar_caravana(self.destino, itens) end
    if not ok then
        dialogs.showMessage(t('Carga'), t('Sem conexão com a sala: as mercadorias voltaram para a fortaleza.'),
            COLOR_LIGHTRED)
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

JanelaDiplomacia = defclass(JanelaDiplomacia, widgets.Window)
JanelaDiplomacia.ATTRS{
    frame = {w = 96, h = 46},
    frame_inset = 1,
    resizable = true,
}

function JanelaDiplomacia:init()
    self.frame_title = t('Terra-média: Diplomacia e comércio')
    self.contador = 0
    local function acao(l, key, label, fn, visivel)
        return widgets.HotkeyLabel{frame = {t = l, l = 0}, key = key, label = t(label),
                                   on_activate = fn, visible = visivel}
    end
    local function rel() return self:relacao_atual() end
    self:addviews{
        widgets.Label{view_id = 'cabecalho', frame = {t = 0, l = 0, r = 0, h = 2}, text = '', auto_height = false},
        widgets.List{view_id = 'reinos', frame = {t = 3, l = 0, w = 50, h = 5},
                     on_select = function() self:atualizar_detalhe() end},
        widgets.Label{view_id = 'detalhe', frame = {t = 9, l = 0, w = 50, h = 4}, text = '', auto_height = false},
        widgets.Panel{
            frame = {t = 3, l = 52, r = 0, h = 10},
            subviews = {
                acao(0, 'CUSTOM_G', 'Declarar guerra', function() self:guerra() end,
                    function() local r = rel() return r and r.estado ~= 'guerra' end),
                acao(1, 'CUSTOM_P', 'Propor paz', function() self:propor('paz') end,
                    function() local r = rel() return r and r.estado == 'guerra' end),
                acao(2, 'CUSTOM_A', 'Propor aliança', function() self:propor('alianca') end,
                    function() local r = rel() return r and r.estado ~= 'guerra' and not r.alianca end),
                acao(3, 'CUSTOM_S', 'Propor passagem livre', function() self:propor('passagem') end,
                    function() local r = rel() return r and r.estado ~= 'guerra' and not r.alianca and not r.passagem end),
                acao(4, 'CUSTOM_R', 'Romper aliança', function() self:romper('alianca') end,
                    function() local r = rel() return r and r.alianca end),
                acao(5, 'CUSTOM_SHIFT_R', 'Romper passagem', function() self:romper('passagem') end,
                    function() local r = rel() return r and r.passagem and not r.alianca end),
                acao(6, 'CUSTOM_C', 'Enviar caravana (presente)', function() self:carga('caravana') end,
                    function() local r = rel() return r and r.estado ~= 'guerra' end),
                acao(7, 'CUSTOM_T', 'Propor troca de mercadorias', function() self:carga('troca') end,
                    function() local r = rel() return r and r.estado ~= 'guerra' end),
            },
        },
        widgets.Label{frame = {t = 14, l = 0}, text = {{text = t('Propostas (Enter para responder ou cancelar)'),
                                                          pen = COLOR_YELLOW}}},
        widgets.List{view_id = 'propostas', frame = {t = 15, l = 0, r = 0, h = 6},
                     on_submit = function(_, c) self:abrir_proposta(c) end},
        widgets.Label{frame = {t = 22, l = 0}, text = {{text = t('Caravanas em trânsito'), pen = COLOR_YELLOW}}},
        widgets.Label{view_id = 'caravanas', frame = {t = 23, l = 0, r = 0, h = 5}, text = '', auto_height = false},
        widgets.Label{frame = {t = 29, l = 0}, text = {{text = t('Notícias'), pen = COLOR_YELLOW}}},
        widgets.Label{view_id = 'noticias', frame = {t = 30, l = 0, r = 0, b = 0}, text = '', auto_height = false},
    }
    self:atualizar()
end

function JanelaDiplomacia:estado()
    local e = mp().estado()
    local pub = e.sala and e.sala.diplomacia
    return e, pub, e.eu and e.eu.reino
end

function JanelaDiplomacia:alvo()
    local _, c = self.subviews.reinos:getSelected()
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
    local cab = {}
    if not (pub and eu) then
        cab[1] = {text = t('A diplomacia funciona durante uma partida multiplayer (botão Sala).'), pen = COLOR_YELLOW}
        self.subviews.cabecalho:setText(cab)
        return
    end
    local rep = (pub.reputacao or {})[eu] or diplo.REPUTACAO_INICIAL
    cab[#cab + 1] = {text = t('Seu reino: ' .. nome_reino(eu)), pen = COLOR_LIGHTCYAN}
    cab[#cab + 1] = {text = t('   Reputação: '), pen = COLOR_GREY}
    cab[#cab + 1] = {text = tostring(rep), pen = rep >= 50 and COLOR_LIGHTGREEN or COLOR_YELLOW}
    if not e.conectado then cab[#cab + 1] = {text = t('   (sem conexão com a sala)'), pen = COLOR_LIGHTRED} end
    self.subviews.cabecalho:setText(cab)

    -- reinos
    local donos = {}
    for _, j in ipairs(e.sala.jogadores or {}) do if j.reino then donos[j.reino] = j end end
    local choices = {}
    for _, id in ipairs(reinos.ORDEM) do
        if id ~= eu then
            local r = diplo.relacao_publica(pub, eu, id)
            local est, cor = estado_relacao(r)
            local j = donos[id]
            local quem = j and (j.nome .. (j.conectado and '' or ' (IA)')) or 'IA'
            local dias = mapa.dias_entre_reinos(eu, id)
            choices[#choices + 1] = {
                text = {{text = ('%-12s'):format(t(nome_reino(id))), pen = COLOR_WHITE},
                        {text = ('%-15s'):format(t(est)), pen = cor},
                        {text = ('rep %3d  '):format((pub.reputacao or {})[id] or diplo.REPUTACAO_INICIAL), pen = COLOR_GREY},
                        {text = t(quem), pen = COLOR_GREY}},
                id = id, dias = dias,
            }
        end
    end
    local lista = self.subviews.reinos
    local i = lista:getSelected()
    lista:setChoices(choices)
    if i and i <= #choices then lista:setSelected(i) end
    self:atualizar_detalhe()

    -- propostas
    local ps = {}
    for _, p in ipairs(pub.propostas or {}) do
        if p.de == eu or p.para == eu then
            local entrada = p.para == eu
            local desc = entrada and (nome_reino(p.de) .. ' propõe ' .. NOMES_PROPOSTA[p.tipo])
                or ('Você propôs ' .. NOMES_PROPOSTA[p.tipo] .. ' a ' .. nome_reino(p.para))
            if p.tipo == 'troca' then
                local of, pe = {}, {}
                for _, l in ipairs(p.oferta or {}) do of[#of + 1] = l.quantidade .. ' ' .. l.nome end
                for _, l in ipairs(p.pedido or {}) do pe[#pe + 1] = l.quantidade .. ' ' .. l.nome end
                desc = desc .. ': ' .. table.concat(of, ', ') .. '  por  ' .. table.concat(pe, ', ')
            end
            ps[#ps + 1] = {text = {{text = t(entrada and '<< ' or '>> '), pen = entrada and COLOR_LIGHTCYAN or COLOR_GREY},
                                   {text = t(desc):sub(1, 88), pen = COLOR_WHITE}},
                           proposta = p, entrada = entrada}
        end
    end
    self.subviews.propostas:setChoices(ps)

    -- caravanas
    local cv = {}
    for _, c in ipairs(pub.caravanas or {}) do
        if c.de == eu or c.para == eu then
            local d = dias_ate(c.chegada_tick)
            local quando = c.para == eu and (d and ('chega em ~' .. d .. ' dias') or 'a caminho')
                or ('de ' .. num(math.ceil(c.dias or 0)) .. ' dias de marcha')
            cv[#cv + 1] = {text = t(('%s -> %s: %d itens (%s$), %s'):format(nome_reino(c.de), nome_reino(c.para),
                c.itens, num(c.valor or 0), quando)), pen = COLOR_WHITE}
            cv[#cv + 1] = NEWLINE
        end
    end
    if #cv == 0 then cv[1] = {text = t('Nenhuma.'), pen = COLOR_GREY} end
    self.subviews.caravanas:setText(cv)

    -- notícias (mais recentes primeiro)
    local nt = {}
    local ns = pub.noticias or {}
    for k = #ns, math.max(1, #ns - 12), -1 do
        nt[#nt + 1] = {text = t(mp().com_nomes(ns[k])), pen = COLOR_WHITE}
        nt[#nt + 1] = NEWLINE
    end
    self.subviews.noticias:setText(nt)
end

function JanelaDiplomacia:atualizar_detalhe()
    local _, c = self.subviews.reinos:getSelected()
    local r = self:relacao_atual()
    if not (c and r) then self.subviews.detalhe:setText('') return end
    local est, cor = estado_relacao(r)
    self.subviews.detalhe:setText({
        {text = t(nome_reino(c.id) .. ': '), pen = COLOR_YELLOW}, {text = t(est), pen = cor}, NEWLINE,
        {text = t('Marcha entre as capitais: ' .. (c.dias and (num(math.ceil(c.dias)) .. ' dias') or '-')),
         pen = COLOR_GREY}, NEWLINE,
        {text = t(r.estado == 'guerra' and 'Em guerra, a janela de tempo do par' or 'Caravanas não atravessam terras'),
         pen = COLOR_GREY}, NEWLINE,
        {text = t(r.estado == 'guerra' and 'cai para o tempo de marcha.' or 'de quem está em guerra com você.'),
         pen = COLOR_GREY},
    })
end

function JanelaDiplomacia:guerra()
    local alvo = self:alvo()
    if not alvo then return end
    local r = self:relacao_atual() or {}
    local custo = r.alianca and 'Romper uma aliança custa muita reputação. ' or ''
    dialogs.showYesNoPrompt(t('Declarar guerra'), t(custo .. 'Declarar guerra a ' .. nome_reino(alvo) .. '?'),
        COLOR_LIGHTRED, function() mp().declarar_guerra(alvo) end)
end

function JanelaDiplomacia:propor(tipo)
    local alvo = self:alvo()
    if alvo then mp().propor(alvo, tipo) end
end

function JanelaDiplomacia:romper(tratado)
    local alvo = self:alvo()
    if not alvo then return end
    dialogs.showYesNoPrompt(t('Romper tratado'), t('Romper o tratado de ' .. NOMES_PROPOSTA[tratado] .. ' com '
        .. nome_reino(alvo) .. '? Isso custa reputação.'), COLOR_YELLOW,
        function() mp().romper_tratado(alvo, tratado) end)
end

function JanelaDiplomacia:carga(modo)
    local alvo = self:alvo()
    if alvo then TelaCarga{destino = alvo, modo = modo}:show() end
end

function JanelaDiplomacia:abrir_proposta(c)
    if not c then return end
    local p = c.proposta
    if not c.entrada then
        dialogs.showYesNoPrompt(t('Cancelar proposta'), t('Cancelar esta proposta?'), COLOR_YELLOW,
            function() mp().cancelar_proposta(p.id) end)
        return
    end
    local opcoes = {{text = t('Aceitar'), aceitar = true}, {text = t('Recusar'), aceitar = false}}
    dialogs.showListPrompt(t('Proposta de ' .. nome_reino(p.de)), t('Proposta de ' .. NOMES_PROPOSTA[p.tipo] .. '.'),
        COLOR_WHITE, opcoes, function(_, o)
            if not o then return end
            if not o.aceitar then mp().responder_proposta(p.id, false) return end
            if p.tipo ~= 'troca' then mp().responder_proposta(p.id, true) return end
            -- troca: a carga pedida sai agora da fortaleza
            local tem = adaptador.contar_mercadorias()
            local faltas = {}
            for _, l in ipairs(p.pedido or {}) do
                if (tem[l.chave] or 0) < l.quantidade then
                    faltas[#faltas + 1] = ('%d %s (tem %d)'):format(l.quantidade, l.nome or l.chave, tem[l.chave] or 0)
                end
            end
            if #faltas > 0 then
                dialogs.showMessage(t('Troca'), t('Faltam mercadorias: ' .. table.concat(faltas, ', ')), COLOR_LIGHTRED)
                return
            end
            local itens, err = adaptador.retirar_mercadorias(p.pedido, texto.para_utf8)
            if not itens then dialogs.showMessage(t('Troca'), t(err), COLOR_LIGHTRED) return end
            if not mp().responder_proposta(p.id, true, itens) then
                dialogs.showMessage(t('Troca'), t('Sem conexão: as mercadorias voltaram.'), COLOR_LIGHTRED)
            end
        end)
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
    qerror('Carregue uma fortaleza primeiro.')
end
view = view and view:raise() or TelaDiplomacia{}:show()
