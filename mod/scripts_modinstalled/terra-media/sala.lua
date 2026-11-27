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
local tema = reqscript('internal/terra-media/tema')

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
    if j.mundo_estado == 'erro' then return 'erro', COLOR_RED end
    return 'falta', COLOR_RED
end

local function dia_de(tick)
    if not tick then return '-' end
    local ano = tick // 403200
    local dia = (tick % 403200) // 1200 + 1
    return ('ano %d, dia %d'):format(ano, dia)
end

local function no_lobby()
    local e = mp().estado()
    return e.sala ~= nil and e.sala.fase == 'lobby'
end

local function sou_host() return mp().estado().papel == 'host' end

-------------------------------------------------------------------------------
-- Janela
-------------------------------------------------------------------------------

local LARGURA = 92

JanelaSala = defclass(JanelaSala, tema.Janela)
JanelaSala.ATTRS{
    frame = {w = LARGURA, h = 52},
    resizable = true,
}

function JanelaSala:init()
    self.frame_title = t('Sala multiplayer')
    self.contador = 0
    local meio = (LARGURA - 4) // 2

    -- cartões de reino (lobby)
    local cartoes = {}
    for i, id in ipairs(reinos.ORDEM) do
        cartoes[#cartoes + 1] = tema.CartaoReino{
            frame = {t = 1, l = (i - 1) * 20 + 2}, reino = id,
            selecionado = function() local eu = mp().estado().eu return eu and eu.reino end,
            rodape = function() return self:rodape_reino(id) end,
            ao_clicar = function(rid) self:escolher_reino(rid) end,
        }
    end
    local painel_reinos = {tema.Secao{frame = {t = 0, l = 0, r = 0}, texto = 'Escolha seu reino (clique no brasão)'}}
    for _, c in ipairs(cartoes) do painel_reinos[#painel_reinos + 1] = c end

    self:addviews{
        tema.Estandarte{frame = {t = 0, l = (LARGURA - 4 - 40) // 2}},
        -- sem sala -------------------------------------------------------------
        widgets.Panel{
            view_id = 'fora',
            frame = {t = 4},
            visible = function() return not mp().estado().papel end,
            subviews = {
                tema.Secao{frame = {t = 0, l = 0, r = 0}, texto = 'Seu nome'},
                widgets.EditField{view_id = 'nome', frame = {t = 1, l = 0, w = 40}, key = 'CUSTOM_ALT_N',
                                  label_text = 'Nome: ', text = ''},
                tema.Secao{frame = {t = 3, l = 0, w = meio - 2}, texto = 'Criar uma sala (você é o host)'},
                widgets.EditField{view_id = 'porta_host', frame = {t = 4, l = 0, w = 30}, key = 'CUSTOM_ALT_P',
                                  label_text = 'Porta: ', text = tostring(P.PORTA_PADRAO)},
                tema.Botao{frame = {t = 6, l = 0}, key = 'CUSTOM_C', label = 'Criar sala', cor = COLOR_YELLOW,
                           on_activate = function() self:criar() end},
                tema.Secao{frame = {t = 3, l = meio, r = 0}, texto = 'Entrar numa sala'},
                widgets.EditField{view_id = 'endereco', frame = {t = 4, l = meio, r = 0}, key = 'CUSTOM_ALT_E',
                                  label_text = t('Endereço (IP): '), text = ''},
                widgets.EditField{view_id = 'porta_cliente', frame = {t = 5, l = meio, w = 30}, key = 'CUSTOM_ALT_O',
                                  label_text = 'Porta: ', text = tostring(P.PORTA_PADRAO)},
                tema.Botao{frame = {t = 6, l = meio}, key = 'CUSTOM_E', label = 'Entrar', cor = COLOR_YELLOW,
                           on_activate = function() self:entrar() end},
                widgets.Label{view_id = 'erro_fora', frame = {t = 8, l = 0, r = 0, h = 1}, auto_height = false,
                              text = ''},
                tema.Secao{frame = {t = 10, l = 0, r = 0}, texto = 'Como funciona'},
                widgets.WrappedLabel{
                    frame = {t = 11, l = 0, r = 0},
                    text_to_wrap = t('Cada jogador governa um reino a partir da própria fortaleza. O host cria a sala '
                        .. 'e escolhe um mundo recém-gerado; os outros baixam esse mundo pela própria sala. '
                        .. 'Todos usam a mesma versão do mod.\n\n'
                        .. 'O host precisa liberar a porta no firewall do Windows (e no roteador, para jogar '
                        .. 'pela internet). Reinos sem jogador ficam com a IA.'),
                    text_pen = COLOR_GREY,
                },
            },
        },
        -- dentro de uma sala ---------------------------------------------------
        widgets.Panel{
            view_id = 'dentro',
            frame = {t = 4},
            visible = function() return mp().estado().papel ~= nil end,
            subviews = {
                widgets.Label{view_id = 'cabecalho', frame = {t = 0, l = 0, r = 0, h = 4}, auto_height = false,
                              text = ''},
                tema.Secao{frame = {t = 5, l = 0, r = 0}, texto = 'Jogadores'},
                widgets.Label{view_id = 'jogadores', frame = {t = 6, l = 0, r = 0, h = 6}, text = '',
                              auto_height = false},
                tema.Secao{frame = {t = 12, l = 0, r = 0}, texto = 'Mundo compartilhado'},
                widgets.Label{view_id = 'mundo', frame = {t = 13, l = 0, r = 0, h = 2}, text = '', auto_height = false},
                widgets.Panel{frame = {t = 16, l = 0, r = 0, h = 9}, visible = no_lobby, subviews = painel_reinos},
                widgets.Panel{
                    frame = {t = 16, l = 0, r = 0, h = 9},
                    visible = function() return not no_lobby() end,
                    subviews = {
                        tema.Secao{frame = {t = 0, l = 0, r = 0}, texto = 'Partida em andamento'},
                        widgets.WrappedLabel{frame = {t = 1, l = 0, r = 0}, text_pen = COLOR_GREY,
                            text_to_wrap = t('Cada reino vive no próprio calendário, dentro de uma janela de tempo. '
                                .. 'Reinos sem jogador conectado ficam com a IA. Interações entre reinos (caravanas, '
                                .. 'propostas) chegam na data de quem enviou mais o tempo de marcha.')},
                        tema.Botao{frame = {t = 5, l = 0}, key = 'CUSTOM_SHIFT_M', label = 'Mapa', on_activate = function()
                            dfhack.run_script('terra-media/mapa') end,
                            enabled = function() return dfhack.isMapLoaded() end,
                            motivo = function() return 'Entre na sua fortaleza primeiro.' end},
                        tema.Botao{frame = {t = 5, l = 10}, key = 'CUSTOM_D', label = 'Diplomacia', on_activate = function()
                            dfhack.run_script('terra-media/diplomacia') end,
                            enabled = function() return dfhack.isMapLoaded() end,
                            motivo = function() return 'Entre na sua fortaleza primeiro.' end},
                        tema.Botao{frame = {t = 5, l = 27}, key = 'CUSTOM_SHIFT_R', label = 'Seu reino', on_activate = function()
                            dfhack.run_script('terra-media/painel') end,
                            enabled = function() return dfhack.isMapLoaded() end,
                            motivo = function() return 'Entre na sua fortaleza primeiro.' end},
                    },
                },
                widgets.Panel{
                    frame = {t = 26, l = 0, r = 0, h = 1},
                    subviews = {
                        tema.Botao{frame = {t = 0, l = 0, w = 20}, key = 'CUSTOM_P', visible = no_lobby,
                            label = function()
                                local eu = mp().estado().eu
                                return (eu and eu.pronto) and 'Cancelar pronto' or 'Estou pronto'
                            end,
                            cor = COLOR_LIGHTGREEN,
                            enabled = function() local eu = mp().estado().eu return no_lobby() and eu and eu.reino end,
                            motivo = function()
                                if not no_lobby() then return 'A partida já começou.' end
                                return 'Escolha um reino primeiro.'
                            end,
                            on_activate = function()
                                local eu = mp().estado().eu
                                mp().marcar_pronto(not (eu and eu.pronto))
                            end},
                        tema.Botao{frame = {t = 0, l = 21}, key = 'CUSTOM_I', label = 'Iniciar partida', visible = no_lobby,
                            cor = COLOR_YELLOW,
                            enabled = function() return sou_host() and no_lobby() and not mp().estado().motivo_nao_iniciar end,
                            motivo = function()
                                if not sou_host() then return 'Só o host inicia a partida.' end
                                if not no_lobby() then return 'A partida já começou.' end
                                return 'Ainda não dá para iniciar: ' .. (mp().estado().motivo_nao_iniciar or '?')
                            end,
                            on_activate = function() mp().iniciar_partida() end},
                        tema.Botao{frame = {t = 0, l = 42}, key = 'CUSTOM_M', label = 'Escolher mundo', visible = no_lobby,
                            enabled = function() return sou_host() and no_lobby() end,
                            motivo = function()
                                return not sou_host() and 'Só o host escolhe o mundo.' or 'A partida já começou.'
                            end,
                            on_activate = function() self:escolher_mundo() end},

                    },
                },
                tema.Secao{frame = {t = 28, l = 0, r = 0}, texto = 'Mensagens'},
                widgets.Label{view_id = 'log', frame = {t = 29, l = 0, r = 0, b = 3}, text = '', auto_height = false},
                widgets.EditField{view_id = 'conversa', frame = {b = 2, l = 0, r = 0}, key = 'CUSTOM_ALT_M',
                                  label_text = 'Mensagem: ', text = '',
                                  on_submit = function(txt) self:conversar(txt) end},
                tema.Botao{frame = {b = 0, l = 0}, key = 'CUSTOM_SHIFT_X', label = 'Sair da sala', cor = COLOR_RED,
                           on_activate = function() self:confirmar_saida() end},
                tema.Botao{frame = {b = 0, l = 18}, key = 'CUSTOM_R', label = 'Reconectar',
                           enabled = function() return not mp().estado().conectado end,
                           motivo = function() return 'Você está conectado.' end,
                           on_activate = function() mp().reconectar_agora() end},
            },
        },
    }
    self:atualizar()
end

-- texto sob o cartão de um reino no lobby: quem já escolheu
function JanelaSala:rodape_reino(id)
    local e = mp().estado()
    for _, j in ipairs(e.sala and e.sala.jogadores or {}) do
        if j.reino == id then
            if j.id == e.meu_id then return {'você', COLOR_LIGHTGREEN} end
            return {j.nome, COLOR_GREY}
        end
    end
    return {'livre', COLOR_DARKGREY}
end

function JanelaSala:escolher_reino(id)
    local e = mp().estado()
    for _, j in ipairs(e.sala and e.sala.jogadores or {}) do
        if j.reino == id and j.id ~= e.meu_id then
            tema.mensagem('Reino ocupado', nome_reino(id) .. ' já foi escolhido por ' .. j.nome .. '.', COLOR_YELLOW)
            return
        end
    end
    if e.eu and e.eu.pronto then
        tema.mensagem('Reino', 'Cancele o "pronto" antes de trocar de reino.', COLOR_YELLOW)
        return
    end
    mp().escolher_reino(id)
end

function JanelaSala:mostrar_erro(msg)
    self.subviews.erro_fora:setText({{text = t(msg), pen = COLOR_RED}})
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
        tema.mensagem('Escolher mundo', 'Nenhum mundo recém-gerado encontrado na pasta save.\n\n'
            .. 'Crie um mundo novo (com o mod Terra-média ativo) e volte aqui.', COLOR_YELLOW)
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
    tema.confirmar('Sair da sala',
        'Sair da sala? Numa partida em andamento, a IA assume o seu reino até você voltar.',
        'Sair', function() mp().sair() end, COLOR_YELLOW)
end

function JanelaSala:atualizar()
    local e = mp().estado()
    if not e.papel then return end
    local cab = {}
    local fase = e.sala and e.sala.fase or '?'
    cab[#cab + 1] = {text = t(e.papel == 'host' and 'Você é o host' or 'Você é jogador'), pen = COLOR_LIGHTCYAN}
    cab[#cab + 1] = {text = t(e.papel == 'host' and (' (porta ' .. tostring(e.config.porta) .. ')')
                                              or (' em ' .. tostring(e.config.endereco) .. ':' .. tostring(e.config.porta))),
                     pen = COLOR_GREY}
    cab[#cab + 1] = '   '
    cab[#cab + 1] = e.conectado and {text = t('conectado'), pen = COLOR_LIGHTGREEN}
                                 or {text = t('desconectado'), pen = COLOR_RED}
    cab[#cab + 1] = '   '
    cab[#cab + 1] = {text = t(fase == 'lobby' and 'preparação (lobby)' or fase == 'jogo' and 'partida em andamento'
                                or fase), pen = COLOR_YELLOW}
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
            .. (pasta and (' (save/' .. pasta .. ')') or '') .. ' e embarque.'), pen = COLOR_LIGHTCYAN}
    end
    if e.papel == 'host' and fase == 'lobby' and e.motivo_nao_iniciar then
        cab[#cab + 1] = NEWLINE
        cab[#cab + 1] = {text = t('Para iniciar: ' .. e.motivo_nao_iniciar), pen = COLOR_GREY}
    end
    if e.erro then
        cab[#cab + 1] = NEWLINE
        cab[#cab + 1] = {text = t(e.erro), pen = COLOR_RED}
    end
    self.subviews.cabecalho:setText(cab)

    local js = {}
    local tem_mundo = e.sala and e.sala.mundo ~= nil
    js[#js + 1] = {text = ('%-22s %-12s %-11s %-6s %s'):format(t('Jogador'), t('Reino'), t('Estado'), t('Mundo'),
                                                                 t('Data')), pen = COLOR_DARKGREY}
    js[#js + 1] = NEWLINE
    for _, j in ipairs(e.sala and e.sala.jogadores or {}) do
        local estado_txt, cor
        if not j.conectado then estado_txt, cor = (j.ia and 'IA' or 'offline'), COLOR_RED
        elseif fase == 'lobby' then estado_txt, cor = (j.pronto and 'pronto' or 'escolhendo'), (j.pronto and COLOR_LIGHTGREEN or COLOR_WHITE)
        else estado_txt, cor = 'jogando', COLOR_LIGHTGREEN end
        local nome = j.nome .. (j.host and ' (host)' or '') .. (j.id == e.meu_id and ' *' or '')
        js[#js + 1] = {text = ('%-22s '):format(t(nome):sub(1, 22)), pen = COLOR_WHITE}
        js[#js + 1] = {text = ('%-12s '):format(t(nome_reino(j.reino))), pen = tema.cor_reino(j.reino)}
        js[#js + 1] = {text = ('%-11s '):format(t(estado_txt)), pen = cor}
        local mt, mc = estado_mundo_txt(j, tem_mundo)
        js[#js + 1] = {text = ('%-6s '):format(t(mt)), pen = mc}
        js[#js + 1] = {text = t(dia_de(j.tick)), pen = COLOR_GREY}
        js[#js + 1] = NEWLINE
    end
    for _, r in ipairs(e.sala and e.sala.reinos_ia or {}) do
        js[#js + 1] = {text = ('%-22s '):format(t('(IA)')), pen = COLOR_GREY}
        js[#js + 1] = {text = ('%-12s '):format(t(nome_reino(r))), pen = tema.cor_reino(r)}
        js[#js + 1] = {text = 'IA', pen = COLOR_GREY}
        js[#js + 1] = NEWLINE
    end
    self.subviews.jogadores:setText(js)

    local mu = {}
    local m = e.sala and e.sala.mundo
    if not m then
        local msg
        if fase ~= 'lobby' then msg = 'Nenhum: cada jogador usa o próprio mundo.'
        elseif e.papel == 'host' then msg = 'Nenhum. Use "Escolher mundo" para compartilhar um mundo recém-gerado.'
        else msg = 'O host ainda não escolheu.' end
        mu[#mu + 1] = {text = t(msg), pen = COLOR_GREY}
    else
        mu[#mu + 1] = {text = t(m.pasta .. ' (' .. mb(m.total) .. ')'), pen = COLOR_WHITE}
        mu[#mu + 1] = NEWLINE
        if e.download then
            local p = e.download.progresso or 0
            local n = math.floor(p * 40)
            mu[#mu + 1] = {text = t('Baixando '), pen = COLOR_YELLOW}
            mu[#mu + 1] = {text = ('='):rep(n), pen = COLOR_YELLOW}
            mu[#mu + 1] = {text = ('-'):rep(40 - n), pen = COLOR_DARKGREY}
            mu[#mu + 1] = {text = (' %d%%'):format(math.floor(p * 100)), pen = COLOR_YELLOW}
        elseif e.mundo_local then
            mu[#mu + 1] = {text = t('Você tem este mundo em save/' .. e.mundo_local .. '.'), pen = COLOR_LIGHTGREEN}
        end
    end
    self.subviews.mundo:setText(mu)

    local lg = {}
    local inicio = math.max(1, #e.log - 14)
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
    frame = {w = 66, h = 3},
    frame_style = tema.MOLDURA,      -- com moldura o rótulo é posicionado corretamente
    frame_background = gui.CLEAR_PEN,
    overlay_onupdate_max_freq_seconds = 1,
}

function IndicadorSala:init()
    -- largura fixa: um Label sem largura é dimensionado pelo texto inicial (vazio) e não aparece
    self:addviews{widgets.Label{view_id = 'txt', frame = {t = 0, l = 0, r = 0, h = 1}, text = ''}}
end

local function em_sala()
    local ok, e = pcall(function() return mp().estado() end)
    return ok and e.papel ~= nil
end

-- o overlay nem sempre chama overlay_onupdate; atualizamos também ao desenhar (no máx. 1x/s)
function IndicadorSala:render(dc)
    if not em_sala() then return end    -- fora de uma sala, nada aparece
    local agora = dfhack.getTickCount()
    if not self.ultima or agora - self.ultima >= 1000 then
        self.ultima = agora
        self:overlay_onupdate()
    end
    IndicadorSala.super.render(self, dc)
end

function IndicadorSala:onInput(keys)
    if not em_sala() then return false end
    return IndicadorSala.super.onInput(self, keys)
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
    if not e.conectado then msg, cor = 'desconectado', COLOR_RED
    elseif s and s.bloqueado then msg, cor = (MOTIVOS[s.motivo] or s.motivo), COLOR_YELLOW
    else msg, cor = 'tempo liberado', COLOR_LIGHTGREEN end
    self.subviews.txt:setText({{text = t('Sala '), pen = COLOR_BROWN},
                               {text = ('%d/%d  '):format(on, total), pen = COLOR_WHITE},
                               {text = t(msg):sub(1, 48), pen = cor}})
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
    frame = {w = 44, h = 7},
    frame_style = tema.MOLDURA,
    frame_background = gui.CLEAR_PEN,
}

function BotaoTitulo:init()
    self:addviews{
        tema.Estandarte{frame = {t = 0, l = 1}},
        tema.Botao{frame = {t = 4, l = 1}, label = 'Sala multiplayer', cor = COLOR_YELLOW,
                   on_activate = function() dfhack.run_script('terra-media/sala') end},
        widgets.Label{view_id = 'estado', frame = {t = 4, l = 22, w = 20, h = 1}, auto_height = false, text = ''},
    }
end

-- religa a sala salva (se houver) assim que o DF abre
function BotaoTitulo:render(dc)
    if not self.religou then
        self.religou = true
        pcall(function() mp().carregar() end)
    end
    local ok, e = pcall(function() return mp().estado() end)
    if ok and e.papel then
        self.subviews.estado:setText({{text = t(e.conectado and 'na sala' or 'reconectando...'),
                                       pen = e.conectado and COLOR_LIGHTGREEN or COLOR_YELLOW}})
    else
        self.subviews.estado:setText('')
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
    frame = {w = 50, h = 7},
    frame_style = tema.MOLDURA,
    frame_background = gui.CLEAR_PEN,
}

function SugestaoEmbarque:init()
    self:addviews{
        tema.Brasao{frame = {t = 0, l = 0}, reino = function() return self.sugestao and self.sugestao.reino end},
        widgets.Label{view_id = 'txt', frame = {t = 0, l = 7, r = 0, h = 3}, text = '', auto_height = false},
        tema.Botao{view_id = 'ir', frame = {t = 3, l = 7}, label = 'Ir para o local sugerido', cor = COLOR_YELLOW,
            on_activate = function()
                if self.sugestao then
                    reqscript('internal/terra-media/df_adaptador').ir_para_regiao_embarque(self.sugestao.x,
                        self.sugestao.y)
                end
            end},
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
                {text = t(reinos.REINOS[sg.reino].nome), pen = tema.cor_reino(sg.reino)}, NEWLINE,
                {text = t('Local sugerido: ' .. sg.nome_tipo), pen = COLOR_WHITE}, NEWLINE,
                {text = t(('região %d,%d do mundo'):format(sg.x, sg.y)), pen = COLOR_GREY},
            })
        else
            self.subviews.txt:setText({{text = t('Terra-média'), pen = COLOR_YELLOW}, NEWLINE,
                {text = t('Escolha seu reino na sala para'), pen = COLOR_GREY}, NEWLINE,
                {text = t('ver o local sugerido.'), pen = COLOR_GREY}})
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
