-- Nova partida: modo (offline / rede local) e regras (Terra-média: Reinos)
--@ module = true

--[====[
terra-media/nova-partida
========================
Cria uma partida: sozinho contra a IA (offline, sem rede), com amigos na mesma rede (LAN) ou pela internet
(v0.16: código de convite), com as regras
da partida (duração, IA, reinos participantes). No lobby, o host usa a mesma tela para alterar as regras.

Uso:
    terra-media/nova-partida            -- pergunta o modo
    terra-media/nova-partida offline
    terra-media/nova-partida lan
    terra-media/nova-partida internet
]====]

local gui = require('gui')
local widgets = require('gui.widgets')
local texto = reqscript('internal/terra-media/texto')
local reinos = reqscript('internal/terra-media/reinos')
local regras = reqscript('internal/terra-media/regras')
local tema = reqscript('internal/terra-media/tema')
local idioma = reqscript('internal/terra-media/idioma')
local P = reqscript('internal/terra-media/protocolo')

local t = texto.t
local L = idioma.L

local function mp() return reqscript('internal/terra-media/multiplayer') end

local LARGURA = 92

JanelaRegras = defclass(JanelaRegras, tema.Janela)
JanelaRegras.ATTRS{
    frame = {w = LARGURA, h = 47},
    modo = 'offline',
    editar = false,             -- true: alterando as regras de uma sala já criada (lobby)
    regras_iniciais = DEFAULT_NIL,
    nome = '',
}

function JanelaRegras:init()
    self.r = regras.normalizar(self.regras_iniciais or regras.padrao(self.modo))
    self.r.modo = self.modo
    if self.modo == 'offline' then self.r.max_jogadores = 1 end
    self.frame_title = t(L(self.editar and 'regras.titulo_editar' or 'regras.titulo'))
    local lan = self.modo ~= 'offline'      -- em rede: rede local ou internet (v0.16)

    -- uma linha por regra: rótulo + botão que alterna o valor
    local function linha(y, rotulo, chave, valor, ao_mudar, visivel)
        return widgets.Panel{frame = {t = y, l = 0, r = 0, h = 1}, visible = visivel,
            subviews = {
                widgets.Label{frame = {t = 0, l = 0, w = 36}, text = {{text = t(L(rotulo)), pen = COLOR_GREY}}},
                tema.Botao{frame = {t = 0, l = 36, w = 36}, key = chave, label = valor, cor = COLOR_WHITE,
                           on_activate = function() ao_mudar() self:atualizar() end},
            }}
    end
    local cartoes = {}
    for i, id in ipairs(reinos.ORDEM) do
        cartoes[#cartoes + 1] = tema.CartaoReino{frame = {t = 0, l = (i - 1) * 20}, reino = id,
            rodape = function()
                local dentro = regras.participa(self.r, id)
                return {L(dentro and 'regras.participa' or 'regras.fora'), dentro and COLOR_LIGHTGREEN or COLOR_DARKGREY}
            end,
            ao_clicar = function(rid) self:alternar_reino(rid) end}
    end

    self:addviews{
        tema.Estandarte{frame = {t = 0, l = (LARGURA - 4 - 40) // 2}},
        widgets.WrappedLabel{frame = {t = 4, l = 0, r = 0}, text_pen = COLOR_GREY,
            text_to_wrap = t(L(({offline = 'regras.explica_offline', lan = 'regras.explica_lan',
                                 internet = 'regras.explica_internet'})[self.modo] or 'regras.explica_lan'))},
        tema.Secao{frame = {t = 8, l = 0, r = 0}, texto = L('regras.secao_regras')},
        linha(9, 'regras.rotulo_modo', nil, function() return L('regras.modo.' .. self.r.modo) end, function() end),
        linha(10, 'regras.rotulo_duracao', 'CUSTOM_D', function() return L('regras.anos', {n = self.r.anos}) end,
              function() self.r.anos = regras.proximo(regras.DURACOES, self.r.anos) end),
        linha(11, 'regras.rotulo_dificuldade', 'CUSTOM_F',
              function() return L('regras.dificuldade.' .. self.r.dificuldade) end,
              function() self.r.dificuldade = regras.proximo(regras.DIFICULDADES, self.r.dificuldade) end),
        linha(12, 'regras.rotulo_agressividade', 'CUSTOM_G',
              function() return L('regras.agressividade.' .. self.r.agressividade) end,
              function() self.r.agressividade = regras.proximo(regras.AGRESSIVIDADES, self.r.agressividade) end),
        linha(13, 'regras.rotulo_eventos', 'CUSTOM_E',
              function() return L('regras.eventos.' .. self.r.eventos) end,
              function() self.r.eventos = regras.proximo(regras.EVENTOS, self.r.eventos) end),
        linha(14, 'regras.rotulo_historicos', 'CUSTOM_H',
              function() return L(self.r.historicos and 'regras.historicos_sim' or 'regras.historicos_nao') end,
              function() self.r.historicos = not self.r.historicos end),
        linha(15, 'regras.rotulo_jogadores', 'CUSTOM_J', function() return tostring(self.r.max_jogadores) end,
              function()
                  local n = self.r.max_jogadores + 1
                  if n > math.min(regras.MAX_JOGADORES, #self.r.reinos) then n = 2 end
                  self.r.max_jogadores = n
              end, lan),
        -- v0.11: tecnologias, perfil dos pesos (VIT-04) e condições de vitória (VIT-05)
        linha(16, 'regras.rotulo_tecnologias', 'CUSTOM_T',
              function() return L(self.r.tecnologias and 'regras.tecnologias_sim' or 'regras.tecnologias_nao') end,
              function() self.r.tecnologias = not self.r.tecnologias end),
        linha(17, 'regras.rotulo_perfil', 'CUSTOM_W',
              function() return L('regras.perfil.' .. self.r.perfil) end,
              function()
                  local atual = regras.PESOS_PERFIL[self.r.perfil] and self.r.perfil or regras.PERFIS[#regras.PERFIS]
                  self.r.perfil = regras.proximo(regras.PERFIS, atual)
                  self.r = regras.normalizar(self.r)
                  if self.modo == 'offline' then self.r.max_jogadores = 1 end
              end),
        -- v0.12: batalha dentro do DF do defensor humano (GUE-07)
        linha(18, 'regras.rotulo_batalha', 'CUSTOM_B',
              function() return L(self.r.batalha_df == false and 'regras.batalha_estrategica' or 'regras.batalha_no_df') end,
              function() self.r.batalha_df = self.r.batalha_df == false end),
        widgets.Label{frame = {t = 19, l = 0, w = 36}, text = {{text = t(L('regras.rotulo_condicoes')), pen = COLOR_GREY}}},
        widgets.Panel{frame = {t = 19, l = 36, r = 0, h = 2}, subviews = self:botoes_condicoes()},
        widgets.Label{view_id = 'vitoria', frame = {t = 21, l = 0, r = 0, h = 3}, auto_height = false, text = ''},
        tema.Secao{frame = {t = 25, l = 0, r = 0}, texto = L('regras.secao_reinos')},
        widgets.Panel{frame = {t = 26, l = 6, r = 0, h = 8}, subviews = cartoes},
        widgets.Label{view_id = 'ia_info', frame = {t = 34, l = 0, r = 0, h = 2}, auto_height = false, text = ''},
        -- só ao criar uma partida em rede: porta
        widgets.EditField{view_id = 'porta', frame = {t = 37, l = 0, w = 30}, key = 'CUSTOM_ALT_P',
                          visible = lan and not self.editar,
                          label_text = t(L('sala.campo_porta')), text = tostring(P.PORTA_PADRAO)},
        widgets.Label{view_id = 'erro', frame = {t = 39, l = 0, r = 0, h = 1}, auto_height = false, text = ''},
        tema.Botao{frame = {b = 0, l = 0}, key = 'SELECT', cor = COLOR_YELLOW,
                   label = L(self.editar and 'regras.salvar' or (lan and 'regras.criar_lan' or 'regras.criar_offline')),
                   on_activate = function() self:confirmar() end},
        tema.Botao{frame = {b = 0, l = 34}, key = 'LEAVESCREEN', label = L('geral.cancelar'),
                   on_activate = function() self.parent_view:dismiss() end},
    }
    self:atualizar()
end

-- um botão por condição de vitória ("[x] Tempo"), lado a lado, quebrando a linha quando não cabe
function JanelaRegras:botoes_condicoes()
    local l, x, y = {}, 0, 0
    for _, c in ipairs(regras.CONDICOES) do
        local rot = L('regras.cond.' .. c)
        local w = #t(rot) + 6
        if x + w > LARGURA - 40 then x, y = 0, y + 1 end
        l[#l + 1] = tema.Botao{frame = {t = y, l = x, w = w},
            label = function() return (self.r.condicoes[c] and '[x] ' or '[ ] ') .. rot end,
            cor = function() return self.r.condicoes[c] and COLOR_WHITE or COLOR_DARKGREY end,
            on_activate = function()
                self.r.condicoes[c] = not self.r.condicoes[c]
                self.r = regras.normalizar(self.r)
                if self.modo == 'offline' then self.r.max_jogadores = 1 end
                self:atualizar()
            end}
        x = x + w + 1
    end
    return l
end

function JanelaRegras:alternar_reino(id)
    local lista = {}
    local dentro = regras.participa(self.r, id)
    for _, r in ipairs(self.r.reinos) do if r ~= id then lista[#lista + 1] = r end end
    if not dentro then lista[#lista + 1] = id end
    if #lista < 2 then
        tema.mensagem(L('regras.secao_reinos'), L('regras.min_reinos'), COLOR_YELLOW)
        return
    end
    self.r.reinos = lista
    self.r = regras.normalizar(self.r)
    if self.modo == 'offline' then self.r.max_jogadores = 1 end
    self:atualizar()
end

function JanelaRegras:atualizar()
    local pesos = {}
    for _, c in ipairs(regras.CATEGORIAS) do
        pesos[#pesos + 1] = L('placar.cat.' .. c) .. ' ' .. self.r.pesos[c] .. '%'
    end
    local tk = {}
    if self.r.condicoes.tempo then tk[#tk + 1] = {L('regras.vitoria_tempo', {n = self.r.anos}), COLOR_WHITE} tk[#tk + 1] = NEWLINE end
    -- 10 categorias não cabem numa linha: quebra por palavra na largura da janela
    local largura, linha_atual = LARGURA - 6, ''
    for palavra in L('regras.pesos', {lista = table.concat(pesos, ', ')}):gmatch('%S+') do
        if #linha_atual > 0 and #t(linha_atual) + 1 + #t(palavra) > largura then
            tk[#tk + 1] = {linha_atual, COLOR_DARKGREY}
            tk[#tk + 1] = NEWLINE
            linha_atual = palavra
        else
            linha_atual = #linha_atual > 0 and (linha_atual .. ' ' .. palavra) or palavra
        end
    end
    if #linha_atual > 0 then tk[#tk + 1] = {linha_atual, COLOR_DARKGREY} end
    self.subviews.vitoria:setText(tema.tokens(tk))
    local n = self.modo == 'offline' and (#self.r.reinos - 1) or self.r.max_jogadores
    self.subviews.ia_info:setText(tema.tokens({
        {L(self.modo == 'offline' and 'regras.ia_offline' or 'regras.ia_lan', {n = n}), COLOR_GREY}}))
end

function JanelaRegras:confirmar()
    local r = regras.normalizar(self.r)
    r.modo = self.modo
    if self.modo == 'offline' then r.max_jogadores = 1 end
    if self.editar then
        mp().definir_regras(r)
        self.parent_view:dismiss()
        return
    end
    local porta = tonumber(self.subviews.porta.text) or P.PORTA_PADRAO
    local ok, err = mp().criar_sala(porta, self.nome, r)
    if not ok then
        self.subviews.erro:setText({{text = t(idioma.ler(err)), pen = COLOR_RED}})
        return
    end
    self.parent_view:dismiss()
    dfhack.run_script('terra-media/sala')
end

TelaRegras = defclass(TelaRegras, gui.ZScreen)
TelaRegras.ATTRS{focus_path = 'terra-media/nova-partida', modo = 'offline', editar = false,
                 regras_iniciais = DEFAULT_NIL, nome = ''}

function TelaRegras:init()
    self:addviews{JanelaRegras{modo = self.modo, editar = self.editar, regras_iniciais = self.regras_iniciais,
                               nome = self.nome}}
end

function TelaRegras:onDismiss() view = nil end

-- abre a tela (usada pela sala)
function abrir(modo, opcoes)
    opcoes = opcoes or {}
    if view then view:dismiss() end
    view = TelaRegras{modo = modo, editar = opcoes.editar, regras_iniciais = opcoes.regras, nome = opcoes.nome or ''}:show()
    return view
end

if dfhack_flags.module then return end

local args = {...}
local modo = args[1]
if modo ~= 'offline' and modo ~= 'lan' and modo ~= 'internet' then modo = 'offline' end
abrir(modo)
