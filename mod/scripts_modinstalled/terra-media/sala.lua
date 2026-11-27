-- Sala multiplayer (Terra-média: Reinos)
--@ module = true

--[====[
terra-media/sala
================
Abre a tela da sala multiplayer: criar sala (host), entrar em uma sala, escolher o mundo compartilhado
(host) e baixá-lo (demais jogadores), escolher reino, marcar pronto, iniciar a partida e conversar.
Funciona na tela de título e dentro da fortaleza.
]====]

local gui = require('gui')
local widgets = require('gui.widgets')
local overlay = require('plugins.overlay')
local texto = reqscript('internal/terra-media/texto')
local reinos = reqscript('internal/terra-media/reinos')
local P = reqscript('internal/terra-media/protocolo')

local t = texto.t

local function mp() return reqscript('internal/terra-media/multiplayer') end

local MOTIVOS = {
    lobby = 'Lobby: o mundo fica pausado até a partida começar.',
    aguardando_jogadores = 'Jogadores insuficientes conectados: jogo pausado.',
    sincronizando = 'Sincronizando relógios...',
    aguardando_embarque = 'Aguardando todos entrarem em suas fortalezas.',
    adiantado = 'Você está à frente de outro reino além da janela permitida: aguarde.',
    desconectado = 'Sem conexão com a sala: jogo pausado.',
}

local function nome_reino(id)
    local r = id and reinos.obter(id)
    return r and r.nome or '-'
end

local function mb(bytes) return ('%.1f MB'):format((bytes or 0) / 1048576) end

local function estado_mundo_txt(j, tem_mundo)
    if not tem_mundo then return '-', COLOR_GREY end
    if j.mundo_estado == 'ok' then return 'ok', COLOR_LIGHTGREEN end
    if j.mundo_estado == 'baixando' then return tostring(j.mundo_progresso or 0) .. '%', COLOR_YELLOW end
    if j.mundo_estado == 'erro' then return 'erro', COLOR_LIGHTRED end
    return 'falta', COLOR_LIGHTRED
end

local function dia_de(tick)
    if not tick then return '-' end
    local ano = tick // 403200
    local dia = (tick % 403200) // 1200 + 1
    return ('ano %d, dia %d'):format(ano, dia)
end

-------------------------------------------------------------------------------
-- Janela
-------------------------------------------------------------------------------

JanelaSala = defclass(JanelaSala, widgets.Window)
JanelaSala.ATTRS{
    frame_title = 'Terra-media: Sala',
    frame = {w = 76, h = 44},
    frame_inset = 1,
    resizable = true,
}

function JanelaSala:init()
    self.frame_title = t('Terra-média: Sala multiplayer')
    local escolhas = {}
    for _, id in ipairs(reinos.ORDEM) do
        escolhas[#escolhas + 1] = {text = t(reinos.REINOS[id].nome), id = id}
    end
    self.contador = 0

    self:addviews{
        -- sem sala -------------------------------------------------------------
        widgets.Panel{
            view_id = 'fora',
            visible = function() return not mp().estado().papel end,
            subviews = {
                widgets.Label{frame = {t = 0, l = 0}, text = {{text = t('Seu nome'), pen = COLOR_YELLOW}}},
                widgets.EditField{view_id = 'nome', frame = {t = 1, l = 0, w = 40}, key = 'CUSTOM_ALT_N',
                                  label_text = 'Nome: ', text = ''},
                widgets.Label{frame = {t = 3, l = 0}, text = {{text = t('Criar uma sala (você é o host)'),
                                                                 pen = COLOR_YELLOW}}},
                widgets.EditField{view_id = 'porta_host', frame = {t = 4, l = 0, w = 30}, key = 'CUSTOM_ALT_P',
                                  label_text = 'Porta: ', text = tostring(P.PORTA_PADRAO)},
                widgets.HotkeyLabel{frame = {t = 5, l = 0}, key = 'CUSTOM_C', label = t('Criar sala'),
                                    on_activate = function() self:criar() end},
                widgets.Label{frame = {t = 7, l = 0}, text = {{text = t('Entrar em uma sala'), pen = COLOR_YELLOW}}},
                widgets.EditField{view_id = 'endereco', frame = {t = 8, l = 0, w = 50}, key = 'CUSTOM_ALT_E',
                                  label_text = t('Endereço (IP): '), text = ''},
                widgets.EditField{view_id = 'porta_cliente', frame = {t = 9, l = 0, w = 30}, key = 'CUSTOM_ALT_O',
                                  label_text = 'Porta: ', text = tostring(P.PORTA_PADRAO)},
                widgets.HotkeyLabel{frame = {t = 10, l = 0}, key = 'CUSTOM_E', label = t('Entrar'),
                                    on_activate = function() self:entrar() end},
                widgets.WrappedLabel{
                    frame = {t = 12, l = 0},
                    text_to_wrap = t('Todos os jogadores precisam usar o mesmo mundo e a mesma versão do mod. '
                        .. 'O host precisa liberar a porta no firewall do Windows (e no roteador, para jogar '
                        .. 'pela internet).'),
                    text_pen = COLOR_GREY,
                },
                widgets.Label{view_id = 'erro_fora', frame = {t = 16, l = 0}, text = ''},
            },
        },
        -- dentro de uma sala ---------------------------------------------------
        widgets.Panel{
            view_id = 'dentro',
            visible = function() return mp().estado().papel ~= nil end,
            subviews = {
                widgets.Label{view_id = 'cabecalho', frame = {t = 0, l = 0}, text = ''},
                widgets.Label{view_id = 'jogadores', frame = {t = 5, l = 0, h = 7}, text = '', auto_height = false},
                widgets.Label{view_id = 'mundo', frame = {t = 12, l = 0, r = 0, h = 2}, text = '', auto_height = false},
                widgets.Panel{
                    view_id = 'escolha',
                    frame = {t = 15, l = 0, w = 30, h = 7},
                    visible = function()
                        local e = mp().estado()
                        return e.sala and e.sala.fase == 'lobby'
                    end,
                    subviews = {
                        widgets.Label{frame = {t = 0, l = 0}, text = {{text = t('Escolha seu reino:'),
                                                                         pen = COLOR_YELLOW}}},
                        widgets.List{view_id = 'reinos', frame = {t = 1, l = 0, h = 4}, choices = escolhas,
                                     on_submit = function(_, c) mp().escolher_reino(c.id) end},
                        widgets.HotkeyLabel{frame = {t = 5, l = 0}, key = 'SELECT', label = t('Escolher'),
                            on_activate = function()
                                local _, c = self.subviews.reinos:getSelected()
                                if c then mp().escolher_reino(c.id) end
                            end},
                    },
                },
                widgets.Panel{
                    frame = {t = 15, l = 32, h = 7},
                    subviews = {
                        widgets.HotkeyLabel{view_id = 'bt_pronto', frame = {t = 0, l = 0}, key = 'CUSTOM_P',
                            label = function()
                                local eu = mp().estado().eu
                                return t((eu and eu.pronto) and 'Cancelar pronto' or 'Estou pronto')
                            end,
                            visible = function()
                                local e = mp().estado(); return e.sala and e.sala.fase == 'lobby'
                            end,
                            on_activate = function()
                                local eu = mp().estado().eu
                                mp().marcar_pronto(not (eu and eu.pronto))
                            end},
                        widgets.HotkeyLabel{frame = {t = 1, l = 0}, key = 'CUSTOM_I', label = t('Iniciar partida'),
                            visible = function()
                                local e = mp().estado()
                                return e.papel == 'host' and e.sala and e.sala.fase == 'lobby'
                            end,
                            on_activate = function() mp().iniciar_partida() end},
                        widgets.HotkeyLabel{frame = {t = 3, l = 0}, key = 'CUSTOM_M', label = t('Escolher mundo'),
                            visible = function()
                                local e = mp().estado()
                                return e.papel == 'host' and e.sala and e.sala.fase == 'lobby'
                            end,
                            on_activate = function() self:escolher_mundo() end},
                        widgets.HotkeyLabel{frame = {t = 2, l = 0}, key = 'CUSTOM_R', label = t('Reconectar'),
                            visible = function() return not mp().estado().conectado end,
                            on_activate = function() mp().reconectar_agora() end},
                        widgets.HotkeyLabel{frame = {t = 5, l = 0}, key = 'CUSTOM_SHIFT_X', label = t('Sair da sala'),
                            on_activate = function() self:confirmar_saida() end},
                    },
                },
                widgets.Label{frame = {t = 23, l = 0}, text = {{text = t('Mensagens'), pen = COLOR_YELLOW}}},
                widgets.Label{view_id = 'log', frame = {t = 24, l = 0, b = 2}, text = '', auto_height = false},
                widgets.EditField{view_id = 'conversa', frame = {b = 0, l = 0}, key = 'CUSTOM_ALT_M',
                                  label_text = 'Mensagem: ', text = '',
                                  on_submit = function(txt) self:conversar(txt) end},
            },
        },
    }
    self:atualizar()
end

function JanelaSala:mostrar_erro(msg)
    self.subviews.erro_fora:setText({{text = t(msg), pen = COLOR_LIGHTRED}})
end

local function ler_nome(self)
    return texto.para_utf8(self.subviews.nome.text or '')
end

function JanelaSala:criar()
    local porta = tonumber(self.subviews.porta_host.text)
    if not porta then return self:mostrar_erro('Porta inválida.') end
    local ok, err = mp().criar_sala(porta, ler_nome(self))
    if not ok then self:mostrar_erro(err) end
end

function JanelaSala:entrar()
    local porta = tonumber(self.subviews.porta_cliente.text)
    local endereco = (self.subviews.endereco.text or ''):gsub('%s', '')
    if not porta then return self:mostrar_erro('Porta inválida.') end
    if #endereco == 0 then return self:mostrar_erro('Informe o endereço do host.') end
    local ok, err = mp().entrar(endereco, porta, ler_nome(self))
    if not ok then self:mostrar_erro(err) end
end

function JanelaSala:escolher_mundo()
    local dialogs = require('gui.dialogs')
    local pastas = mp().mundos_locais()
    if #pastas == 0 then
        dialogs.showMessage(t('Escolher mundo'), t('Nenhum mundo recém-gerado encontrado na pasta save.\n'
            .. 'Crie um mundo novo (com o mod Terra-média ativo) e volte aqui.'), COLOR_YELLOW)
        return
    end
    local escolhas = {}
    for _, p in ipairs(pastas) do escolhas[#escolhas + 1] = {text = t('save/' .. p), pasta = p} end
    dialogs.showListPrompt(t('Mundo da sala'),
        t('Escolha o mundo que todos vão usar.\nSó aparecem mundos recém-gerados (sem fortaleza).'),
        COLOR_WHITE, escolhas, function(_, c) if c then mp().definir_mundo(c.pasta) end end)
end

function JanelaSala:conversar(txt)
    if txt and #txt > 0 then mp().conversar(texto.para_utf8(txt)) end
    self.subviews.conversa:setText('')
end

function JanelaSala:confirmar_saida()
    local dialogs = require('gui.dialogs')
    dialogs.showYesNoPrompt(t('Sair da sala'),
        t('Sair da sala? Na partida em andamento a IA assume o seu reino até você voltar.'),
        COLOR_YELLOW, function() mp().sair() end)
end

function JanelaSala:atualizar()
    local e = mp().estado()
    if not e.papel then return end
    local cab = {}
    local fase = e.sala and e.sala.fase or '?'
    cab[#cab + 1] = {text = t(e.papel == 'host' and 'Host da sala' or 'Jogador'), pen = COLOR_LIGHTCYAN}
    cab[#cab + 1] = {text = t(e.papel == 'host' and (' — porta ' .. tostring(e.config.porta))
                                              or (' — ' .. tostring(e.config.endereco) .. ':' .. tostring(e.config.porta))),
                     pen = COLOR_GREY}
    cab[#cab + 1] = '   '
    cab[#cab + 1] = e.conectado and {text = t('conectado'), pen = COLOR_LIGHTGREEN}
                                 or {text = t('desconectado'), pen = COLOR_LIGHTRED}
    cab[#cab + 1] = NEWLINE
    cab[#cab + 1] = {text = t('Fase: ' .. (fase == 'lobby' and 'lobby (preparação)' or fase == 'jogo' and 'partida em andamento' or fase)),
                     pen = COLOR_WHITE}
    cab[#cab + 1] = NEWLINE
    local s = e.sincronia
    if s and s.bloqueado then
        cab[#cab + 1] = {text = t(MOTIVOS[s.motivo] or s.motivo), pen = COLOR_YELLOW}
    elseif s then
        cab[#cab + 1] = {text = t('Tempo liberado até ' .. dia_de(s.limite_tick) .. '.'), pen = COLOR_LIGHTGREEN}
    end
    if fase == 'jogo' and not dfhack.isMapLoaded() then
        local pasta = e.mundo_local or (e.sala.mundo and e.sala.mundo.pasta)
        cab[#cab + 1] = NEWLINE
        cab[#cab + 1] = {text = t('Partida iniciada! Feche esta tela, use "Iniciar jogo em mundo existente"'
            .. (pasta and (' (save/' .. pasta .. ')') or '') .. ' e embarque. A sala segue conectada.'),
            pen = COLOR_LIGHTCYAN}
    end
    if e.papel == 'host' and fase == 'lobby' and e.motivo_nao_iniciar then
        cab[#cab + 1] = NEWLINE
        cab[#cab + 1] = {text = t('Para iniciar: ' .. e.motivo_nao_iniciar), pen = COLOR_GREY}
    end
    if e.erro then
        cab[#cab + 1] = NEWLINE
        cab[#cab + 1] = {text = t(e.erro), pen = COLOR_LIGHTRED}
    end
    self.subviews.cabecalho:setText(cab)

    local js = {}
    local tem_mundo = e.sala and e.sala.mundo ~= nil
    js[#js + 1] = {text = t(('%-20s %-12s %-10s %-6s %s'):format('Jogador', 'Reino', 'Estado', 'Mundo', 'Data')),
                   pen = COLOR_YELLOW}
    js[#js + 1] = NEWLINE
    for _, j in ipairs(e.sala and e.sala.jogadores or {}) do
        local estado_txt, cor
        if not j.conectado then estado_txt, cor = (j.ia and 'IA' or 'offline'), COLOR_LIGHTRED
        elseif fase == 'lobby' then estado_txt, cor = (j.pronto and 'pronto' or 'escolhendo'), (j.pronto and COLOR_LIGHTGREEN or COLOR_WHITE)
        else estado_txt, cor = 'jogando', COLOR_LIGHTGREEN end
        local nome = j.nome .. (j.host and ' (host)' or '') .. (j.id == e.meu_id and ' *' or '')
        js[#js + 1] = {text = t(('%-20s %-12s '):format(nome:sub(1, 20), nome_reino(j.reino))), pen = COLOR_WHITE}
        js[#js + 1] = {text = t(('%-10s '):format(estado_txt)), pen = cor}
        local mt, mc = estado_mundo_txt(j, tem_mundo)
        js[#js + 1] = {text = t(('%-6s '):format(mt)), pen = mc}
        js[#js + 1] = {text = t(dia_de(j.tick)), pen = COLOR_GREY}
        js[#js + 1] = NEWLINE
    end
    for _, r in ipairs(e.sala and e.sala.reinos_ia or {}) do
        js[#js + 1] = {text = t(('%-20s %-12s %s'):format('(IA)', nome_reino(r), 'IA')), pen = COLOR_GREY}
        js[#js + 1] = NEWLINE
    end
    self.subviews.jogadores:setText(js)

    local mu = {}
    local m = e.sala and e.sala.mundo
    if not m then
        mu[#mu + 1] = {text = t(e.papel == 'host' and 'Mundo da sala: nenhum. Use "Escolher mundo" para compartilhar um.'
            or 'Mundo da sala: o host ainda não escolheu.'), pen = COLOR_GREY}
    else
        mu[#mu + 1] = {text = t('Mundo da sala: '), pen = COLOR_GREY}
        mu[#mu + 1] = {text = t(m.pasta .. ' (' .. mb(m.total) .. ')'), pen = COLOR_WHITE}
        mu[#mu + 1] = NEWLINE
        if e.download then
            mu[#mu + 1] = {text = t(('Baixando para save/%s: %d%%'):format(e.download.pasta,
                math.floor(e.download.progresso * 100))), pen = COLOR_YELLOW}
        elseif e.mundo_local then
            mu[#mu + 1] = {text = t('Você tem este mundo em save/' .. e.mundo_local .. '.'), pen = COLOR_LIGHTGREEN}
        end
    end
    self.subviews.mundo:setText(mu)

    local lg = {}
    local inicio = math.max(1, #e.log - 12)
    for i = inicio, #e.log do
        lg[#lg + 1] = {text = t(e.log[i].texto), pen = e.log[i].cor}
        lg[#lg + 1] = NEWLINE
    end
    self.subviews.log:setText(lg)
end

function JanelaSala:onRenderBody(dc)
    self.contador = self.contador + 1
    if self.contador % 15 == 0 then self:atualizar() end
    JanelaSala.super.onRenderBody(self, dc)
end

TelaSala = defclass(TelaSala, gui.ZScreen)
TelaSala.ATTRS{focus_path = 'terra-media/sala'}

function TelaSala:init()
    self:addviews{JanelaSala{}}
end

function TelaSala:onDismiss()
    view = nil
end

-------------------------------------------------------------------------------
-- Indicador de sincronia no topo do mapa (overlay)
-------------------------------------------------------------------------------

IndicadorSala = defclass(IndicadorSala, overlay.OverlayWidget)
IndicadorSala.ATTRS{
    desc = 'Mostra o estado da sala multiplayer (Terra-media).',
    default_pos = {x = 40, y = 6},
    default_enabled = true,
    viewscreens = 'dwarfmode/Default',
    frame = {w = 60, h = 3},
    frame_style = gui.FRAME_MEDIUM,     -- com moldura (como os botões) o rótulo é posicionado corretamente
    frame_background = gui.CLEAR_PEN,
    overlay_onupdate_max_freq_seconds = 1,
}

function IndicadorSala:init()
    -- largura fixa: um Label sem largura é dimensionado pelo texto inicial (vazio) e não aparece
    self:addviews{widgets.Label{view_id = 'txt', frame = {t = 0, l = 0, r = 0, h = 1}, text = ''}}
end

-- o overlay nem sempre chama overlay_onupdate; atualizamos também ao desenhar (no máx. 1x/s)
function IndicadorSala:render(dc)
    local agora = dfhack.getTickCount()
    if not self.ultima or agora - self.ultima >= 1000 then
        self.ultima = agora
        self:overlay_onupdate()
    end
    IndicadorSala.super.render(self, dc)
end

function IndicadorSala:overlay_onupdate()
    local ok, e = pcall(function() return mp().estado() end)
    if not ok or not e.papel then self.subviews.txt:setText('') return end
    local on, total = 0, 0
    for _, j in ipairs(e.sala and e.sala.jogadores or {}) do
        total = total + 1
        if j.conectado then on = on + 1 end
    end
    local s = e.sincronia
    local msg, cor
    if not e.conectado then msg, cor = 'Sala: desconectado', COLOR_LIGHTRED
    elseif s and s.bloqueado then msg, cor = 'Sala: ' .. (MOTIVOS[s.motivo] or s.motivo), COLOR_YELLOW
    else msg, cor = 'Sala: tempo liberado', COLOR_LIGHTGREEN end
    self.subviews.txt:setText({{text = t(('[%d/%d] %s'):format(on, total, msg)):sub(1, 56), pen = cor}})
    self:updateLayout()
end

-------------------------------------------------------------------------------
-- Botão na tela de título (overlay): abre a sala antes de carregar um mundo
-------------------------------------------------------------------------------

BotaoTitulo = defclass(BotaoTitulo, overlay.OverlayWidget)
BotaoTitulo.ATTRS{
    desc = 'Botao da sala multiplayer do mod Terra-media na tela de titulo.',
    default_pos = {x = 2, y = -4},
    default_enabled = true,
    viewscreens = 'title/Default',
    frame = {w = 34, h = 3},
    frame_style = gui.FRAME_MEDIUM,
    frame_background = gui.CLEAR_PEN,
}

function BotaoTitulo:init()
    self:addviews{
        widgets.TextButton{
            frame = {t = 0, l = 0},
            label = t('Terra-média: Sala multiplayer'),
            on_activate = function() dfhack.run_script('terra-media/sala') end,
        },
    }
end

-- religa a sala salva (se houver) assim que o DF abre
function BotaoTitulo:render(dc)
    if not self.religou then
        self.religou = true
        pcall(function() mp().carregar() end)
    end
    BotaoTitulo.super.render(self, dc)
end

-------------------------------------------------------------------------------
-- Sugestão de embarque na tela de escolha do local (overlay)
-------------------------------------------------------------------------------

local function sugestao_embarque()
    local e = mp().estado()
    local reino = e.eu and e.eu.reino
    if not reino then return nil end
    local adaptador = reqscript('internal/terra-media/df_adaptador')
    local embarque = reqscript('internal/terra-media/embarque')
    local mundo = adaptador.coletar_mundo()
    if not mundo then return nil end
    local s = embarque.sugerir(mundo, reinos.ORDEM)[reino]
    if not s then return nil end
    s.reino = reino
    s.nome_tipo = embarque.NOMES_TIPO[s.tipo] or s.tipo
    return s
end

SugestaoEmbarque = defclass(SugestaoEmbarque, overlay.OverlayWidget)
SugestaoEmbarque.ATTRS{
    desc = 'Mostra o local de embarque sugerido para o seu reino (Terra-media).',
    default_pos = {x = 2, y = 2},
    default_enabled = true,
    viewscreens = 'choose_start_site',
    frame = {w = 46, h = 5},
    frame_style = gui.FRAME_MEDIUM,
    frame_background = gui.CLEAR_PEN,
}

function SugestaoEmbarque:init()
    self:addviews{
        widgets.Label{view_id = 'txt', frame = {t = 0, l = 0, r = 0, h = 2}, text = '', auto_height = false},
        widgets.TextButton{
            view_id = 'ir', frame = {t = 2, l = 0},
            label = t('Ir para o local sugerido'),
            on_activate = function()
                if self.sugestao then
                    reqscript('internal/terra-media/df_adaptador').ir_para_regiao_embarque(self.sugestao.x,
                        self.sugestao.y)
                end
            end,
        },
    }
end

function SugestaoEmbarque:render(dc)
    if not self.calculado then
        self.calculado = true
        local ok, s = pcall(sugestao_embarque)
        self.sugestao = ok and s or nil
        if self.sugestao then
            local sg = self.sugestao
            self.subviews.txt:setText({
                {text = t('Terra-média: ' .. reinos.REINOS[sg.reino].nome), pen = COLOR_YELLOW}, NEWLINE,
                {text = t(('Local sugerido: %s (região %d,%d)'):format(sg.nome_tipo, sg.x, sg.y)),
                 pen = COLOR_LIGHTCYAN},
            })
        else
            self.subviews.txt:setText({{text = t('Terra-média: escolha seu reino na sala'), pen = COLOR_GREY},
                NEWLINE, {text = t('para ver o local sugerido.'), pen = COLOR_GREY}})
            self.subviews.ir.visible = false
        end
        self:updateLayout()
    end
    SugestaoEmbarque.super.render(self, dc)
end

OVERLAY_WIDGETS = {indicador = IndicadorSala, titulo = BotaoTitulo, embarque = SugestaoEmbarque}

if dfhack_flags.module then return end

pcall(function() mp().carregar() end)
view = view and view:raise() or TelaSala{}:show()
