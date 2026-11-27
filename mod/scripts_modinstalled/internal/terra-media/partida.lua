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

local function M(k, p) return {k = k, p = p} end
local function R(id) return '@reino.' .. tostring(id) end

TICKS_POR_DIA = 1200
MAX_DIAS_POR_PASSO = 5          -- dias estratégicos processados por mensagem de relógio (o resto vem depois)
MAX_HISTORICO = 240             -- meses
MAX_LOG = 300
DIAS_CANCELAR_PROPOSTA = 56     -- a IA desiste de propostas sem resposta depois disso

function novo()
    return {inicio_tick = nil, tick = nil, dia = 0, modelos = {}, censos = {}, memorias = {}, historico = {},
            log = {}, renda_acum = {}, placar = nil, resultado = nil}
end

function normalizar(E)
    E = type(E) == 'table' and E or novo()
    for _, k in ipairs({'modelos', 'censos', 'memorias', 'historico', 'renda_acum'}) do
        E[k] = type(E[k]) == 'table' and E[k] or {}
    end
    E.log = type(E.log) == 'table' and E.log or {}
    E.dia = tonumber(E.dia) or 0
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

function reinos_ia(S)
    local l = {}
    for _, r in ipairs(participantes(S)) do if eh_ia(S, r) then l[#l + 1] = r end end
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
    return {eu = reino, dia = S.est.dia, modelo = S.est.modelos[reino], diplo = diplo.publico(S.diplo),
            reinos = reinos, mercados = mercados, territorios = S.territorios}
end

local function params(S)
    local dif, agr = regras.parametros_ia(S.regras)
    return {dif = dif, agr = agr}
end

-------------------------------------------------------------------------------
-- Decisões da IA passam pela API da sala
-------------------------------------------------------------------------------

-- executa uma ação de um agente. Itens que a IA manda saem do modelo ANTES (como um humano retira itens
-- da fortaleza antes de mandar a proposta). executar(reino, tipo, dados) -> lista de respostas da sala
local function agir(S, reino, acao, executar)
    local dados = acao.dados
    local m = S.est.modelos[reino]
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
        end
    end
end

-- a IA responde a uma proposta endereçada a ela (ou a um humano ausente: só diplomacia, IA-11)
function responder(S, p, executar)
    local reino = p.para
    local por_ausente = not S.est.modelos[reino]
    if por_ausente and (p.tipo == 'troca' or p.tipo == 'acordo') then return end   -- itens: só o dono decide
    local visao = {modelo = S.est.modelos[reino], diplo = S.diplo}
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
                    if S.diplo.acordos[id] then
                        local linhas, destino = diplo.parte_de(ac, lado)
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

local function renda_humanos(S)
    for _, r in ipairs(participantes(S)) do
        if not S.est.modelos[r] then
            local por_dia = simulacao.renda_territorio(r, S.territorios)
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
                                               renda = simulacao.renda_territorio(r, S.territorios)})
            for _, o in ipairs(oc) do
                if o.tipo == 'migrantes' or o.tipo == 'morte' then
                    registrar(S, {reino = r, acao = 'economia.' .. o.tipo, motivo = M('ia.motivo.' .. o.tipo, {n = o.n})})
                end
            end
        end
    end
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

function encerrar(S)
    local E = S.est
    E.placar = calcular_placar(S)
    E.resultado = {ranking = E.placar, vencedores = pontuacao.vencedores(E.placar), fim_tick = E.tick, dia = E.dia,
                   motivo = 'tempo'}
    S.fase = 'fim'
    local vs = {}
    for _, v in ipairs(E.resultado.vencedores) do vs[#vs + 1] = R(v) end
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

-- visão pública (snapshot): sem os modelos completos da IA
function publico(S)
    local E = S.est
    if not E then return nil end
    local fim_tick = E.inicio_tick and (E.inicio_tick + regras.duracao_ticks(S.regras)) or nil
    return {inicio_tick = E.inicio_tick, tick = E.tick, fim_tick = fim_tick, dia = E.dia, placar = E.placar,
            resultado = E.resultado}
end

function para_salvar(E)
    return E
end
