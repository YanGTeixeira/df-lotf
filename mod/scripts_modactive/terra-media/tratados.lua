-- Tratados de guerra (Terra-média: Reinos) — v0.9
--@ module = true

--[====[
terra-media/tratados
====================
Ultimatos (DIP-05), tributo, vassalagem e cessão de território (DIP-06) e chamado de aliados à guerra (DIP-07)
com um reino. Aberto pela tela de diplomacia; só funciona numa partida em andamento.
]====]

local gui = require('gui')
local widgets = require('gui.widgets')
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
local function nome_regiao(id)
    local r = id and mapa.regiao(id)
    return r and r.nome or tostring(id)
end

local function proximo(lista, atual)
    if #lista == 0 then return nil end
    for i, v in ipairs(lista) do if v == atual then return lista[i % #lista + 1] end end
    return lista[1]
end

QUANTIDADES = {5, 10, 20, 50, 100}

-- opções de tratado: tipo da proposta, quem paga (tributo), de quem é a região e quando faz sentido
-- (r = relação com o alvo, vista pela diplomacia pública)
local function em_paz(r) return r.estado ~= 'guerra' end
local function em_guerra(r) return r.estado == 'guerra' end
OPCOES = {
    {id = 'ultimato_regiao', tipo = 'ultimato', regiao_de = 'eles',
     ok = function(r) return em_paz(r) and not r.alianca and not r.vassalo end},
    {id = 'ultimato_tributo', tipo = 'ultimato', paga = 'eles', meses = true,
     ok = function(r) return em_paz(r) and not r.alianca and not r.vassalo end},
    {id = 'tributo_exigir', tipo = 'tributo', paga = 'eles', meses = true, ok = em_guerra},
    {id = 'tributo_oferecer', tipo = 'tributo', paga = 'eu', meses = true, ok = function() return true end},
    {id = 'cessao_exigir', tipo = 'cessao', regiao_de = 'eles', ok = em_guerra},
    {id = 'cessao_oferecer', tipo = 'cessao', regiao_de = 'eu', ok = function() return true end},
    {id = 'vassalagem_exigir', tipo = 'vassalagem', paga = 'eles', ok = function(r) return em_guerra(r) and not r.vassalo end},
    {id = 'vassalagem_oferecer', tipo = 'vassalagem', paga = 'eu', ok = function(r) return not r.vassalo end},
    {id = 'chamado', tipo = 'chamado', ok = function(r) return r.alianca == true end},
}
local POR_ID = {}
for _, o in ipairs(OPCOES) do POR_ID[o.id] = o end

-------------------------------------------------------------------------------
-- Janela
-------------------------------------------------------------------------------

local LARGURA = 76

JanelaTratados = defclass(JanelaTratados, tema.Janela)
JanelaTratados.ATTRS{frame = {w = LARGURA, h = 30}, resizable = true, alvo = DEFAULT_NIL}

function JanelaTratados:init()
    self.frame_title = t(L('tratado.titulo', {reino = nome_reino(self.alvo)}))
    self.meses, self.qtd = 6, 10
    mp().pedir_mercado(self.alvo)
    local function linha(y, key, rotulo, fn_valor, ao_trocar, visivel)
        return tema.Botao{frame = {t = y, l = 0, w = LARGURA - 4}, key = key, visible = visivel,
                          label = function() return L(rotulo, {valor = fn_valor()}) end,
                          on_activate = function() ao_trocar() self:atualizar() self:updateLayout() end}
    end
    local function op() return POR_ID[self.opcao] or {} end
    self:addviews{
        tema.Brasao{frame = {t = 0, l = 0}, reino = function() return self.alvo end},
        widgets.Label{view_id = 'cabecalho', frame = {t = 0, l = 8, r = 0, h = 4}, text = '', auto_height = false},
        tema.Secao{frame = {t = 5, l = 0, r = 0}, texto = L('tratado.termos')},
        linha(6, 'CUSTOM_T', 'tratado.campo_tipo', function() return L('tratado.opcao.' .. tostring(self.opcao)) end,
              function() self.opcao = proximo(self:opcoes(), self.opcao) self:ajustar() end),
        linha(7, 'CUSTOM_R', 'tratado.campo_regiao', function() return nome_regiao(self.regiao) end,
              function() self.regiao = proximo(self:regioes(), self.regiao) end,
              function() return op().regiao_de ~= nil end),
        linha(7, 'CUSTOM_I', 'tratado.campo_inimigo', function() return nome_reino(self.inimigo) end,
              function() self.inimigo = proximo(self:inimigos(), self.inimigo) end,
              function() return op().tipo == 'chamado' end),
        linha(7, 'CUSTOM_C', 'tratado.campo_recurso', function() return self:nome_recurso() end,
              function() self.recurso = proximo(self:chaves(), self.recurso) end,
              function() return op().paga ~= nil end),
        linha(8, 'CUSTOM_Q', 'tratado.campo_quantidade', function() return self.qtd end,
              function() self.qtd = proximo(QUANTIDADES, self.qtd) end,
              function() return op().paga ~= nil end),
        linha(9, 'CUSTOM_M', 'tratado.campo_meses', function() return self.meses end,
              function() self.meses = proximo(diplo.MESES_ACORDO, self.meses) end,
              function() return op().meses == true end),
        tema.Secao{frame = {t = 11, l = 0, r = 0}, texto = L('tratado.o_que_acontece')},
        widgets.WrappedLabel{view_id = 'explica', frame = {t = 12, l = 0, r = 0, h = 9}, auto_height = false,
                             text_to_wrap = function() return t(self:explicacao()) end},
        widgets.Label{view_id = 'bloqueio', frame = {b = 2, l = 0, r = 0, h = 1}, text = '', auto_height = false},
        tema.Botao{frame = {b = 0, l = 0}, key = 'CUSTOM_CTRL_E', label = L('tratado.propor'), cor = COLOR_YELLOW,
                   enabled = function() return self:motivo_bloqueio() == nil end,
                   motivo = function() return self:motivo_bloqueio() end,
                   on_activate = function() self:propor() end},
        tema.Botao{frame = {b = 0, l = 30}, key = 'LEAVESCREEN', label = L('geral.fechar'),
                   on_activate = function() self.parent_view:dismiss() end},
    }
    self.opcao = self:opcoes()[1]
    self:ajustar()
    self:atualizar()
end

function JanelaTratados:estado()
    local e = mp().estado()
    return e, e.sala and e.sala.diplomacia, e.eu and e.eu.reino
end

function JanelaTratados:relacao()
    local _, pub, eu = self:estado()
    return (pub and eu) and diplo.relacao_publica(pub, eu, self.alvo) or {estado = 'paz'}
end

function JanelaTratados:opcoes()
    local r = self:relacao()
    local l = {}
    for _, o in ipairs(OPCOES) do
        if o.ok(r) and (o.id ~= 'chamado' or #self:inimigos() > 0) then l[#l + 1] = o.id end
    end
    return l
end

-- reinos em guerra comigo contra quem o aliado ainda não luta
function JanelaTratados:inimigos()
    local e, pub, eu = self:estado()
    local l = {}
    if not (pub and eu) then return l end
    for _, r in ipairs((e.sala.regras and e.sala.regras.reinos) or reinos.ORDEM) do
        if r ~= eu and r ~= self.alvo and diplo.relacao_publica(pub, eu, r).estado == 'guerra'
                and diplo.relacao_publica(pub, self.alvo, r).estado ~= 'guerra' then
            l[#l + 1] = r
        end
    end
    return l
end

-- regiões que podem ser cedidas (do reino que cede, sem a capital)
function JanelaTratados:regioes()
    local o = POR_ID[self.opcao] or {}
    local e, _, eu = self:estado()
    local dono = o.regiao_de == 'eu' and eu or self.alvo
    local l = {}
    for regiao, d in pairs((e.sala or {}).territorios or {}) do
        if d == dono and regiao ~= mapa.capital(dono) then l[#l + 1] = regiao end
    end
    table.sort(l)
    return l
end

-- mercadorias de quem paga: as minhas (fortaleza) ou as do outro reino (mercado informado pela sala)
function JanelaTratados:mercadorias()
    local o = POR_ID[self.opcao] or {}
    if o.paga == 'eu' then
        self.meus = self.meus or adaptador.listar_mercadorias()
        return self.meus, true
    end
    return mp().mercado_de(self.alvo) or {}, false
end

function JanelaTratados:chaves()
    local l = {}
    for _, g in ipairs((self:mercadorias())) do l[#l + 1] = g.chave end
    return l
end

function JanelaTratados:grupo()
    local lista = self:mercadorias()
    for _, g in ipairs(lista) do if g.chave == self.recurso then return g end end
end

function JanelaTratados:nome_recurso()
    local g = self:grupo()
    if not g then return L('tratado.sem_recurso') end
    local _, meu = self:mercadorias()
    return (meu and texto.para_utf8(g.nome) or ler(g.nome)) .. ' (' .. num(g.quantidade) .. ')'
end

-- ao trocar de opção: escolhas que não servem mais voltam ao primeiro valor válido
function JanelaTratados:ajustar()
    local function valido(lista, v) for _, x in ipairs(lista) do if x == v then return v end end return lista[1] end
    self.regiao = valido(self:regioes(), self.regiao)
    self.inimigo = valido(self:inimigos(), self.inimigo)
    self.recurso = valido(self:chaves(), self.recurso)
end

function JanelaTratados:linhas()
    local g = self:grupo()
    if not g then return nil end
    local _, meu = self:mercadorias()
    return {{chave = g.chave, nome = meu and texto.para_utf8(g.nome) or g.nome, quantidade = self.qtd,
             valor_unit = (g.valor or 0) / math.max(1, g.quantidade or 1)}}
end

function JanelaTratados:dados()
    local o = POR_ID[self.opcao]
    if not o then return nil end
    local _, _, eu = self:estado()
    local d = {}
    if o.tipo == 'ultimato' then
        d.exige = o.regiao_de and 'regiao' or 'tributo'
    end
    if o.regiao_de then d.regiao = self.regiao end
    if o.tipo == 'cessao' then d.cedente = o.regiao_de == 'eu' and eu or self.alvo end
    if o.paga then d.linhas = self:linhas() end
    if o.meses then d.meses = self.meses end
    if o.tipo == 'tributo' then d.paga = o.paga == 'eu' and eu or self.alvo end
    if o.tipo == 'vassalagem' then d.vassalo = o.paga == 'eu' and eu or self.alvo end
    if o.tipo == 'chamado' then d.inimigo = self.inimigo end
    return o.tipo, d
end

function JanelaTratados:motivo_bloqueio()
    local e, pub, eu = self:estado()
    if not (pub and eu) then return L('diplo.sem_partida_motivo') end
    if not e.conectado then return L('erro.sem_conexao') end
    local o = POR_ID[self.opcao]
    if not o then return L('tratado.nada_possivel') end
    if o.regiao_de and not self.regiao then return L('tratado.sem_regiao') end
    if o.tipo == 'chamado' and not self.inimigo then return L('tratado.sem_inimigo') end
    if o.paga and not self:grupo() then
        return L(o.paga == 'eu' and 'tratado.sem_mercadoria' or 'tratado.aguardando_mercado')
    end
end

function JanelaTratados:atualizar()
    local _, pub, eu = self:estado()
    local r = self:relacao()
    local rep = pub and diplo.reputacao(pub, self.alvo) or diplo.REPUTACAO_INICIAL
    local est = r.estado == 'guerra' and L('relacao.guerra') or
        (r.vassalo and L('tratado.estado_vassalo', {reino = nome_reino(r.vassalo)})) or
        (r.alianca and L('relacao.alianca')) or (r.passagem and L('relacao.passagem')) or L('relacao.paz')
    self.subviews.cabecalho:setText(tema.tokens({
        {nome_reino(self.alvo), tema.cor_reino(self.alvo)}, NEWLINE,
        {est, r.estado == 'guerra' and COLOR_LIGHTRED or COLOR_GREY}, NEWLINE,
        {L('tratado.reputacao_deles', {n = rep}), COLOR_GREY}}))
    local b = self:motivo_bloqueio()
    self.subviews.bloqueio:setText(b and {{text = t(b), pen = COLOR_YELLOW}} or '')
end

function JanelaTratados:explicacao()
    local o = POR_ID[self.opcao]
    if not o then return '' end
    local linhas = self:linhas()
    return L('tratado.explica.' .. o.id, {
        reino = nome_reino(self.alvo), regiao = nome_regiao(self.regiao), inimigo = nome_reino(self.inimigo),
        n = self.meses, carga = linhas and (linhas[1].quantidade .. ' ' .. ler(linhas[1].nome)) or '?',
        prazo = diplo.PRAZO_ULTIMATO, custo = -diplo.REP.recusar_chamado})
end

function JanelaTratados:propor()
    local tipo, d = self:dados()
    if not tipo then return end
    tema.confirmar(L('tratado.propor'), L('tratado.confirmar', {tipo = L('proposta.' .. tipo), reino = nome_reino(self.alvo)}),
        L('tratado.propor'), function()
            if mp().propor(self.alvo, tipo, nil, nil, d) then
                self.parent_view:dismiss()
            else
                tema.mensagem(L('tratado.propor'), L('diplo.sem_conexao_sala'), COLOR_RED)
            end
        end, COLOR_YELLOW)
end

function JanelaTratados:onRenderBody(dc)
    -- o mercado do outro reino chega depois de aberta a janela
    self.contador = (self.contador or 0) + 1
    if self.contador % 30 == 0 then
        self:ajustar()
        self:atualizar()
        self:updateLayout()      -- o texto da explicação muda com as escolhas
    end
end

-------------------------------------------------------------------------------
-- Tela
-------------------------------------------------------------------------------

TelaTratados = defclass(TelaTratados, gui.ZScreen)
TelaTratados.ATTRS{focus_path = 'terra-media/tratados', alvo = DEFAULT_NIL}
function TelaTratados:init() self:addviews{JanelaTratados{alvo = self.alvo}} end
function TelaTratados:onDismiss() view = nil end

if dfhack_flags.module then return end

local alvo = ({...})[1]
if not alvo or not reinos.obter(alvo) then
    qerror(t(L('tratado.uso')))
end
view = view and view:raise() or TelaTratados{alvo = alvo}:show()
