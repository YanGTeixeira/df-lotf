-- Exército (Terra-média: Reinos) — v0.9
--@ module = true

--[====[
terra-media/exercito
====================
Monta e despacha um exército contra um reino em guerra (GUE-01): inimigo, região de destino, objetivo, postura,
condição de recuo, suprimentos e quais soldados vão. Mostra os exércitos em campo e os relatórios das campanhas.
Só funciona numa partida em andamento, com a fortaleza aberta.
]====]

local gui = require('gui')
local widgets = require('gui.widgets')
local texto = reqscript('internal/terra-media/texto')
local reinos = reqscript('internal/terra-media/reinos')
local mapa = reqscript('internal/terra-media/mapa')
local diplo = reqscript('internal/terra-media/diplomacia')
local guerra = reqscript('internal/terra-media/guerra')
local adaptador = reqscript('internal/terra-media/df_adaptador')
local tema = reqscript('internal/terra-media/tema')
local idioma = reqscript('internal/terra-media/idioma')
local tropas_mod = reqscript('internal/terra-media/tropas')
local estruturas = reqscript('internal/terra-media/estruturas')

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

local FATORES_SUPRIMENTO = {1, 1.5, 2}

-- estruturas do mapa (v0.13): na expedição, o "alvo" é o id da estrutura
local function estruturas_publicas()
    local e = mp().estado()
    return (e and e.sala and e.sala.partida and e.sala.partida.estruturas_mapa) or {}
end
local function estrutura_por_id(id)
    for _, e in ipairs(estruturas_publicas()) do if e.id == id then return e end end
end
local function nome_estrutura(id)
    local e = estrutura_por_id(id)
    return e and L(estruturas.chave_nome(e)) or tostring(id)
end

-- quebra texto em linhas de até `largura` colunas (já convertido para a fonte do DF)
local function quebrar(s, largura, convertido)
    local linhas, atual = {}, ''
    for palavra in (convertido and s or t(s)):gmatch('%S+') do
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
local LARGURA = 104
local COL = 52               -- coluna da lista de soldados

-------------------------------------------------------------------------------
-- Janela principal
-------------------------------------------------------------------------------

JanelaExercito = defclass(JanelaExercito, tema.Janela)
JanelaExercito.ATTRS{frame = {w = LARGURA, h = 44}, resizable = true, objetivo_inicial = DEFAULT_NIL,
                     estrutura_inicial = DEFAULT_NIL}

local function proximo(lista, atual)
    if #lista == 0 then return nil end
    for i, v in ipairs(lista) do if v == atual then return lista[i % #lista + 1] end end
    return lista[1]
end

function JanelaExercito:init()
    self.frame_title = t(L('exercito.titulo'))
    self.escolhidos = {}       -- uid -> true
    self.objetivo, self.postura, self.recuo, self.fator = self.objetivo_inicial or 'saquear', 'equilibrada', 0.5, 1
    self.soldados = adaptador.listar_soldados()
    for _, s in ipairs(self.soldados) do
        s.forca = guerra.forca_soldado(s)
        if s.esquadrao and #self:tropas() < #self.soldados - 1 then self.escolhidos[s.id] = true end
    end
    local function linha_escolha(y, key, rotulo, fn_valor, ao_trocar)
        return tema.Botao{frame = {t = y, l = 0, w = COL - 2}, key = key,
                          label = function() return L(rotulo, {valor = fn_valor()}) end,
                          on_activate = function() ao_trocar() self:atualizar() end}
    end
    self:addviews{
        tema.Secao{frame = {t = 0, l = 0, w = COL - 2}, texto = L('exercito.ordens')},
        tema.Botao{frame = {t = 1, l = 0, w = COL - 2}, key = 'CUSTOM_I',
                   label = function()
                       local exp = self.objetivo == 'expedicao'
                       local v = self.alvo and (exp and nome_estrutura(self.alvo) or nome_reino(self.alvo))
                       return L(exp and 'exercito.estrutura' or 'exercito.inimigo', {valor = v or L('exercito.nenhum')})
                   end,
                   on_activate = function()
                       self.alvo = proximo(self:inimigos(), self.alvo) self.destino = nil
                       self.destino = self:regioes_alvo()[1]
                       self:atualizar()
                   end},
        linha_escolha(2, 'CUSTOM_D', 'exercito.destino',
            function() return self.destino and nome_regiao(self.destino) or L('exercito.nenhum') end,
            function() self.destino = proximo(self:regioes_alvo(), self.destino) end),
        linha_escolha(3, 'CUSTOM_O', 'exercito.objetivo',
            function() return L('guerra.objetivo.' .. self.objetivo) end,
            function()
                local antes = self:modo_alvo()
                self.objetivo = proximo(guerra.OBJETIVOS, self.objetivo)
                -- defender (reforço, GUE-12) troca a lista de alvos: eu e os aliados em vez dos inimigos;
                -- expedição (v0.13): as estruturas do mapa
                if antes ~= self:modo_alvo() then
                    self.alvo = self:inimigos()[1]
                    self.destino = self:regioes_alvo()[1]
                end
            end),
        linha_escolha(4, 'CUSTOM_P', 'exercito.postura',
            function() return L('exercito.postura.' .. self.postura) end,
            function() self.postura = proximo(guerra.ORDEM_POSTURAS, self.postura) end),
        linha_escolha(5, 'CUSTOM_R', 'exercito.recuo',
            function() return math.floor(self.recuo * 100) end,
            function() self.recuo = proximo(guerra.RECUOS, self.recuo) end),
        linha_escolha(6, 'CUSTOM_S', 'exercito.suprimentos',
            function() return L('exercito.fator.' .. tostring(self.fator):gsub('%.', '_')) end,
            function() self.fator = proximo(FATORES_SUPRIMENTO, self.fator) end),
        widgets.WrappedLabel{frame = {t = 8, l = 0, w = COL - 2, h = 4}, text_pen = COLOR_GREY,
                             text_to_wrap = function() return t(L('exercito.explica.' .. self.objetivo)) end},
        tema.Secao{frame = {t = 13, l = 0, w = COL - 2}, texto = L('exercito.estimativa')},
        widgets.Label{view_id = 'resumo', frame = {t = 14, l = 0, w = COL - 2, h = 11}, auto_height = false, text = ''},
        tema.Secao{frame = {t = 26, l = 0, w = COL - 2}, texto = L('exercito.em_campo')},
        widgets.Label{view_id = 'campo', frame = {t = 27, l = 0, w = COL - 2, b = 3}, auto_height = false, text = ''},

        tema.Secao{frame = {t = 0, l = COL, r = 0}, texto = L('exercito.soldados')},
        widgets.WrappedLabel{frame = {t = 1, l = COL, r = 0, h = 2}, text_pen = COLOR_GREY,
                             text_to_wrap = t(L('exercito.ajuda_lista'))},
        widgets.List{view_id = 'lista', frame = {t = 3, l = COL, r = 0, b = 3},
                     on_submit = function(_, c) if c and c.id then self:alternar(c.id) end end},

        tema.Botao{frame = {b = 0, l = 0}, key = 'CUSTOM_CTRL_E', label = L('exercito.marchar'), cor = COLOR_YELLOW,
                   enabled = function() return self:motivo_bloqueio() == nil end,
                   motivo = function() return self:motivo_bloqueio() end,
                   on_activate = function() self:marchar() end},
        tema.Botao{frame = {b = 0, l = 22}, key = 'CUSTOM_CTRL_R', label = L('exercito.relatorios'),
                   on_activate = function() TelaRelatorios{}:show() end},
        tema.Botao{frame = {b = 0, l = 44}, key = 'CUSTOM_A', label = L('exercito.todos'),
                   on_activate = function() self:marcar_todos() end},
        tema.Botao{frame = {b = 0, l = 62}, key = 'CUSTOM_CTRL_V', label = L('exercito.chamar_volta'),
                   enabled = function() return self:exercito_para_recuar() ~= nil end,
                   motivo = function() return L('exercito.nada_para_recuar') end,
                   on_activate = function() self:recuar() end},
        tema.Botao{frame = {b = 0, r = 0}, key = 'LEAVESCREEN', label = L('geral.fechar'),
                   on_activate = function() self.parent_view:dismiss() end},
    }
    self.alvo = self.estrutura_inicial or self:inimigos()[1]
    self.destino = self:regioes_alvo()[1]
    self.contador = 0
    self:atualizar()
end

function JanelaExercito:sala() return mp().estado().sala or {} end
function JanelaExercito:eu() local e = mp().estado() return e.eu and e.eu.reino end

function JanelaExercito:modo_alvo()
    return self.objetivo == 'defender' and 'aliados' or (self.objetivo == 'expedicao' and 'estruturas' or 'inimigos')
end

-- reinos em guerra comigo e ainda na partida (objetivo "defender": eu e os meus aliados; "expedicao": estruturas
-- intactas em região livre, minha, de aliado ou de inimigo)
function JanelaExercito:inimigos()
    local s, eu = self:sala(), self:eu()
    local derrotados = ((s.partida or {}).guerra or {}).derrotados or {}
    local l = {}
    if self.objetivo == 'expedicao' then
        for _, e in ipairs(estruturas_publicas()) do
            local dono = (s.territorios or {})[e.regiao]
            local rel = dono and dono ~= eu and diplo.relacao_publica(s.diplomacia, eu, dono) or {}
            if e.estado == 'intacta' and (not dono or dono == eu or rel.estado == 'guerra' or rel.alianca) then
                l[#l + 1] = e.id
            end
        end
        return l
    end
    if self.objetivo == 'defender' then
        if eu then l[1] = eu end
        for _, r in ipairs(reinos.ORDEM) do
            if r ~= eu and not derrotados[r] and diplo.relacao_publica(s.diplomacia, eu, r).alianca then l[#l + 1] = r end
        end
        return l
    end
    for _, r in ipairs(reinos.ORDEM) do
        if r ~= eu and not derrotados[r] and diplo.relacao_publica(s.diplomacia, eu, r).estado == 'guerra' then
            l[#l + 1] = r
        end
    end
    return l
end

-- meu exército em campo mais recente que ainda pode voltar (marcha, cerco ou guarnição)
function JanelaExercito:exercito_para_recuar()
    local eu = self:eu()
    local achado
    for _, ex in ipairs(((self:sala().partida or {}).guerra or {}).exercitos or {}) do
        if ex.reino == eu and (ex.fase == 'marcha' or ex.fase == 'cerco' or ex.fase == 'guarnicao') then achado = ex end
    end
    return achado
end

function JanelaExercito:recuar()
    local ex = self:exercito_para_recuar()
    if not ex then return end
    tema.confirmar(L('exercito.titulo'), L('exercito.confirmar_volta', {n = ex.n, regiao = nome_regiao(ex.destino)}),
        L('exercito.chamar_volta'), function()
            mp().recuar_exercito(ex.id)
            self:atualizar()
        end, COLOR_YELLOW)
end

-- regiões do inimigo escolhido, a capital primeiro
function JanelaExercito:regioes_alvo()
    if not self.alvo then return {} end
    if self.objetivo == 'expedicao' then
        local e = estrutura_por_id(self.alvo)
        return e and {e.regiao} or {}
    end
    local l = {}
    for regiao, dono in pairs(self:sala().territorios or {}) do
        if dono == self.alvo then l[#l + 1] = regiao end
    end
    local cap = mapa.capital(self.alvo)
    if self.objetivo == 'defender' and self.alvo == self:eu() then
        -- reforçar a própria capital não faz sentido: os soldados já estão lá
        for i = #l, 1, -1 do if l[i] == cap then table.remove(l, i) end end
    end
    table.sort(l, function(a, b)
        if (a == cap) ~= (b == cap) then return a == cap end
        return nome_regiao(a) < nome_regiao(b)
    end)
    return l
end

function JanelaExercito:alternar(id)
    self.escolhidos[id] = not self.escolhidos[id] or nil
    self:atualizar()
end

-- marca todos menos um (alguém fica cuidando da fortaleza); de novo desmarca
function JanelaExercito:marcar_todos()
    local marcados = #self:tropas()
    local limite = math.max(0, #self.soldados - 1)
    for i, s in ipairs(self.soldados) do self.escolhidos[s.id] = (marcados < limite and i <= limite) or nil end
    self:atualizar()
end

function JanelaExercito:tropas()
    local l, forca = {}, 0
    for _, s in ipairs(self.soldados) do
        if self.escolhidos[s.id] then
            l[#l + 1] = s.id
            forca = forca + s.forca
        end
    end
    return l, forca
end

-- motivo (texto) de não poder marchar, ou nil
function JanelaExercito:motivo_bloqueio()
    local s = self:sala()
    if s.fase ~= 'jogo' then return L('erro.so_partida') end
    if not self.alvo then
        return L(self.objetivo == 'defender' and 'exercito.sem_aliado'
                 or (self.objetivo == 'expedicao' and 'exercito.sem_estrutura' or 'exercito.sem_inimigo'))
    end
    if not self.destino then return L('erro.guerra.destino_invalido') end
    if #self:tropas() == 0 then return L('erro.guerra.sem_tropas') end
    if #self:tropas() >= adaptador.adultos_no_mapa() then return L('erro.guerra.fortaleza_vazia') end
    if not self.plano then return L('erro.guerra.sem_rota') end
end

function JanelaExercito:atualizar()
    local s, eu = self:sala(), self:eu()
    -- lista de soldados
    local escolhas = {}
    for _, sd in ipairs(self.soldados) do
        local sim = self.escolhidos[sd.id]
        local detalhes = L('exercito.soldado_detalhe', {forca = math.floor(sd.forca), hab = sd.habilidade,
            arma = sd.arma and L('exercito.com_arma') or L('exercito.sem_arma'), armadura = sd.armadura})
        -- o nome encurta para os detalhes caberem na largura da lista (4 do "[x] ", 1 da barra de rolagem)
        local det = ' ' .. t(detalhes)
        local cabe = math.max(10, LARGURA - 4 - COL - 1 - 4 - #det)
        escolhas[#escolhas + 1] = {
            id = sd.id,
            text = {{text = sim and '[x] ' or '[ ] ', pen = sim and COLOR_LIGHTGREEN or COLOR_DARKGREY},
                    {text = sd.nome:sub(1, cabe), pen = sd.esquadrao and COLOR_WHITE or COLOR_GREY},
                    {text = det, pen = COLOR_DARKGREY}},
        }
    end
    if #escolhas == 0 then escolhas[1] = {text = {{text = t(L('exercito.sem_soldados')), pen = COLOR_DARKGREY}}} end
    local lista = self.subviews.lista
    local i = lista:getSelected()
    lista:setChoices(escolhas)
    if i and i <= #escolhas then lista:setSelected(i) end


    -- estimativa
    local uids, forca = self:tropas()
    local tk = {}
    self.plano = nil
    if not self.alvo then
        for _, l in ipairs(quebrar(L(self.objetivo == 'defender' and 'exercito.sem_aliado'
                                     or (self.objetivo == 'expedicao' and 'exercito.sem_estrutura' or 'exercito.sem_inimigo')),
                                   COL - 3)) do
            tk[#tk + 1] = {text = l, pen = COLOR_YELLOW}
            tk[#tk + 1] = NEWLINE
        end
    elseif self.destino and self.objetivo == 'expedicao' then
        -- v0.13: os guardiões da estrutura, conhecidos pelos batedores
        local dia = (s.partida and s.partida.dia) or 0
        self.plano = guerra.suprimentos_necessarios(eu, math.max(1, #uids), self.destino, s.diplomacia or {},
                                                    s.territorios, dia)
        local e = estrutura_por_id(self.alvo) or {guardioes = 0, forca = 0}
        local pos = guerra.POSTURAS[self.postura]
        local meu = forca * pos.ataque
        local dele = (e.guardioes or 0) * (e.forca or 0)
        tk[#tk + 1] = {text = t(L('exercito.forca_nossa', {n = #uids, forca = num(math.floor(meu))})), pen = COLOR_WHITE}
        tk[#tk + 1] = NEWLINE
        tk[#tk + 1] = {text = t(L('exercito.guardioes', {n = e.guardioes or 0, forca = num(math.floor(dele))})),
                       pen = COLOR_WHITE}
        tk[#tk + 1] = NEWLINE
        local razao = dele > 0 and meu / dele or 99
        tk[#tk + 1] = {text = t(L(razao >= 1.6 and 'exercito.chance_boa' or (razao >= 1 and 'exercito.chance_incerta'
            or 'exercito.chance_ruim'))), pen = razao >= 1.6 and COLOR_LIGHTGREEN or (razao >= 1 and COLOR_YELLOW or COLOR_LIGHTRED)}
        tk[#tk + 1] = NEWLINE
        if self.plano then
            tk[#tk + 1] = {text = t(L('exercito.marcha', {ida = self.plano.ida, total = self.plano.dias})), pen = COLOR_GREY}
        else
            tk[#tk + 1] = {text = t(L('erro.guerra.sem_rota')), pen = COLOR_LIGHTRED}
        end
    elseif self.destino and self.objetivo == 'defender' then
        local dia = (s.partida and s.partida.dia) or 0
        self.plano = guerra.suprimentos_necessarios(eu, math.max(1, #uids), self.destino, s.diplomacia or {},
                                                    s.territorios, dia)
        tk[#tk + 1] = {text = t(L('exercito.reforco_info', {n = #uids, regiao = nome_regiao(self.destino),
                                                           dias = guerra.DIAS_REFORCO})), pen = COLOR_WHITE}
        tk[#tk + 1] = NEWLINE
        if self.plano then
            tk[#tk + 1] = {text = t(L('exercito.marcha', {ida = self.plano.ida, total = self.plano.dias})), pen = COLOR_GREY}
        else
            tk[#tk + 1] = {text = t(L('erro.guerra.sem_rota')), pen = COLOR_LIGHTRED}
        end
    elseif self.destino then
        local dia = (s.partida and s.partida.dia) or 0
        self.plano = guerra.suprimentos_necessarios(eu, math.max(1, #uids), self.destino, s.diplomacia or {},
                                                    s.territorios, dia)
        local bat = ((s.partida or {}).batedores or {})[self.alvo]
        local def = bat and guerra.defesa_da_regiao(self.alvo, bat, self.destino)
        local pos = guerra.POSTURAS[self.postura]
        local meu = forca * pos.ataque
        local dele = def and def.n * def.forca_media * def.mult or 0
        tk[#tk + 1] = {text = t(L('exercito.forca_nossa', {n = #uids, forca = num(math.floor(meu))})), pen = COLOR_WHITE}
        tk[#tk + 1] = NEWLINE
        if def then
            tk[#tk + 1] = {text = t(L('exercito.forca_deles', {n = def.n, forca = num(math.floor(dele))})), pen = COLOR_WHITE}
            tk[#tk + 1] = NEWLINE
            local razao = dele > 0 and meu / dele or 99
            local cor = razao >= 1.6 and COLOR_LIGHTGREEN or (razao >= 1 and COLOR_YELLOW or COLOR_LIGHTRED)
            tk[#tk + 1] = {text = t(L(razao >= 1.6 and 'exercito.chance_boa' or (razao >= 1 and 'exercito.chance_incerta'
                or 'exercito.chance_ruim'))), pen = cor}
            tk[#tk + 1] = NEWLINE
        end
        if self.plano then
            tk[#tk + 1] = {text = t(L('exercito.marcha', {ida = self.plano.ida, total = self.plano.dias})), pen = COLOR_GREY}
            tk[#tk + 1] = NEWLINE
            local caminho = {}
            for _, r in ipairs(self.plano.rota) do caminho[#caminho + 1] = nome_regiao(r) end
            for _, l in ipairs(quebrar(L('exercito.rota', {rota = table.concat(caminho, ' > ')}), COL - 3)) do
                tk[#tk + 1] = {text = l, pen = COLOR_DARKGREY}
                tk[#tk + 1] = NEWLINE
            end
            local def_reino = reinos.obter(eu) or {}
            if def_reino.nao_come then
                tk[#tk + 1] = {text = t(L('exercito.sem_suprimentos_precisa')), pen = COLOR_GREY}
            else
                tk[#tk + 1] = {text = t(L('exercito.leva', {comida = math.ceil(self.plano.alimentos * self.fator),
                    bebida = math.ceil(self.plano.bebida * self.fator)})), pen = COLOR_GREY}
            end
        else
            tk[#tk + 1] = {text = t(L('erro.guerra.sem_rota')), pen = COLOR_LIGHTRED}
        end
    end
    -- linha que não cabe na coluna quebra (nomes de regiões e textos em EN/PT têm larguras diferentes)
    local quebrado = {}
    for _, tok in ipairs(tk) do
        if type(tok) == 'table' and type(tok.text) == 'string' and #tok.text > COL - 3 then
            for j, l in ipairs(quebrar(tok.text, COL - 3, true)) do
                if j > 1 then quebrado[#quebrado + 1] = NEWLINE end
                quebrado[#quebrado + 1] = {text = l, pen = tok.pen}
            end
        else
            quebrado[#quebrado + 1] = tok
        end
    end
    self.subviews.resumo:setText(quebrado)

    -- exércitos em campo (e, no topo, as tropas do reino: RAC-10)
    local campo = {}
    local feitas = ((((s.partida or {}).tec or {})[eu]) or {}).feitas or {}
    for _, sit in ipairs(tropas_mod.situacao(eu, feitas)) do
        local tp = sit.tipo
        campo[#campo + 1] = {text = t(L('exercito.tropa', {nome = L('tropa.' .. tp.id .. '.nome')})),
                             pen = sit.liberada and COLOR_WHITE or COLOR_DARKGREY}
        campo[#campo + 1] = {text = t(' ' .. L(sit.liberada and 'exercito.tropa_liberada' or 'exercito.tropa_bloqueada')),
                             pen = sit.liberada and COLOR_LIGHTGREEN or COLOR_DARKGREY}
        campo[#campo + 1] = NEWLINE
        if not sit.liberada then
            campo[#campo + 1] = {text = t('  ' .. L('exercito.tropa_requer', {tec = L('tec.' .. tp.tecnologia .. '.nome')})),
                                 pen = COLOR_DARKGREY}
            campo[#campo + 1] = NEWLINE
        end
    end
    local n_tropas = #campo
    for _, ex in ipairs(((s.partida or {}).guerra or {}).exercitos or {}) do
        if ex.reino == eu or (ex.alvo and ex.alvo == eu) then
            campo[#campo + 1] = {text = t(nome_reino(ex.reino)), pen = tema.cor_reino(ex.reino)}
            campo[#campo + 1] = {text = t(' ' .. L('exercito.linha_campo', {regiao = nome_regiao(ex.destino),
                n = ex.n, fase = L('exercito.fase.' .. ex.fase), dias = ex.dias_restantes,
                objetivo = L('guerra.objetivo.' .. ex.objetivo)})), pen = ex.alvo == eu and COLOR_LIGHTRED or COLOR_GREY}
            campo[#campo + 1] = NEWLINE
        end
    end
    if #campo == n_tropas then campo[#campo + 1] = {text = t(L('exercito.nenhum_em_campo')), pen = COLOR_DARKGREY} end
    self.subviews.campo:setText(campo)
end

function JanelaExercito:marchar()
    local uids = self:tropas()
    local exp = self.objetivo == 'expedicao'
    local txt = exp and L('exercito.confirmar_expedicao', {n = #uids, regiao = nome_regiao(self.destino),
                                                          estrutura = nome_estrutura(self.alvo)})
        or L('exercito.confirmar', {n = #uids, regiao = nome_regiao(self.destino), reino = nome_reino(self.alvo),
                                    objetivo = L('guerra.objetivo.' .. self.objetivo)})
    tema.confirmar(L('exercito.titulo'), txt, L('exercito.marchar'), function()
        local ok, err = mp().formar_exercito({alvo = not exp and self.alvo or nil, destino = self.destino,
            objetivo = self.objetivo, estrutura = exp and self.alvo or nil,
            postura = self.postura, recuo = self.recuo, uids = uids, fator_suprimento = self.fator})
        if not ok then
            tema.mensagem(L('exercito.titulo'), ler(err), COLOR_LIGHTRED)
            return
        end
        self.parent_view:dismiss()
    end, COLOR_YELLOW)
end

function JanelaExercito:onRenderBody(dc)
    self.contador = self.contador + 1
    if self.contador % 120 == 0 then self:atualizar() end
    JanelaExercito.super.onRenderBody(self, dc)
end

-------------------------------------------------------------------------------
-- Relatórios das campanhas (GUE-11)
-------------------------------------------------------------------------------

JanelaRelatorios = defclass(JanelaRelatorios, tema.Janela)
JanelaRelatorios.ATTRS{frame = {w = 96, h = 40}, resizable = true}

function JanelaRelatorios:init()
    self.frame_title = t(L('relatorio.titulo'))
    mp().pedir_relatorios()
    self:addviews{
        widgets.List{view_id = 'lista', frame = {t = 0, l = 0, w = 36, b = 2},
                     on_select = function(_, c) self:mostrar(c and c.rel) end},
        widgets.Label{view_id = 'detalhe', frame = {t = 0, l = 38, r = 0, b = 2}, auto_height = false, text = ''},
        tema.Botao{frame = {b = 0, l = 0}, key = 'LEAVESCREEN', label = L('geral.fechar'),
                   on_activate = function() self.parent_view:dismiss() end},
    }
    self.contador = 0
    self:atualizar()
end

function JanelaRelatorios:atualizar()
    local lista = mp().relatorios() or {}
    local escolhas = {}
    for i = #lista, 1, -1 do
        local r = lista[i]
        local rotulo
        if r.defesa then
            rotulo = L('relatorio.item_defesa', {reino = nome_reino(r.atacante), regiao = nome_regiao(r.regiao)})
        elseif r.objetivo == 'expedicao' then
            rotulo = L('relatorio.item_expedicao', {regiao = nome_regiao(r.destino)})
        else
            rotulo = L('relatorio.item_ataque', {reino = nome_reino(r.alvo), regiao = nome_regiao(r.destino)})
        end
        local venceu = r.defesa and r.vitoria or (r.batalha and r.batalha.vitoria)
        escolhas[#escolhas + 1] = {text = {{text = t(rotulo):sub(1, 34), pen = venceu and COLOR_LIGHTGREEN or COLOR_YELLOW}},
                                   rel = r}
    end
    if #escolhas == 0 then escolhas[1] = {text = {{text = t(L('relatorio.vazio')), pen = COLOR_DARKGREY}}} end
    self.subviews.lista:setChoices(escolhas)
    self:mostrar(escolhas[1].rel)
end

function JanelaRelatorios:mostrar(r)
    local tk = {}
    local function linha(s, cor) tk[#tk + 1] = {text = t(s), pen = cor or COLOR_WHITE} tk[#tk + 1] = NEWLINE end
    if not r then self.subviews.detalhe:setText('') return end
    if r.defesa then
        linha(L('relatorio.defesa', {reino = nome_reino(r.atacante), regiao = nome_regiao(r.regiao)}))
        linha(L(r.vitoria and 'relatorio.repelimos' or 'relatorio.perdemos'), r.vitoria and COLOR_LIGHTGREEN or COLOR_LIGHTRED)
        linha(L('relatorio.baixas_defesa', {nossas = r.perdas, deles = r.perdas_inimigo, n = r.defensores}), COLOR_GREY)
        if r.no_df then linha(L('relatorio.no_df', {motivo = L('batalha_df.motivo.' .. tostring(r.motivo))}), COLOR_GREY) end
    else
        if r.objetivo == 'expedicao' then
            linha(L('relatorio.expedicao', {regiao = nome_regiao(r.destino)}))
            local a = r.achados
            if a and a.artefato then
                linha(L('relatorio.artefato', {artefato = L('artefato.' .. a.artefato .. '.nome')}), COLOR_LIGHTCYAN)
            end
        else
            linha(L('relatorio.ataque', {reino = nome_reino(r.alvo), regiao = nome_regiao(r.destino),
                                         objetivo = L('guerra.objetivo.' .. r.objetivo)}))
        end
        local b = r.batalha
        if b then
            linha(L(b.vitoria and 'relatorio.vencemos' or 'relatorio.recuamos', {rodadas = b.rodadas}),
                  b.vitoria and COLOR_LIGHTGREEN or COLOR_LIGHTRED)
            linha(L('relatorio.baixas', {nossas = b.perdas_a, deles = b.perdas_d, n = b.defensores}), COLOR_GREY)
            if b.no_df then linha(L('relatorio.no_df', {motivo = L('batalha_df.motivo.' .. tostring(b.motivo))}), COLOR_GREY) end
        else
            linha(L('relatorio.sem_batalha'), COLOR_GREY)
        end
        linha(L('relatorio.partiram', {n = r.partiu, voltaram = r.voltaram}))
        for motivo, n in pairs(r.perdas or {}) do
            linha('  ' .. L('relatorio.perda.' .. motivo, {n = n}), COLOR_GREY)
        end
        linha(L('relatorio.saque', {n = r.n_saque, valor = num(r.saque_valor)}), COLOR_YELLOW)
        tk[#tk + 1] = NEWLINE
        linha(L('relatorio.diario'), COLOR_LIGHTCYAN)
        for _, ev in ipairs(r.eventos or {}) do linha(L('relatorio.dia', {dia = ev.dia, texto = ler(ev.msg)}), COLOR_GREY) end
    end
    self.subviews.detalhe:setText(tk)
end

function JanelaRelatorios:onRenderBody(dc)
    self.contador = self.contador + 1
    if self.contador == 30 then self:atualizar() end   -- a resposta da sala chega depois de aberta
    JanelaRelatorios.super.onRenderBody(self, dc)
end

TelaRelatorios = defclass(TelaRelatorios, gui.ZScreen)
TelaRelatorios.ATTRS{focus_path = 'terra-media/relatorios'}
function TelaRelatorios:init() self:addviews{JanelaRelatorios{}} end

-------------------------------------------------------------------------------
-- Tela
-------------------------------------------------------------------------------

TelaExercito = defclass(TelaExercito, gui.ZScreen)
TelaExercito.ATTRS{focus_path = 'terra-media/exercito', objetivo = DEFAULT_NIL, estrutura = DEFAULT_NIL}
function TelaExercito:init()
    self:addviews{JanelaExercito{objetivo_inicial = self.objetivo, estrutura_inicial = self.estrutura}}
end
function TelaExercito:onDismiss() view = nil end

-- abre a tela já com objetivo/estrutura (o mapa chama para a expedição, v0.13)
function abrir(o)
    o = o or {}
    if view then view:dismiss() end
    view = TelaExercito{objetivo = o.objetivo, estrutura = o.estrutura}:show()
    return view
end

if dfhack_flags.module then return end
if not dfhack.isMapLoaded() then
    qerror(t(L('erro.carregue_fortaleza')))
end
view = view and view:raise() or TelaExercito{}:show()
