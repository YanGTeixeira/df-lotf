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
local idioma = reqscript('internal/terra-media/idioma')
local convite = reqscript('internal/terra-media/convite')

local t = texto.t
local L, ler = idioma.L, idioma.ler

local function mp() return reqscript('internal/terra-media/multiplayer') end

-- texto do motivo de o tempo estar bloqueado (chaves sinc.<motivo>)
local function motivo_txt(m)
    if idioma.bruto('sinc.' .. tostring(m), idioma.PADRAO) then return L('sinc.' .. m) end
    return tostring(m)
end

local function nome_reino(id)
    local r = id and reinos.obter(id)
    return r and r.nome or '-'
end

local function mb(bytes) return ('%.1f MB'):format((bytes or 0) / 1048576) end

local function estado_mundo_txt(j, tem_mundo)
    if not tem_mundo then return '-', COLOR_GREY end
    if j.mundo_estado == 'ok' then return L('sala.mundo_ok'), COLOR_LIGHTGREEN end
    if j.mundo_estado == 'baixando' then return tostring(j.mundo_progresso or 0) .. '%', COLOR_YELLOW end
    if j.mundo_estado == 'erro' then return L('sala.mundo_erro'), COLOR_RED end
    return L('sala.mundo_falta'), COLOR_RED
end

local function dia_de(tick)
    if not tick then return '-' end
    local ano = tick // 403200
    local dia = (tick % 403200) // 1200 + 1
    return L('geral.data_curta', {ano = ano, dia = dia})
end

local function no_lobby()
    local e = mp().estado()
    return e.sala ~= nil and e.sala.fase == 'lobby'
end

local function sou_host() return mp().estado().papel == 'host' end
local function offline() return mp().estado().modo == 'offline' end
local function abrir_conexao() dfhack.run_script('terra-media/conexao') end

local function regras_mod() return reqscript('internal/terra-media/regras') end

-- fecha e reabre a tela da sala (depois de trocar o idioma, para os textos fixos mudarem)
local function reabrir()
    if view then view:dismiss() end
    view = nil
    dfhack.run_script('terra-media/sala')
end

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
    self.frame_title = t(L('sala.titulo'))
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
    -- atalhos da partida em andamento (lado a lado; a largura depende do idioma)
    local botoes_partida, x = {}, 0
    -- início direto: tenta de novo levar o jogador até a fortaleza (fora de uma fortaleza)
    local bt_fortaleza = tema.Botao{frame = {t = 0, l = 0}, key = 'CUSTOM_F', label = L('sala.ir_fortaleza'),
        cor = COLOR_YELLOW,
        enabled = function() return not dfhack.isMapLoaded() end,
        motivo = function() return L('erro.so_fora_fortaleza') end,
        on_activate = function()
            local ok, err = mp().ir_para_fortaleza()
            if not ok then tema.mensagem(L('sala.ir_fortaleza'), ler(err), COLOR_YELLOW) end
        end}
    botoes_partida[1] = bt_fortaleza
    x = bt_fortaleza.frame.w + 1
    for _, def in ipairs({{'CUSTOM_SHIFT_M', 'botao.mapa', 'terra-media/mapa'},
                          {'CUSTOM_D', 'botao.diplomacia', 'terra-media/diplomacia'},
                          {'CUSTOM_SHIFT_R', 'botao.seu_reino', 'terra-media/painel'},
                          {'CUSTOM_SHIFT_P', 'botao.placar', 'terra-media/placar', true}}) do
        local bt = tema.Botao{frame = {t = 0, l = x}, key = def[1], label = L(def[2]),
            on_activate = function() dfhack.run_script(def[3]) end,
            enabled = function() return def[4] or dfhack.isMapLoaded() end,
            motivo = function() return L('sala.entre_fortaleza') end}
        botoes_partida[#botoes_partida + 1] = bt
        x = x + bt.frame.w + 1
    end
    -- botões do lobby (pronto / iniciar / escolher mundo)
    local botoes_lobby = {
        tema.Botao{frame = {t = 0, l = 0, w = 4 + math.max(#t(L('sala.pronto')), #t(L('sala.cancelar_pronto')))},
            key = 'CUSTOM_P', visible = function() return no_lobby() and not offline() end,
            label = function()
                local eu = mp().estado().eu
                return (eu and eu.pronto) and L('sala.cancelar_pronto') or L('sala.pronto')
            end,
            cor = COLOR_LIGHTGREEN,
            enabled = function() local eu = mp().estado().eu return no_lobby() and eu and eu.reino end,
            motivo = function()
                if not no_lobby() then return L('erro.partida_comecou') end
                return L('erro.escolha_reino')
            end,
            on_activate = function()
                local eu = mp().estado().eu
                mp().marcar_pronto(not (eu and eu.pronto))
            end},
        tema.Botao{key = 'CUSTOM_I', label = L('sala.iniciar'), visible = no_lobby, cor = COLOR_YELLOW,
            enabled = function() return sou_host() and no_lobby() and not mp().estado().motivo_nao_iniciar end,
            motivo = function()
                if not sou_host() then return L('erro.so_host_inicia') end
                if not no_lobby() then return L('erro.partida_comecou') end
                return L('sala.ainda_nao_inicia', {motivo = mp().estado().motivo_nao_iniciar or '?'})
            end,
            on_activate = function() mp().iniciar_partida() end},
        tema.Botao{key = 'CUSTOM_M', label = L('sala.escolher_mundo'), visible = function() return no_lobby() and not offline() end,
            enabled = function() return sou_host() and no_lobby() end,
            motivo = function()
                return not sou_host() and L('erro.so_host_mundo') or L('erro.partida_comecou')
            end,
            on_activate = function() self:escolher_mundo() end},
        tema.Botao{key = 'CUSTOM_G', label = L('sala.gerar_mundo'), visible = function() return no_lobby() and not offline() end,
            enabled = function() return sou_host() and no_lobby() and not dfhack.isMapLoaded() end,
            motivo = function()
                if not sou_host() then return L('erro.so_host_mundo') end
                return dfhack.isMapLoaded() and L('erro.so_fora_fortaleza') or L('erro.partida_comecou')
            end,
            on_activate = function()
                local ok, err = mp().gerar_mundo_da_sala()
                if not ok then tema.mensagem(L('sala.gerar_mundo'), ler(err), COLOR_YELLOW) end
            end},
        tema.Botao{key = 'CUSTOM_SHIFT_E', label = L('sala.alterar_regras'), visible = no_lobby,
            enabled = function() return sou_host() and no_lobby() end,
            motivo = function() return L('erro.so_host_regras') end,
            on_activate = function()
                local e = mp().estado()
                reqscript('terra-media/nova-partida').abrir(e.modo, {editar = true, regras = e.sala and e.sala.regras})
            end},
    }
    local xl = 0
    for _, bt in ipairs(botoes_lobby) do
        bt.frame.t, bt.frame.l = 0, xl
        xl = xl + bt.frame.w + 1
    end
    -- rodapé: sair, reconectar, idioma
    local botoes_rodape = {
        tema.Botao{key = 'CUSTOM_SHIFT_X', label = L('sala.sair'), cor = COLOR_RED,
                   on_activate = function() self:confirmar_saida() end},
        tema.Botao{key = 'CUSTOM_R', label = L('sala.reconectar'),
                   enabled = function() return not mp().estado().conectado end,
                   motivo = function() return L('sala.ja_conectado') end,
                   on_activate = function() mp().reconectar_agora() end},
        -- v0.16: convite, alcance pela internet e migração de host
        tema.Botao{key = 'CUSTOM_SHIFT_C', label = L('sala.conexao'), cor = COLOR_YELLOW,
                   enabled = function() return not offline() end,
                   motivo = function() return L('conexao.so_em_rede') end,
                   on_activate = abrir_conexao},
        tema.BotaoIdioma{key = 'CUSTOM_SHIFT_L', depois = reabrir},
        tema.Botao{key = 'CUSTOM_SHIFT_T', label = L('botao.traducao_df'), cor = COLOR_GREY,
                   on_activate = function() dfhack.run_script('terra-media/traducao-df') end},
    }
    local xr = 0
    for _, bt in ipairs(botoes_rodape) do
        bt.frame.t, bt.frame.l = 0, xr
        xr = xr + bt.frame.w + 1
    end
    local painel_reinos = {tema.Secao{frame = {t = 0, l = 0, r = 0}, texto = L('sala.escolha_reino')}}
    for _, c in ipairs(cartoes) do painel_reinos[#painel_reinos + 1] = c end

    self:addviews{
        tema.Estandarte{frame = {t = 0, l = (LARGURA - 4 - 40) // 2}},
        -- sem sala -------------------------------------------------------------
        widgets.Panel{
            view_id = 'fora',
            frame = {t = 4},
            visible = function() return not mp().estado().papel end,
            subviews = {
                tema.Secao{frame = {t = 0, l = 0, r = 0}, texto = L('sala.seu_nome')},
                widgets.EditField{view_id = 'nome', frame = {t = 1, l = 0, w = 40}, key = 'CUSTOM_ALT_N',
                                  label_text = t(L('sala.campo_nome')), text = ''},
                tema.BotaoIdioma{frame = {t = 1, l = 44}, key = 'CUSTOM_SHIFT_L', depois = reabrir},
                tema.Secao{frame = {t = 3, l = 0, w = meio - 2}, texto = L('sala.nova_partida')},
                tema.Botao{frame = {t = 4, l = 0}, key = 'CUSTOM_O', label = L('sala.jogar_sozinho'), cor = COLOR_YELLOW,
                           on_activate = function() self:nova_partida('offline') end},
                tema.Botao{frame = {t = 5, l = 0}, key = 'CUSTOM_C', label = L('sala.criar_lan'), cor = COLOR_YELLOW,
                           on_activate = function() self:nova_partida('lan') end},
                tema.Botao{frame = {t = 6, l = 0}, key = 'CUSTOM_N', label = L('sala.criar_internet'), cor = COLOR_YELLOW,
                           on_activate = function() self:nova_partida('internet') end},
                tema.Secao{frame = {t = 3, l = meio, r = 0}, texto = L('sala.entrar_partida')},
                widgets.EditField{view_id = 'endereco', frame = {t = 4, l = meio, r = 0}, key = 'CUSTOM_ALT_E',
                                  label_text = t(L('sala.campo_codigo')), text = '',
                                  on_submit = function() self:entrar() end},
                widgets.Label{frame = {t = 5, l = meio, r = 0, h = 1}, auto_height = false,
                              text = {{text = t(L('sala.dica_codigo')), pen = COLOR_DARKGREY}}},
                tema.Botao{view_id = 'bt_entrar', frame = {t = 6, l = meio}, key = 'CUSTOM_E', label = L('sala.entrar'),
                           cor = COLOR_YELLOW, on_activate = function() self:entrar() end},
                tema.Botao{frame = {t = 6, l = meio + #t(L('sala.entrar')) + 6}, key = 'CUSTOM_SHIFT_V',
                           label = L('sala.colar'), cor = COLOR_GREY,
                           on_activate = function()
                               local txt = reqscript('internal/terra-media/df_adaptador').colar_texto()
                               if txt then self.subviews.endereco:setText(txt:gsub('[%c]', ''):sub(1, 80)) end
                           end},
                widgets.Label{view_id = 'erro_fora', frame = {t = 8, l = 0, r = 0, h = 1}, auto_height = false,
                              text = ''},
                tema.Secao{frame = {t = 10, l = 0, r = 0}, texto = L('sala.como_funciona')},
                widgets.WrappedLabel{
                    frame = {t = 11, l = 0, r = 0},
                    text_to_wrap = t(L('sala.explicacao')),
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
                tema.Secao{frame = {t = 5, l = 0, r = 0}, texto = L('sala.jogadores')},
                widgets.Label{view_id = 'jogadores', frame = {t = 6, l = 0, r = 0, h = 6}, text = '',
                              auto_height = false},
                tema.Secao{frame = {t = 12, l = 0, w = meio - 2}, texto = L('sala.mundo_compartilhado'),
                           visible = function() return not offline() end},
                widgets.Label{view_id = 'mundo', frame = {t = 13, l = 0, w = meio - 2, h = 2}, text = '',
                              auto_height = false, visible = function() return not offline() end},
                -- regras: meia largura ao lado do mundo compartilhado; largura toda sozinho (quebra a linha)
                tema.Secao{frame = {t = 12, l = meio, r = 0}, texto = L('sala.regras'),
                           visible = function() return not offline() end},
                widgets.WrappedLabel{view_id = 'regras', frame = {t = 13, l = meio, r = 0, h = 9}, text_pen = COLOR_GREY,
                                     text_to_wrap = function() return self.linhas_regras or '' end,
                                     visible = function() return not offline() end},
                tema.Secao{frame = {t = 12, l = 0, r = 0}, texto = L('sala.regras'), visible = offline},
                widgets.WrappedLabel{view_id = 'regras_largas', frame = {t = 13, l = 0, r = 0, h = 9}, text_pen = COLOR_GREY,
                                     text_to_wrap = function() return self.linhas_regras or '' end, visible = offline},
                widgets.Panel{frame = {t = 22, l = 0, r = 0, h = 9}, visible = no_lobby, subviews = painel_reinos},
                widgets.Panel{
                    frame = {t = 22, l = 0, r = 0, h = 9},
                    visible = function() return not no_lobby() end,
                    subviews = {
                        tema.Secao{frame = {t = 0, l = 0, r = 0}, texto = L('sala.partida_andamento')},
                        widgets.WrappedLabel{frame = {t = 1, l = 0, r = 0}, text_pen = COLOR_GREY,
                            text_to_wrap = t(L('sala.explicacao_partida'))},
                        widgets.Panel{frame = {t = 5, l = 0, r = 0, h = 1}, subviews = botoes_partida},
                    },
                },
                widgets.Panel{frame = {t = 31, l = 0, r = 0, h = 1}, subviews = botoes_lobby},
                tema.Secao{frame = {t = 33, l = 0, r = 0}, texto = L('sala.mensagens')},
                widgets.Label{view_id = 'log', frame = {t = 34, l = 0, r = 0, b = 3}, text = '', auto_height = false},
                widgets.EditField{view_id = 'conversa', frame = {b = 2, l = 0, r = 0}, key = 'CUSTOM_ALT_M',
                                  label_text = t(L('sala.campo_mensagem')), text = '',
                                  on_submit = function(txt) self:conversar(txt) end},
                widgets.Panel{frame = {b = 0, l = 0, r = 0, h = 1}, subviews = botoes_rodape},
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
            if j.id == e.meu_id then return {L('sala.voce'), COLOR_LIGHTGREEN} end
            return {j.nome, COLOR_GREY}
        end
    end
    return {L('sala.livre'), COLOR_DARKGREY}
end

function JanelaSala:escolher_reino(id)
    local e = mp().estado()
    for _, j in ipairs(e.sala and e.sala.jogadores or {}) do
        if j.reino == id and j.id ~= e.meu_id then
            tema.mensagem(L('sala.reino_ocupado_titulo'), L('sala.reino_ocupado', {reino = nome_reino(id), nome = j.nome}), COLOR_YELLOW)
            return
        end
    end
    if e.eu and e.eu.pronto then
        tema.mensagem(L('sala.reino'), L('sala.cancele_pronto'), COLOR_YELLOW)
        return
    end
    mp().escolher_reino(id)
end

function JanelaSala:mostrar_erro(msg)
    self.subviews.erro_fora:setText({{text = t(ler(msg)), pen = COLOR_RED}})
end

local function ler_nome(self)
    return texto.para_utf8(self.subviews.nome.text or '')
end

-- abre a tela de regras; ela cria a sala (offline: sem rede) e reabre esta tela
function JanelaSala:nova_partida(modo)
    local nome = ler_nome(self)
    self.parent_view:dismiss()
    reqscript('terra-media/nova-partida').abrir(modo, {nome = nome})
end

-- v0.16: o campo aceita o código de convite (TM-...) ou o endereço ("192.168.0.10", "bore.pub:41234")
function JanelaSala:entrar()
    local endereco, porta = convite.ler_entrada(self.subviews.endereco.text or '', P.PORTA_PADRAO)
    if not endereco then
        if porta == 'vazio' then return self:mostrar_erro(L('sala.informe_endereco')) end
        return self:mostrar_erro(L('convite.erro.' .. porta))
    end
    local ok, err = mp().entrar(endereco, porta, ler_nome(self))
    if not ok then self:mostrar_erro(err) end
end

function JanelaSala:escolher_mundo()
    local dialogs = require('gui.dialogs')
    local pastas = mp().mundos_locais()
    if #pastas == 0 then
        tema.mensagem(L('sala.escolher_mundo'), L('sala.nenhum_mundo'), COLOR_YELLOW)
        return
    end
    local escolhas = {}
    for _, p in ipairs(pastas) do escolhas[#escolhas + 1] = {text = t('save/' .. p), pasta = p} end
    dialogs.showListPrompt(t(L('sala.mundo_da_sala')), t(L('sala.escolha_mundo_texto')),
        COLOR_WHITE, escolhas, function(_, c) if c then mp().definir_mundo(c.pasta) end end)
end

function JanelaSala:conversar(txt)
    if txt and #txt > 0 then mp().conversar(texto.para_utf8(txt)) end
    self.subviews.conversa:setText('')
end

function JanelaSala:confirmar_saida()
    tema.confirmar(L('sala.sair'), L('sala.sair_confirmar'), L('sala.sair_curto'), function() mp().sair() end, COLOR_YELLOW)
end

function JanelaSala:atualizar()
    local e = mp().estado()
    if not e.papel then return end
    local cab = {}
    local fase = e.sala and e.sala.fase or '?'
    if e.modo == 'offline' then
        cab[#cab + 1] = {text = t(L('sala.modo_offline')), pen = COLOR_LIGHTCYAN}
    else
        cab[#cab + 1] = {text = t(L(e.papel == 'host' and 'sala.voce_host' or 'sala.voce_jogador')), pen = COLOR_LIGHTCYAN}
        cab[#cab + 1] = {text = t(e.papel == 'host' and L('sala.na_porta', {porta = tostring(e.config.porta)})
                                  or L('sala.no_endereco', {endereco = tostring(e.config.endereco), porta = tostring(e.config.porta)})),
                         pen = COLOR_GREY}
    end
    cab[#cab + 1] = '   '
    cab[#cab + 1] = e.conectado and {text = t(L('sala.conectado')), pen = COLOR_LIGHTGREEN}
                                 or {text = t(L('sala.desconectado')), pen = COLOR_RED}
    cab[#cab + 1] = '   '
    cab[#cab + 1] = {text = t(fase == 'lobby' and L('sala.fase_lobby') or fase == 'jogo' and L('sala.fase_jogo')
                                or fase == 'fim' and L('sala.fase_fim') or fase), pen = COLOR_YELLOW}
    cab[#cab + 1] = NEWLINE
    local s = e.sincronia
    if s and s.bloqueado then
        cab[#cab + 1] = {text = t(motivo_txt(s.motivo)), pen = COLOR_YELLOW}
    elseif s then
        cab[#cab + 1] = {text = t(L('sala.tempo_liberado_ate', {data = dia_de(s.limite_tick)})), pen = COLOR_LIGHTGREEN}
    end
    if fase == 'jogo' and not dfhack.isMapLoaded() then
        local pasta = e.mundo_local or (e.sala.mundo and e.sala.mundo.pasta)
        cab[#cab + 1] = NEWLINE
        cab[#cab + 1] = {text = t(L(pasta and 'sala.partida_iniciada_pasta' or 'sala.partida_iniciada', {pasta = pasta})),
                         pen = COLOR_LIGHTCYAN}
    end
    if e.papel == 'host' and e.modo ~= 'offline' and (e.modo == 'internet' or e.convite) then
        -- v0.16: o código de convite (ou como consegui-lo)
        cab[#cab + 1] = NEWLINE
        if e.convite then
            cab[#cab + 1] = {text = t(L('sala.convite', {codigo = e.convite.texto})), pen = COLOR_YELLOW}
        else
            cab[#cab + 1] = {text = t(L('sala.sem_convite')), pen = COLOR_GREY}
        end
    elseif e.papel == 'host' and fase == 'lobby' and e.modo ~= 'offline' then
        cab[#cab + 1] = NEWLINE
        cab[#cab + 1] = {text = t(e.ip_local and L('sala.dica_ip_conhecido', {ip = e.ip_local, porta = tostring(e.config.porta)})
                                  or L('sala.dica_ip', {porta = tostring(e.config.porta)})), pen = COLOR_GREY}
    end
    if e.host_caiu or e.sala_migrada then
        cab[#cab + 1] = NEWLINE
        cab[#cab + 1] = {text = t(L(e.host_caiu and 'sala.host_caiu' or 'sala.sala_migrada')), pen = COLOR_LIGHTRED}
    end
    if e.papel == 'host' and fase == 'lobby' and e.motivo_nao_iniciar then
        cab[#cab + 1] = NEWLINE
        cab[#cab + 1] = {text = t(L('sala.para_iniciar', {motivo = e.motivo_nao_iniciar})), pen = COLOR_GREY}
    end
    if e.erro then
        cab[#cab + 1] = NEWLINE
        cab[#cab + 1] = {text = t(ler(e.erro)), pen = COLOR_RED}
    end
    self.subviews.cabecalho:setText(cab)

    local js = {}
    local tem_mundo = e.sala and e.sala.mundo ~= nil
    js[#js + 1] = {text = ('%-22s %-12s %-11s %-6s %s'):format(t(L('sala.col_jogador')), t(L('sala.col_reino')),
        t(L('sala.col_estado')), t(L('sala.col_mundo')), t(L('sala.col_data'))), pen = COLOR_DARKGREY}
    js[#js + 1] = NEWLINE
    for _, j in ipairs(e.sala and e.sala.jogadores or {}) do
        local estado_txt, cor
        if not j.conectado then estado_txt, cor = L(j.ia and 'sala.est_ia' or 'sala.est_offline'), COLOR_RED
        elseif fase == 'lobby' then
            estado_txt, cor = L(j.pronto and 'sala.est_pronto' or 'sala.est_escolhendo'), (j.pronto and COLOR_LIGHTGREEN or COLOR_WHITE)
        else estado_txt, cor = L('sala.est_jogando'), COLOR_LIGHTGREEN end
        local nome = j.nome .. (j.host and L('sala.marca_host') or '') .. (j.id == e.meu_id and ' *' or '')
        js[#js + 1] = {text = ('%-22s '):format(t(nome):sub(1, 22)), pen = COLOR_WHITE}
        js[#js + 1] = {text = ('%-12s '):format(t(nome_reino(j.reino))), pen = tema.cor_reino(j.reino)}
        js[#js + 1] = {text = ('%-11s '):format(t(estado_txt)), pen = cor}
        local mt, mc = estado_mundo_txt(j, tem_mundo)
        js[#js + 1] = {text = ('%-6s '):format(t(mt)), pen = mc}
        js[#js + 1] = {text = t(dia_de(j.tick)), pen = COLOR_GREY}
        js[#js + 1] = NEWLINE
    end
    for _, r in ipairs(e.sala and e.sala.reinos_ia or {}) do
        js[#js + 1] = {text = ('%-22s '):format(t(L('sala.sem_jogador'))), pen = COLOR_GREY}
        js[#js + 1] = {text = ('%-12s '):format(t(nome_reino(r))), pen = tema.cor_reino(r)}
        js[#js + 1] = {text = t(L('sala.est_ia')), pen = COLOR_GREY}
        js[#js + 1] = NEWLINE
    end
    self.subviews.jogadores:setText(js)

    local mu = {}
    local m = e.sala and e.sala.mundo
    if not m then
        local msg
        if fase ~= 'lobby' then msg = L('sala.mundo_nenhum_jogo')
        elseif e.papel == 'host' then msg = L('sala.mundo_nenhum_host')
        else msg = L('sala.mundo_nenhum_cliente') end
        mu[#mu + 1] = {text = t(msg), pen = COLOR_GREY}
    else
        mu[#mu + 1] = {text = t(m.pasta .. ' (' .. mb(m.total) .. ')'), pen = COLOR_WHITE}
        mu[#mu + 1] = NEWLINE
        if e.download then
            local p = e.download.progresso or 0
            local n = math.floor(p * 40)
            mu[#mu + 1] = {text = t(L('sala.baixando') .. ' '), pen = COLOR_YELLOW}
            mu[#mu + 1] = {text = ('='):rep(n), pen = COLOR_YELLOW}
            mu[#mu + 1] = {text = ('-'):rep(40 - n), pen = COLOR_DARKGREY}
            mu[#mu + 1] = {text = (' %d%%'):format(math.floor(p * 100)), pen = COLOR_YELLOW}
        elseif e.mundo_local then
            mu[#mu + 1] = {text = t(L('sala.voce_tem_mundo', {pasta = e.mundo_local})), pen = COLOR_LIGHTGREEN}
        end
    end
    self.subviews.mundo:setText(mu)

    local rg = {}
    for _, linha in ipairs(regras_mod().descricao(e.sala and e.sala.regras)) do rg[#rg + 1] = t(ler(linha)) end
    if table.concat(rg, '\n') ~= table.concat(self.linhas_regras or {}, '\n') then
        self.linhas_regras = rg
        if self.frame_parent_rect then self:updateLayout() end   -- a quebra de linha é refeita no layout
    end

    local lg = {}
    local inicio = math.max(1, #e.log - 12)
    for i = inicio, #e.log do
        lg[#lg + 1] = {text = t(ler(e.log[i].msg or e.log[i].texto)), pen = e.log[i].cor}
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
    if not e.conectado then msg, cor = L('sala.desconectado'), COLOR_RED
    elseif s and s.bloqueado then msg, cor = motivo_txt(s.motivo), COLOR_YELLOW
    else msg, cor = L('sala.tempo_liberado'), COLOR_LIGHTGREEN end
    self.subviews.txt:setText({{text = t(L('sala.indicador') .. ' '), pen = COLOR_BROWN},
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
    frame = {w = 44, h = 9},
    frame_style = tema.MOLDURA,
    frame_background = gui.CLEAR_PEN,
}

function BotaoTitulo:init()
    local sala = tema.Botao{frame = {t = 4, l = 1}, label = L('titulo.sala'), cor = COLOR_YELLOW,
                            on_activate = function() dfhack.run_script('terra-media/sala') end}
    self:addviews{
        tema.Estandarte{frame = {t = 0, l = 1}},
        sala,
        widgets.Label{view_id = 'estado', frame = {t = 4, l = sala.frame.w + 2, r = 0, h = 1}, auto_height = false,
                      text = ''},
        tema.BotaoIdioma{frame = {t = 5, l = 1}},
        tema.Botao{frame = {t = 6, l = 1}, label = L('botao.traducao_df'), cor = COLOR_GREY,
                   on_activate = function() dfhack.run_script('terra-media/traducao-df') end},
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
        self.subviews.estado:setText({{text = t(L(e.conectado and 'titulo.na_sala' or 'titulo.reconectando')),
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
    -- canto inferior esquerdo: no topo ficam os avisos do DF (aquífero, selvagem...) e o botão Confirmar
    default_pos = {x = 6, y = -4},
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
        tema.Botao{view_id = 'ir', frame = {t = 3, l = 7}, label = L('embarque.ir'), cor = COLOR_YELLOW,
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
                {text = t(L('embarque.local', {tipo = sg.nome_tipo})), pen = COLOR_WHITE}, NEWLINE,
                {text = t(L('embarque.regiao', {x = sg.x, y = sg.y})), pen = COLOR_GREY},
            })
        else
            self.subviews.txt:setText({{text = t(L('embarque.titulo')), pen = COLOR_YELLOW}, NEWLINE,
                {text = t(L('embarque.sem_reino_1')), pen = COLOR_GREY}, NEWLINE,
                {text = t(L('embarque.sem_reino_2')), pen = COLOR_GREY}})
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
