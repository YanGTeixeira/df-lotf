-- Conexão pela internet: código de convite, alcance do host e migração de host (Terra-média: Reinos, v0.16)
--@ module = true

--[====[
terra-media/conexao
===================
Host: mostra e copia o código de convite e ajuda a deixar a sala alcançável pela internet sem servidor pago —
porta aberta pelo roteador (UPnP, script do Windows), túnel gratuito (bore) ou porta aberta à mão.
Todos: se o host cair, um jogador assume a sala a partir da cópia que cada um guarda; quem estava na sala antiga
(inclusive o antigo host) entra com o código novo e continua com o mesmo reino.
]====]

local gui = require('gui')
local widgets = require('gui.widgets')
local texto = reqscript('internal/terra-media/texto')
local tema = reqscript('internal/terra-media/tema')
local idioma = reqscript('internal/terra-media/idioma')
local P = reqscript('internal/terra-media/protocolo')

local t = texto.t
local L, ler = idioma.L, idioma.ler

local function mp() return reqscript('internal/terra-media/multiplayer') end
local function est() return mp().estado() end
local function sou_host() return est().papel == 'host' end
local function em_rede() local e = est() return e.papel ~= nil and e.modo ~= 'offline' end
local function host_rede() return sou_host() and em_rede() end

local LARGURA = 92

JanelaConexao = defclass(JanelaConexao, tema.Janela)
JanelaConexao.ATTRS{frame = {w = LARGURA, h = 50}, resizable = true}

-- botões lado a lado (a largura depende do idioma)
local function fila(y, botoes, x0)
    local x = x0 or 0
    for _, b in ipairs(botoes) do
        b.frame.t, b.frame.l = y, x
        x = x + b.frame.w + 1
    end
    return botoes
end

function JanelaConexao:init()
    self.frame_title = t(L('conexao.titulo'))
    self.contador = 0
    local function aviso(msg, cor) tema.mensagem(L('conexao.titulo'), ler(msg), cor or COLOR_YELLOW) end
    local function comando(fn)
        local cmd, err = fn()
        if not cmd then return aviso(err) end
        aviso(L('conexao.comando_copiado'), COLOR_LIGHTGREEN)
    end

    local host = {
        tema.Secao{frame = {t = 0, l = 0, r = 0}, texto = L('conexao.secao_codigo')},
        widgets.Label{view_id = 'codigo', frame = {t = 1, l = 0, r = 0, h = 2}, auto_height = false, text = ''},
        widgets.Panel{frame = {t = 3, l = 0, r = 0, h = 1}, subviews = fila(0, {
            tema.Botao{key = 'CUSTOM_C', label = L('conexao.copiar_codigo'), cor = COLOR_YELLOW,
                enabled = function() return est().convite ~= nil end,
                motivo = function() return L('conexao.sem_codigo') end,
                on_activate = function()
                    if mp().copiar_convite() then aviso(L('conexao.codigo_copiado'), COLOR_LIGHTGREEN) end
                end},
        })},
        widgets.Label{view_id = 'estado', frame = {t = 4, l = 0, r = 0, h = 1}, auto_height = false, text = ''},
        -- 1. UPnP
        tema.Secao{frame = {t = 6, l = 0, r = 0}, texto = L('conexao.secao_upnp')},
        widgets.WrappedLabel{frame = {t = 7, l = 0, r = 0, h = 2}, text_pen = COLOR_GREY,
            text_to_wrap = function() return t(L('conexao.explica_upnp', {porta = (est().config or {}).porta or P.PORTA_PADRAO})) end},
        widgets.Panel{frame = {t = 9, l = 0, r = 0, h = 1}, subviews = fila(0, {
            tema.Botao{key = 'CUSTOM_U', label = L('conexao.copiar_upnp'), on_activate = function() comando(mp().preparar_upnp) end},
            tema.Botao{key = 'CUSTOM_SHIFT_U', label = L('conexao.copiar_fechar'), cor = COLOR_GREY,
                       on_activate = function() comando(mp().preparar_fechar_upnp) end},
        })},
        -- 2. túnel
        tema.Secao{frame = {t = 11, l = 0, r = 0}, texto = L('conexao.secao_tunel')},
        widgets.WrappedLabel{frame = {t = 12, l = 0, r = 0, h = 4}, text_pen = COLOR_GREY,
            text_to_wrap = t(L('conexao.explica_tunel'))},
        widgets.Panel{frame = {t = 16, l = 0, r = 0, h = 1}, subviews = fila(0, {
            tema.Botao{key = 'CUSTOM_T', label = L('conexao.copiar_tunel'), on_activate = function() comando(mp().preparar_tunel) end},
        })},
        widgets.EditField{view_id = 'tunel', frame = {t = 17, l = 0, w = 60}, key = 'CUSTOM_ALT_T',
                          label_text = t(L('conexao.campo_tunel')), text = '',
                          on_submit = function() self:usar_tunel() end},
        tema.Botao{frame = {t = 17, l = 62}, label = L('conexao.usar'), on_activate = function() self:usar_tunel() end},
        -- 3. porta à mão
        tema.Secao{frame = {t = 19, l = 0, r = 0}, texto = L('conexao.secao_manual')},
        widgets.WrappedLabel{frame = {t = 20, l = 0, r = 0, h = 2}, text_pen = COLOR_GREY,
            text_to_wrap = function()
                local e = est()
                return t(L('conexao.explica_manual', {porta = (e.config or {}).porta or P.PORTA_PADRAO,
                                                      ip = e.ip_local or L('conexao.ip_local_desconhecido')}))
            end},
        widgets.Panel{frame = {t = 22, l = 0, r = 0, h = 1}, subviews = fila(0, {
            tema.Botao{key = 'CUSTOM_I', label = L('conexao.descobrir_ip'),
                enabled = function() return not est().buscando_ip end,
                motivo = function() return L('convite.buscando_ip') end,
                on_activate = function()
                    local ok, err = mp().descobrir_ip()
                    if not ok then aviso(err) end
                end},
        })},
        widgets.EditField{view_id = 'ip', frame = {t = 23, l = 0, w = 60}, key = 'CUSTOM_ALT_I',
                          label_text = t(L('conexao.campo_ip')), text = '',
                          on_submit = function() self:usar_ip() end},
        tema.Botao{frame = {t = 23, l = 62}, label = L('conexao.usar'), on_activate = function() self:usar_ip() end},
    }

    local migracao = {
        tema.Secao{frame = {t = 0, l = 0, r = 0}, texto = L('conexao.secao_migracao')},
        widgets.Label{view_id = 'migracao', frame = {t = 1, l = 0, r = 0, h = 1}, auto_height = false, text = ''},
        widgets.WrappedLabel{frame = {t = 2, l = 0, r = 0, h = 3}, text_pen = COLOR_DARKGREY,
                             text_to_wrap = t(L('conexao.explica_migracao'))},
        widgets.Panel{frame = {t = 5, l = 0, r = 0, h = 1}, visible = function() return not sou_host() end, subviews = {
            widgets.EditField{view_id = 'porta_nova', frame = {t = 0, l = 0, w = 22}, key = 'CUSTOM_ALT_P',
                              label_text = t(L('sala.campo_porta')), text = tostring(P.PORTA_PADRAO)},
            tema.Botao{frame = {t = 0, l = 24}, key = 'CUSTOM_A', label = L('conexao.assumir'), cor = COLOR_YELLOW,
                enabled = function() return est().host_caiu end,
                motivo = function() return L(est().copia and 'conexao.host_ainda_ativo' or 'conexao.sem_copia') end,
                on_activate = function() self:assumir() end},
        }},
        widgets.EditField{view_id = 'codigo_novo', frame = {t = 7, l = 0, w = 60}, key = 'CUSTOM_ALT_N',
                          label_text = t(L('conexao.campo_codigo_novo')), text = '',
                          on_submit = function() self:seguir() end},
        tema.Botao{frame = {t = 7, l = 62}, key = 'CUSTOM_E', label = L('conexao.entrar_novo'), on_activate = function() self:seguir() end},
    }

    self:addviews{
        widgets.Panel{frame = {t = 0, l = 0, r = 0, h = 25}, visible = host_rede, subviews = host},
        widgets.WrappedLabel{frame = {t = 0, l = 0, r = 0, h = 4}, text_pen = COLOR_GREY,
            visible = function() return not host_rede() end,
            text_to_wrap = function()
                if not em_rede() then return t(L('conexao.so_em_rede')) end
                return t(L('conexao.explica_cliente'))
            end},
        widgets.Panel{frame = {t = 26, l = 0, r = 0, h = 9}, visible = em_rede, subviews = migracao},
        tema.Botao{frame = {b = 0, l = 0}, key = 'LEAVESCREEN', label = L('geral.fechar'),
                   on_activate = function() self.parent_view:dismiss() end},
    }
    self:atualizar()
end

function JanelaConexao:usar_tunel()
    local ok, err = mp().usar_tunel(texto.para_utf8(self.subviews.tunel.text or ''))
    if not ok then tema.mensagem(L('conexao.titulo'), ler(err), COLOR_YELLOW) end
end

function JanelaConexao:usar_ip()
    local ip = (self.subviews.ip.text or ''):gsub('%s', '')
    local ok, err = mp().definir_alcance('manual', ip, (est().config or {}).porta)
    if not ok then tema.mensagem(L('conexao.titulo'), ler(err), COLOR_YELLOW) end
end

function JanelaConexao:assumir()
    local e = est()
    local quem = e.sucessor and e.sucessor.nome or '?'
    tema.confirmar(L('conexao.assumir'), L('conexao.assumir_confirmar', {quem = quem}), L('conexao.assumir'),
        function()
            local ok, err = mp().assumir_sala(tonumber(self.subviews.porta_nova.text) or P.PORTA_PADRAO)
            if not ok then tema.mensagem(L('conexao.titulo'), ler(err), COLOR_YELLOW) end
        end, COLOR_YELLOW)
end

function JanelaConexao:seguir()
    local entrada = texto.para_utf8(self.subviews.codigo_novo.text or '')
    local function ir()
        local ok, err = mp().seguir_para(entrada)
        if not ok then tema.mensagem(L('conexao.titulo'), ler(err), COLOR_YELLOW) end
    end
    if sou_host() then
        tema.confirmar(L('conexao.entrar_novo'), L('conexao.seguir_host_confirmar'), L('conexao.entrar_novo'), ir, COLOR_YELLOW)
    else
        ir()
    end
end

function JanelaConexao:atualizar()
    local e = est()
    if not e.papel then return end
    if host_rede() then
        local c = e.convite
        local cod = {}
        if c then
            cod[#cod + 1] = {text = t(c.texto), pen = COLOR_YELLOW}
            cod[#cod + 1] = {text = t('   ' .. L('conexao.modo.' .. tostring(c.modo))), pen = COLOR_GREY}
            cod[#cod + 1] = NEWLINE
            cod[#cod + 1] = {text = t(L(c.privado and 'conexao.aviso_privado' or 'conexao.mande_codigo')),
                             pen = c.privado and COLOR_YELLOW or COLOR_GREY}
        else
            cod[#cod + 1] = {text = t(L('conexao.sem_codigo')), pen = COLOR_GREY}
        end
        self.subviews.codigo:setText(cod)
        local st = e.estado_alcance
        self.subviews.estado:setText(st and {{text = t(ler(st)), pen = COLOR_LIGHTCYAN}} or '')
        if e.ip_publico and (self.subviews.ip.text or '') == '' then self.subviews.ip:setText(e.ip_publico) end
    end
    local mg = {}
    if e.papel == 'host' then
        if e.sala_migrada then
            mg[#mg + 1] = {text = t(L('conexao.sala_assumida_outro')), pen = COLOR_LIGHTRED}
        else
            local s
            for _, j in ipairs(e.sala and e.sala.jogadores or {}) do
                if not s and not j.host and j.reino then s = j end
            end
            mg[#mg + 1] = {text = t(L('conexao.migracao_host', {quem = s and s.nome or '?'})), pen = COLOR_GREY}
        end
    elseif e.host_caiu then
        mg[#mg + 1] = {text = t(L('conexao.host_caiu', {quem = e.sucessor and e.sucessor.nome or '?'})), pen = COLOR_YELLOW}
    elseif e.conectado then
        mg[#mg + 1] = {text = t(L(e.copia and 'conexao.host_ok_copia' or 'conexao.host_ok')), pen = COLOR_LIGHTGREEN}
    else
        mg[#mg + 1] = {text = t(L(e.copia and 'conexao.host_sumiu' or 'conexao.sem_copia')), pen = COLOR_YELLOW}
    end
    self.subviews.migracao:setText(mg)
end

function JanelaConexao:onRenderBody(dc)
    self.contador = self.contador + 1
    if self.contador % 15 == 0 then self:atualizar() end
    JanelaConexao.super.onRenderBody(self, dc)
end

TelaConexao = defclass(TelaConexao, gui.ZScreen)
TelaConexao.ATTRS{focus_path = 'terra-media/conexao'}

function TelaConexao:init() self:addviews{JanelaConexao{}} end
function TelaConexao:onDismiss() view = nil end

if dfhack_flags.module then return end

pcall(function() mp().carregar() end)
view = view and view:raise() or TelaConexao{}:show()
