--@ module = true
-- Camada estratégica da partida, no host (D-15). PURO: opera sobre o estado da sala (S) e devolve avisos.
--
-- Relógio estratégico = o relógio do jogador humano conectado mais lento (offline: o do único jogador).
-- A cada dia desse relógio:
--   * a economia de cada reino da IA anda um dia (simulacao.lua), com a renda dos seus territórios;
--   * cada agente da IA decide (ia.lua) e as ações vão para a sala pela função `executar` — os MESMOS
--     handlers de um humano (IA-01);
--   * a IA cuida da diplomacia de quem está ausente (IA-11).
-- A cada mês (28 dias): histórico de todos os reinos (VIT-07), placar, parcelas dos acordos (DIP-04) e
-- renda de território dos humanos como itens de verdade (ECO-08).
-- Fim: quando o relógio estratégico passa da duração das regras, a partida encerra com o ranking (VIT-03).

local simulacao = reqscript('internal/terra-media/simulacao')
local ia = reqscript('internal/terra-media/ia')
local diplo = reqscript('internal/terra-media/diplomacia')
local regras = reqscript('internal/terra-media/regras')
local pontuacao = reqscript('internal/terra-media/pontuacao')
local mapa = reqscript('internal/terra-media/mapa')
local guerra = reqscript('internal/terra-media/guerra')

local function M(k, p) return {k = k, p = p} end
local function R(id) return '@reino.' .. tostring(id) end

TICKS_POR_DIA = 1200
MAX_DIAS_POR_PASSO = 5          -- dias estratégicos processados por mensagem de relógio (o resto vem depois)
MAX_HISTORICO = 240             -- meses
MAX_LOG = 300
DIAS_CANCELAR_PROPOSTA = 56     -- a IA desiste de propostas sem resposta depois disso

function novo()
    return {inicio_tick = nil, tick = nil, dia = 0, modelos = {}, censos = {}, memorias = {}, historico = {},
            log = {}, renda_acum = {}, placar = nil, resultado = nil, guerra = guerra.nova(), semente = 1}
end

function normalizar(E)
    E = type(E) == 'table' and E or novo()
    for _, k in ipairs({'modelos', 'censos', 'memorias', 'historico', 'renda_acum'}) do
        E[k] = type(E[k]) == 'table' and E[k] or {}
    end
    E.log = type(E.log) == 'table' and E.log or {}
    E.dia = tonumber(E.dia) or 0
    E.guerra = guerra.normalizar(E.guerra)
    E.semente = tonumber(E.semente) or 1
    for r, m in pairs(E.modelos) do E.modelos[r] = simulacao.normalizar(m, r) end
    return E
end

-------------------------------------------------------------------------------
-- Quem é quem
-------------------------------------------------------------------------------

-- reinos da partida (participantes das regras)
function participantes(S)
    return (S.regras and S.regras.reinos) or regras.REINOS_PADRAO
end

local function jogador_do_reino(S, reino)
    for _, j in pairs(S.jogadores) do if j.reino == reino then return j end end
end

-- reino da IA desde o início (sem jogador)
function eh_ia(S, reino)
    return regras.participa(S.regras, reino) and jogador_do_reino(S, reino) == nil
end

-- reino que perdeu a capital (GUE-13): fora da partida
function derrotado(S, reino)
    return S.est ~= nil and S.est.guerra ~= nil and S.est.guerra.derrotados[reino] ~= nil
end

function reinos_ia(S)
    local l = {}
    for _, r in ipairs(participantes(S)) do if eh_ia(S, r) and not derrotado(S, r) then l[#l + 1] = r end end
    return l
end

-- humano que saiu da partida (a IA cuida da diplomacia dele até voltar)
function ausente(S, reino)
    local j = jogador_do_reino(S, reino)
    return j ~= nil and not j.conectado
end

local function registrar(S, entrada)
    local E = S.est
    entrada.dia = entrada.dia or E.dia
    table.insert(E.log, entrada)
    while #E.log > MAX_LOG do table.remove(E.log, 1) end
end

-------------------------------------------------------------------------------
-- Início
-------------------------------------------------------------------------------

-- territórios iniciais só dos reinos que participam
function territorios_iniciais(S)
    local t = mapa.territorios_iniciais()
    for regiao, dono in pairs(t) do
        if not regras.participa(S.regras, dono) then t[regiao] = nil end
    end
    return t
end

-- a partida começou: cria o modelo de cada reino da IA
function iniciar(S)
    S.est = S.est or novo()
    for _, r in ipairs(reinos_ia(S)) do
        S.est.modelos[r] = S.est.modelos[r] or simulacao.novo_ia(r)
        S.est.memorias[r] = S.est.memorias[r] or {}
    end
end

-- relógio estratégico: o menor tick entre os humanos conectados; nil se algum ainda não tem fortaleza
function relogio(S)
    local menor, algum = nil, false
    for _, j in pairs(S.jogadores) do
        if j.conectado then
            algum = true
            if not j.tick then return nil end
            if not menor or j.tick < menor then menor = j.tick end
        end
    end
    return algum and menor or nil
end

-------------------------------------------------------------------------------
-- Visão e resumos
-------------------------------------------------------------------------------

-- resumo estratégico de qualquer reino (humano: último censo; IA: modelo)
function resumo_reino(S, reino)
    local m = S.est.modelos[reino]
    if m then return simulacao.resumo(m) end
    return S.est.censos[reino] or {populacao = {total = 0}, recursos = {}, indices = {}, riqueza = 0}
end

function calcular_placar(S)
    local por = {}
    for _, r in ipairs(participantes(S)) do
        por[r] = {resumo = resumo_reino(S, r), territorios = simulacao.regioes_do_reino(r, S.territorios)}
    end
    return pontuacao.calcular(por, S.regras and S.regras.pesos)
end

local function visao_para(S, reino)
    local reinos = {}
    for _, r in ipairs(participantes(S)) do
        local j = jogador_do_reino(S, r)
        reinos[r] = {humano = j ~= nil, ausente = j ~= nil and not j.conectado}
    end
    local mercados = {}
    for _, r in ipairs(participantes(S)) do
        if S.est.modelos[r] then mercados[r] = simulacao.mercado(S.est.modelos[r])
        else local j = jogador_do_reino(S, r) mercados[r] = j and j.mercado or {} end
    end
    local resumos = {}
    for _, r in ipairs(participantes(S)) do
        if r ~= reino and not derrotado(S, r) then resumos[r] = resumo_reino(S, r) end
    end
    return {eu = reino, dia = S.est.dia, modelo = S.est.modelos[reino], diplo = diplo.publico(S.diplo),
            reinos = reinos, mercados = mercados, territorios = S.territorios,
            guerra = guerra.publico(S.est.guerra), resumos = resumos, derrotados = S.est.guerra.derrotados}
end

local function params(S)
    local dif, agr = regras.parametros_ia(S.regras)
    return {dif = dif, agr = agr}
end

-------------------------------------------------------------------------------
-- Decisões da IA passam pela API da sala
-------------------------------------------------------------------------------

-- a IA forma um exército: soldados, equipamento e suprimentos saem do modelo (como saem da fortaleza de um humano)
function montar_exercito_ia(S, reino, m, d)
    if not m then return nil end
    local fs = guerra.forca_media(reino, m.pop, m.rec)
    local n = simulacao.tirar_soldados(m, d.n)
    if n < 1 then return nil end
    local armas = math.min(n, math.floor(m.rec.armas or 0))
    local armaduras = math.min(n, math.floor(m.rec.armaduras or 0))
    m.rec.armas, m.rec.armaduras = m.rec.armas - armas, m.rec.armaduras - armaduras
    local precisa = guerra.suprimentos_necessarios(reino, n, d.destino, S.diplo, S.territorios, S.est.dia)
        or {alimentos = 0, bebida = 0}
    local sup = {alimentos = math.min(precisa.alimentos, m.rec.alimentos), bebida = math.min(precisa.bebida, m.rec.bebida)}
    m.rec.alimentos, m.rec.bebida = m.rec.alimentos - sup.alimentos, m.rec.bebida - sup.bebida
    local tropas = {}
    for i = 1, n do tropas[i] = {forca = fs} end
    return {alvo = d.alvo, destino = d.destino, objetivo = d.objetivo, postura = d.postura, recuo = d.recuo,
            tropas = tropas, suprimentos = sup, equip = {armas = armas, armaduras = armaduras}}
end

-- executa uma ação de um agente. Itens que a IA manda saem do modelo ANTES (como um humano retira itens
-- da fortaleza antes de mandar a proposta). executar(reino, tipo, dados) -> lista de respostas da sala
local function agir(S, reino, acao, executar)
    local dados = acao.dados
    local m = S.est.modelos[reino]
    if acao.tipo == 'formar_exercito' then
        dados = montar_exercito_ia(S, reino, m, dados)
        if not dados then
            registrar(S, {reino = reino, acao = 'falhou', alvo = acao.alvo, motivo = M('ia.motivo.sem_soldados')})
            return
        end
    end
    if acao.tipo == 'propor' and dados.oferta_selecao then
        local itens = m and simulacao.retirar(m, dados.oferta_selecao)
        if not itens then
            registrar(S, {reino = reino, acao = 'falhou', alvo = acao.alvo, motivo = M('ia.motivo.sem_estoque')})
            return
        end
        dados = {para = dados.para, tipo = dados.tipo, oferta = itens, pedido = dados.pedido}
    end
    registrar(S, {reino = reino, acao = acao.tipo .. (dados.tipo and ('.' .. dados.tipo) or ''), alvo = acao.alvo,
                  motivo = acao.motivo})
    local respostas = executar(reino, acao.tipo, dados) or {}
    for _, r in ipairs(respostas) do
        if r.tipo == 'erro' then
            registrar(S, {reino = reino, acao = 'erro', alvo = acao.alvo, motivo = r.dados and r.dados.mensagem})
            if acao.tipo == 'formar_exercito' and m then
                -- a sala recusou: soldados, equipamento e suprimentos voltam ao modelo
                simulacao.devolver_soldados(m, #dados.tropas)
                m.rec.armas = m.rec.armas + dados.equip.armas
                m.rec.armaduras = m.rec.armaduras + dados.equip.armaduras
                m.rec.alimentos = m.rec.alimentos + dados.suprimentos.alimentos
                m.rec.bebida = m.rec.bebida + dados.suprimentos.bebida
            end
        end
    end
end

-- a IA responde a uma proposta endereçada a ela (ou a um humano ausente: só diplomacia, IA-11)
function responder(S, p, executar)
    local reino = p.para
    local por_ausente = not S.est.modelos[reino]
    -- itens, território e guerra: só o dono decide
    if por_ausente and not (p.tipo == 'paz' or p.tipo == 'alianca' or p.tipo == 'passagem') then return end
    local function poder(r) return r and guerra.poder(r, resumo_reino(S, r)) or 0 end
    local visao = {modelo = S.est.modelos[reino], diplo = S.diplo, territorios = S.territorios,
                   poder = {eu = poder(reino), de = poder(p.de), inimigo = poder(p.inimigo)}}
    local aceitar, motivo, selecao = ia.avaliar_proposta(visao, p, params(S))
    local itens
    if aceitar and p.tipo == 'troca' then
        itens = simulacao.retirar(S.est.modelos[reino], selecao)
        if not itens then aceitar, motivo = false, M('ia.motivo.sem_estoque') end
    end
    registrar(S, {reino = reino, acao = (aceitar and 'aceitou.' or 'recusou.') .. p.tipo, alvo = p.de, motivo = motivo,
                  ausente = por_ausente or nil})
    executar(reino, 'responder_proposta', {id = p.id, aceitar = aceitar, itens = itens})
    if not aceitar and S.est.memorias[p.de] then ia.lembrar_recusa(S.est.memorias[p.de], reino, p.tipo, S.est.dia) end
    return aceitar, motivo
end

-- caravana/devolução chegou a um reino da IA: os itens entram no estoque
function receber_evento(S, reino, ev)
    local m = S.est.modelos[reino]
    if m and ev.itens then simulacao.receber(m, ev.itens) end
end

-------------------------------------------------------------------------------
-- Mês: histórico, placar, acordos, renda
-------------------------------------------------------------------------------

local function acordos_do_mes(S, executar, avisos)
    for _, ac in pairs(S.diplo.acordos) do
        local id = ac.id
        ac.pendente = ac.pendente or {}
        local quem_falhou = next(ac.pendente)
        if quem_falhou then
            avisos[#avisos + 1] = diplo.quebrar_acordo(S.diplo, id, quem_falhou)
        elseif ausente(S, ac.de) or ausente(S, ac.para) then
            -- alguém fora da partida: o mês não conta (ninguém manda nada)
        else
            local fim = ac.enviado and diplo.mes_cumprido(S.diplo, id)
            if fim then
                avisos[#avisos + 1] = fim
            else
                ac.enviado = true
                for _, lado in ipairs({ac.de, ac.para}) do
                    local linhas, destino = diplo.parte_de(ac, lado)
                    if S.diplo.acordos[id] and #(linhas or {}) > 0 then   -- tributo: só um lado manda
                        local m = S.est.modelos[lado]
                        if m then
                            local itens = simulacao.retirar(m, linhas)
                            if itens then
                                registrar(S, {reino = lado, acao = 'acordo.parcela', alvo = destino,
                                              motivo = M('ia.motivo.acordo', {reino = R(destino)})})
                                executar(lado, 'enviar_caravana', {para = destino, itens = itens, acordo = id})
                            else
                                registrar(S, {reino = lado, acao = 'acordo.falhou', alvo = destino,
                                              motivo = M('ia.motivo.sem_estoque')})
                                avisos[#avisos + 1] = diplo.quebrar_acordo(S.diplo, id, lado)
                            end
                        else
                            -- humano: o cliente retira os itens da fortaleza e manda a caravana sozinho
                            ac.pendente[lado] = true
                            diplo.novo_evento(S.diplo, {tipo = 'parcela', de = lado, para = lado, chegada_tick = 0,
                                                        acordo = id, linhas = linhas, destino = destino})
                        end
                    end
                end
            end
        end
    end
end

-- regiões que rendem: sem as devastadas e as sitiadas (GUE-10, cerco)
function territorios_produtivos(S)
    local Gu, t = S.est.guerra, {}
    for regiao, dono in pairs(S.territorios or {}) do
        if not guerra.devastada(Gu, regiao, S.est.dia) and not guerra.sitiada(Gu, regiao) then t[regiao] = dono end
    end
    return t
end

local function renda_humanos(S)
    for _, r in ipairs(participantes(S)) do
        if not S.est.modelos[r] and not derrotado(S, r) then
            local por_dia = simulacao.renda_territorio(r, territorios_produtivos(S))
            local mes = {}
            for k, v in pairs(por_dia) do mes[k] = v * simulacao.DIAS_POR_MES end
            S.est.renda_acum[r] = S.est.renda_acum[r] or {}
            local itens = simulacao.itens_de_renda(mes, S.est.renda_acum[r])
            if #itens > 0 then
                diplo.novo_evento(S.diplo, {tipo = 'renda', de = r, para = r, chegada_tick = 0, itens = itens})
            end
        end
    end
end

local function mensal(S, executar, avisos)
    local E = S.est
    E.placar = calcular_placar(S)
    for _, l in ipairs(E.placar) do
        E.historico[l.reino] = E.historico[l.reino] or {}
        local h = E.historico[l.reino]
        h[#h + 1] = {mes = E.dia // simulacao.DIAS_POR_MES, pontos = l.total, pop = l.brutos.populacao,
                     riqueza = l.brutos.riqueza, territorio = l.brutos.territorio, militar = math.floor(l.brutos.militar)}
        while #h > MAX_HISTORICO do table.remove(h, 1) end
    end
    acordos_do_mes(S, executar, avisos)
    renda_humanos(S)
    politica_do_mes(S, avisos)
end

-------------------------------------------------------------------------------
-- Guerra (v0.9): exércitos andam, lutam e voltam; o resultado vale de verdade dos dois lados
-------------------------------------------------------------------------------

local function jogador_mercado(S, reino)
    local j = jogador_do_reino(S, reino)
    return j and j.mercado or {}
end

-- baixas num reino humano: o censo guardado já reflete a perda (até o próximo censo da fortaleza)
local function baixas_no_censo(S, reino, n)
    local c = S.est.censos[reino]
    if not (c and c.populacao) then return end
    local p = c.populacao
    local s = math.min(n, p.soldados or 0)
    p.soldados = (p.soldados or 0) - s
    p.total = math.max(0, (p.total or 0) - n)
end

-- volta do exército: sobreviventes, saque e sobras de suprimento chegam ao dono
local function exercito_voltou(S, ex, avisos)
    local Gu = S.est.guerra
    local m = S.est.modelos[ex.reino]
    if m then
        simulacao.devolver_soldados(m, #ex.tropas)
        simulacao.receber(m, ex.saque)
        m.rec.alimentos = m.rec.alimentos + ex.suprimentos.alimentos
        m.rec.bebida = m.rec.bebida + ex.suprimentos.bebida
        local eq = ex.equip or {}
        -- o equipamento dos mortos fica no campo
        local f = ex.n0 > 0 and #ex.tropas / ex.n0 or 0
        m.rec.armas = m.rec.armas + math.floor((eq.armas or 0) * f)
        m.rec.armaduras = m.rec.armaduras + math.floor((eq.armaduras or 0) * f)
    else
        local vivos, mortos = {}, {}
        for _, s in ipairs(ex.tropas) do if s.uid then vivos[#vivos + 1] = s.uid end end
        for _, s in ipairs(ex.mortos) do if s.uid then mortos[#mortos + 1] = {uid = s.uid, motivo = s.motivo} end end
        diplo.novo_evento(S.diplo, {tipo = 'retorno', de = ex.reino, para = ex.reino, chegada_tick = 0, exercito = ex.id,
                                    vivos = vivos, mortos = mortos, itens = ex.saque,
                                    sobras = {alimentos = math.floor(ex.suprimentos.alimentos),
                                              bebida = math.floor(ex.suprimentos.bebida)}})
    end
    guerra.guardar_relatorio(Gu, ex.reino, guerra.relatorio(ex))
    avisos[#avisos + 1] = {para = ex.reino, msg = M('guerra.aviso.voltou', {n = #ex.tropas, mortos = #ex.mortos,
                                                                              regiao = '@regiao.' .. ex.destino})}
end

local function saquear(S, ex, defensor, capacidade)
    local m = S.est.modelos[defensor]
    if m then
        local linhas = guerra.escolher_saque(simulacao.mercado(m), capacidade)
        local itens = #linhas > 0 and simulacao.retirar(m, linhas)
        if itens then guerra.adicionar_saque(ex, itens) end
    else
        -- humano: o cliente dele retira os itens de verdade e manda para o exército (saque_entregue)
        local linhas = guerra.escolher_saque(jogador_mercado(S, defensor), capacidade)
        if #linhas > 0 then
            diplo.novo_evento(S.diplo, {tipo = 'saque', de = ex.reino, para = defensor, chegada_tick = 0,
                                        exercito = ex.id, linhas = linhas})
        end
    end
end

local function aplicar_guerra(S, a, avisos)
    local Gu = S.est.guerra
    if a.tipo == 'evento' then
        avisos[#avisos + 1] = {para = a.ex.reino, msg = a.msg}
    elseif a.tipo == 'batalha' then
        avisos[#avisos + 1] = a.msg
        local kd = a.res.perdas_d
        local m = S.est.modelos[a.defensor]
        if kd > 0 then
            if m then
                simulacao.baixas(m, kd)
            else
                baixas_no_censo(S, a.defensor, kd)
                diplo.novo_evento(S.diplo, {tipo = 'baixas', de = a.ex.reino, para = a.defensor, chegada_tick = 0,
                                            n = kd, exercito = a.ex.id})
            end
        end
        guerra.guardar_relatorio(Gu, a.defensor, {defesa = true, atacante = a.ex.reino, regiao = a.regiao,
            vitoria = not a.res.vitoria, perdas = kd, perdas_inimigo = a.res.perdas_a, defensores = a.defesa.n,
            dia = S.est.dia, objetivo = a.ex.objetivo})
    elseif a.tipo == 'saquear' then
        saquear(S, a.ex, a.defensor, a.capacidade)
    elseif a.tipo == 'conquista' or a.tipo == 'eliminado' or a.tipo == 'devastada' then
        avisos[#avisos + 1] = a.msg
        S.territorios_mudaram = true
        if a.tipo == 'eliminado' then
            registrar(S, {reino = a.reino, acao = 'eliminado', alvo = a.por, motivo = a.msg})
        end
    elseif a.tipo == 'voltou' then
        exercito_voltou(S, a.ex, avisos)
    end
end

-- cessão de região por tratado ou ultimato (DIP-05/06)
function ceder_regiao(S, c)
    if not (c and c.regiao and S.territorios[c.regiao] == c.de) then return false end
    S.territorios[c.regiao] = c.para
    S.territorios_mudaram = true
    return true
end

-- ultimatos sem resposta no prazo viram guerra (DIP-05); o prazo não corre para quem está fora da partida
function ultimatos_vencidos(S, avisos)
    local ids = {}
    for id, p in pairs(S.diplo.propostas) do
        if p.tipo == 'ultimato' and p.dia and S.est.dia - p.dia >= diplo.PRAZO_ULTIMATO and not ausente(S, p.para) then
            ids[#ids + 1] = id
        end
    end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local res = diplo.responder(S.diplo, id, S.diplo.propostas[id].para, false)
        if res and res.noticia then avisos[#avisos + 1] = res.noticia end
    end
end

function guerra_dia(S, avisos)
    local E = S.est
    local Gu = E.guerra
    local ctx = {diplo = S.diplo, territorios = S.territorios, dia = E.dia,
                 defesa = function(reino, regiao)
                     return guerra.defesa_da_regiao(reino, resumo_reino(S, reino), regiao)
                 end}
    local ids = {}
    for id in pairs(Gu.exercitos) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local ex = Gu.exercitos[id]
        for _, a in ipairs(guerra.passo_dia(Gu, ex, ctx)) do aplicar_guerra(S, a, avisos) end
        if ex.fase == 'fim' then Gu.exercitos[id] = nil end
    end
    -- conquista total (VIT-02)
    local cond = (S.regras and S.regras.condicoes) or {}
    if cond.conquista ~= false then
        local v = guerra.vencedor_por_conquista(Gu, participantes(S),
            function(r) return diplo.suserano_de(S.diplo, r) end)
        if v then avisos[#avisos + 1] = encerrar(S, 'conquista', v) end
    end
end

-- sorteio da partida (revoltas): determinístico pelo estado salvo
local function sorte(E)
    E.semente = (E.semente * 1103515245 + 12345) % 2147483648
    return E.semente / 2147483648
end

-- consequências políticas (DIP-10): revoltas em regiões recém-conquistadas; aliados abandonam quem tem má fama
function politica_do_mes(S, avisos)
    local E = S.est
    for _, r in ipairs(guerra.revoltas(E.guerra, S.diplo, S.territorios, E.dia, function() return sorte(E) end)) do
        S.territorios_mudaram = true
        avisos[#avisos + 1] = M('guerra.noticia.revolta', {regiao = '@regiao.' .. r.regiao, de = R(r.de),
            para = r.volta_para and R(r.volta_para) or '@guerra.livre'})
    end
    for _, r in ipairs(participantes(S)) do
        if diplo.reputacao(S.diplo, r) < guerra.REPUTACAO_ABANDONO then
            for _, o in ipairs(participantes(S)) do
                if o ~= r and diplo.aliados(S.diplo, r, o) then
                    diplo.abandonar_alianca(S.diplo, o, r)
                    avisos[#avisos + 1] = M('guerra.noticia.abandono', {a = R(o), b = R(r)})
                end
            end
        end
    end
end

-------------------------------------------------------------------------------
-- Dia estratégico
-------------------------------------------------------------------------------

local function dia(S, executar, avisos)
    local E = S.est
    local dif = regras.parametros_ia(S.regras)
    E.dia = E.dia + 1
    E.tick = E.tick + TICKS_POR_DIA
    for _, r in ipairs(reinos_ia(S)) do
        local m = E.modelos[r]
        if m then
            local oc = simulacao.passo_dia(m, {eficiencia = dif.eficiencia,
                                               renda = simulacao.renda_territorio(r, territorios_produtivos(S))})
            for _, o in ipairs(oc) do
                if o.tipo == 'migrantes' or o.tipo == 'morte' then
                    registrar(S, {reino = r, acao = 'economia.' .. o.tipo, motivo = M('ia.motivo.' .. o.tipo, {n = o.n})})
                end
            end
        end
    end
    guerra_dia(S, avisos)
    if S.fase == 'fim' then return end
    ultimatos_vencidos(S, avisos)
    -- propostas da IA esquecidas pelo destinatário: desiste (os itens voltam)
    for _, p in pairs(S.diplo.propostas) do
        if E.modelos[p.de] and p.tick and E.tick - p.tick > DIAS_CANCELAR_PROPOSTA * TICKS_POR_DIA then
            registrar(S, {reino = p.de, acao = 'cancelou.' .. p.tipo, alvo = p.para, motivo = M('ia.motivo.sem_resposta')})
            executar(p.de, 'cancelar_proposta', {id = p.id})
        end
    end
    -- humanos ausentes: a IA responde à diplomacia por eles
    local pendentes = {}
    for _, p in pairs(S.diplo.propostas) do if ausente(S, p.para) then pendentes[#pendentes + 1] = p end end
    table.sort(pendentes, function(a, b) return a.id < b.id end)
    for _, p in ipairs(pendentes) do responder(S, p, executar) end
    -- agentes
    local prm = params(S)
    for i, r in ipairs(reinos_ia(S)) do
        local mem = E.memorias[r] or {}
        E.memorias[r] = mem
        -- espalha as reavaliações pelos dias (cada reino num dia diferente)
        if mem.proxima == nil then mem.proxima = E.dia + i * 3 end
        local acoes, log = ia.decidir(visao_para(S, r), mem, prm)
        for _, l in ipairs(log) do registrar(S, l) end
        for _, a in ipairs(acoes) do agir(S, r, a, executar) end
    end
    if E.dia % simulacao.DIAS_POR_MES == 0 then mensal(S, executar, avisos) end
end

-- fim por tempo?
function tempo_esgotado(S)
    local E = S.est
    if not (E and E.inicio_tick and E.tick) then return false end
    if S.regras and S.regras.condicoes and S.regras.condicoes.tempo == false then return false end
    return E.tick - E.inicio_tick >= regras.duracao_ticks(S.regras)
end

function encerrar(S, motivo, vencedor)
    local E = S.est
    E.placar = calcular_placar(S)
    E.resultado = {ranking = E.placar, vencedores = vencedor and {vencedor} or pontuacao.vencedores(E.placar),
                   fim_tick = E.tick, dia = E.dia, motivo = motivo or 'tempo'}
    S.fase = 'fim'
    local vs = {}
    for _, v in ipairs(E.resultado.vencedores) do vs[#vs + 1] = R(v) end
    if motivo == 'conquista' then return M('aviso.fim_conquista', {reino = vs[1] or '?'}) end
    return M('aviso.fim_partida', {reino = vs[1] or '?', n = #vs})
end

-- avança o relógio estratégico até o relógio dos humanos (no máximo MAX_DIAS_POR_PASSO dias por chamada).
-- tick_forcado: usa esse relógio (simulação só com IAs, testes). Retorna lista de avisos (mensagens).
function avancar(S, executar, tick_forcado, max_dias)
    if S.fase ~= 'jogo' then return {} end
    S.est = S.est or novo()
    local E = S.est
    local tick = tick_forcado or relogio(S)
    if not tick then return {} end
    local avisos = {}
    if not E.inicio_tick then
        -- todos os conectados já estão na fortaleza: a contagem do tempo da partida começa agora
        E.inicio_tick, E.tick = tick, tick
        iniciar(S)
        E.placar = calcular_placar(S)
        avisos[#avisos + 1] = M('aviso.relogio_partida', {anos = (S.regras or {}).anos or 5})
        return avisos
    end
    local n = 0
    while E.tick + TICKS_POR_DIA <= tick and n < (max_dias or MAX_DIAS_POR_PASSO) do
        dia(S, executar, avisos)
        n = n + 1
        if tempo_esgotado(S) then
            avisos[#avisos + 1] = encerrar(S)
            break
        end
    end
    return avisos
end

-- o que os batedores sabem de cada reino (para estimar a defesa antes de atacar): soldados, adultos e equipamento
function batedores(S)
    local b = {}
    for _, r in ipairs(participantes(S)) do
        if not derrotado(S, r) then
            local res = resumo_reino(S, r)
            local p, rec = res.populacao or {}, res.recursos or {}
            b[r] = {populacao = {soldados = p.soldados or 0, total = p.total or 0, criancas = p.criancas or 0},
                    recursos = {armas = rec.armas or 0, armaduras = rec.armaduras or 0}}
        end
    end
    return b
end

-- visão pública (snapshot): sem os modelos completos da IA
function publico(S)
    local E = S.est
    if not E then return nil end
    local fim_tick = E.inicio_tick and (E.inicio_tick + regras.duracao_ticks(S.regras)) or nil
    return {inicio_tick = E.inicio_tick, tick = E.tick, fim_tick = fim_tick, dia = E.dia, placar = E.placar,
            resultado = E.resultado, guerra = guerra.publico(E.guerra), batedores = batedores(S)}
end

function para_salvar(E)
    return E
end
