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
local racas = reqscript('internal/terra-media/racas')
local eventos = reqscript('internal/terra-media/eventos')
local tecnologias = reqscript('internal/terra-media/tecnologias')
local censo = reqscript('internal/terra-media/censo')
local reinos_mod = reqscript('internal/terra-media/reinos')
local batalha_df = reqscript('internal/terra-media/batalha_df')
local tropas_mod = reqscript('internal/terra-media/tropas')
local itens = reqscript('internal/terra-media/itens')
local estruturas = reqscript('internal/terra-media/estruturas')

local function M(k, p) return {k = k, p = p} end
local function R(id) return '@reino.' .. tostring(id) end

TICKS_POR_DIA = 1200
MAX_DIAS_POR_PASSO = 5          -- dias estratégicos processados por mensagem de relógio (o resto vem depois)
MAX_HISTORICO = 240             -- meses
MAX_LOG = 300
DIAS_CANCELAR_PROPOSTA = 56     -- a IA desiste de propostas sem resposta depois disso
-- v0.11
OCUPAR_CUSTO = {alimentos = 30, madeira = 20, pedra = 10}   -- colonos levam suprimentos para a região livre (IA-07)
DIAS_OCUPAR_MIN = 3
FRACAO_DOMINACAO = 0.5          -- dominação militar: metade das regiões do mapa...
DIAS_DOMINACAO = 84             -- ...mantida por 3 meses (VIT-05; v0.17: eram 2, dá tempo de reagir)
RAZAO_ECONOMICA = 2.5           -- superioridade econômica: riqueza 2,5× a do segundo...
RIQUEZA_ECONOMICA = 150000      -- ...e acima deste valor...
MESES_ECONOMICA = 6             -- ...por 6 meses seguidos

function novo()
    return {inicio_tick = nil, tick = nil, dia = 0, modelos = {}, censos = {}, memorias = {}, historico = {},
            log = {}, renda_acum = {}, placar = nil, resultado = nil, guerra = guerra.nova(), semente = 1,
            -- v0.10: bem-estar por reino, efeitos temporários, memória de guerra, eventos e históricos feitos
            bem = {}, efeitos = {}, memoria = {}, acontecimentos = {}, historicos = {}, semente_ev = 7,
            -- v0.11: pesquisa por reino, ocupações em andamento, estatísticas, feitos e contagem das vitórias
            tec = {}, ocupacoes = {}, estat = {}, feitos = {}, vitoria = {},
            -- v0.13: estruturas do mapa (geradas no início) e registro dos artefatos únicos
            estruturas = nil, artefatos = itens.novo_registro(), semente_est = 11}
end

function normalizar(E)
    E = type(E) == 'table' and E or novo()
    for _, k in ipairs({'modelos', 'censos', 'memorias', 'historico', 'renda_acum', 'bem', 'efeitos', 'memoria',
                        'acontecimentos', 'historicos', 'tec', 'ocupacoes', 'estat', 'feitos', 'vitoria'}) do
        E[k] = type(E[k]) == 'table' and E[k] or {}
    end
    E.log = type(E.log) == 'table' and E.log or {}
    E.dia = tonumber(E.dia) or 0
    E.guerra = guerra.normalizar(E.guerra)
    E.semente = tonumber(E.semente) or 1
    E.semente_ev = tonumber(E.semente_ev) or 7
    for r, m in pairs(E.modelos) do E.modelos[r] = simulacao.normalizar(m, r) end
    for r, t in pairs(E.tec) do E.tec[r] = tecnologias.normalizar_estado(t) end
    E.artefatos = itens.normalizar_registro(E.artefatos)
    if E.estruturas then E.estruturas = estruturas.normalizar(E.estruturas) end
    E.semente_est = tonumber(E.semente_est) or 11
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
    for _, r in ipairs(participantes(S)) do
        S.est.tec[r] = S.est.tec[r] or tecnologias.novo_estado()
        S.est.estat[r] = S.est.estat[r] or {}
        S.est.feitos[r] = S.est.feitos[r] or {}
    end
    garantir_estruturas(S)
end

-- estruturas do mapa (v0.13): geradas uma vez por partida (também em partidas salvas antes da v0.13)
function garantir_estruturas(S)
    local E = S.est
    if E.estruturas then return E.estruturas end
    local capitais = {}
    for r in pairs(mapa.TERRITORIOS_INICIAIS) do capitais[mapa.capital(r)] = true end
    E.semente_est = ((tonumber(E.inicio_tick) or 0) + (tonumber(E.semente) or 1) * 7919) % 2147483648
    E.estruturas = estruturas.gerar(E.semente_est, capitais)
    return E.estruturas
end

-------------------------------------------------------------------------------
-- Tecnologias e estruturas (v0.11)
-------------------------------------------------------------------------------

function tecnologias_ativas(S)
    return not (S.regras and S.regras.tecnologias == false)
end

function estado_tec(S, reino)
    S.est.tec[reino] = S.est.tec[reino] or tecnologias.novo_estado()
    return S.est.tec[reino]
end

-- estruturas do reino: IA = obras do modelo; humano = prédios contados na fortaleza (censo)
function estruturas_de(S, reino)
    local m = S.est.modelos[reino]
    if m then return m.estruturas or {} end
    local c = S.est.censos[reino]
    return (c and c.estruturas) or {}
end

-- bônus das tecnologias, da especialização e das estruturas (o MESMO cálculo para humano e IA)
function bonus_de(S, reino)
    if not (S.est and reino) then return {} end
    local t = tecnologias_ativas(S) and S.est.tec[reino] or nil
    local b = tecnologias.bonus(t, estruturas_de(S, reino))
    -- v0.13: estruturas do mapa que o reino controla e artefatos que ele tem
    local function somar(x) for k, v in pairs(x or {}) do b[k] = (b[k] or 0) + (tonumber(v) or 0) end end
    if S.est.estruturas then somar(estruturas.bonus(S.est.estruturas, reino, S.territorios)) end
    if S.est.artefatos then somar(itens.bonus(S.est.artefatos, reino, S.est.dia)) end
    return b
end

local function estat(S, reino)
    S.est.estat[reino] = S.est.estat[reino] or {}
    return S.est.estat[reino]
end

local function somar_estat(S, reino, campo, n)
    if not reino then return end
    local e = estat(S, reino)
    e[campo] = (e[campo] or 0) + (n or 1)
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
    local c = S.est.censos[reino]
    if not c then return {populacao = {total = 0}, recursos = {}, indices = {}, riqueza = 0} end
    -- humano: índices recalculados com os bônus de tecnologia (o cliente manda só os modificadores do povo)
    if c.populacao and c.recursos then
        c.indices = censo.calcular_indices(c.populacao, c.recursos, reinos_mod.obter(reino), bonus_de(S, reino))
    end
    return c
end

-- números de cada reino para a pontuação completa (VIT-03)
function dados_placar(S, r)
    local e = S.est.estat[r] or {}
    local b = S.est.bem[r]
    local c = S.est.censos[r] or {}
    return {resumo = resumo_reino(S, r), territorios = simulacao.regioes_do_reino(r, S.territorios),
            tecnologia = tecnologias.pontos(S.est.tec[r]),
            estruturas = tecnologias.contar_estruturas(estruturas_de(S, r))
                         + (S.est.estruturas and estruturas.contar(S.est.estruturas, r) or 0),
            -- v0.17: colonizar (ocupadas) já conta em território; aqui só o que se ganha lutando
            conquistas = (e.regioes_conquistadas or 0) * 2 + (e.batalhas_v or 0) + (e.defesas_v or 0),
            artefatos = (e.artefatos or 0) + (tonumber(c.artefatos) or 0) + itens.pontos(S.est.artefatos, r),
            estabilidade = b and ((b.felicidade or 0) + (b.moral or 0)) / 2 or 0}
end

function calcular_placar(S)
    local por = {}
    for _, r in ipairs(participantes(S)) do por[r] = dados_placar(S, r) end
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
    local resumos, poderes, bonus_outros = {}, {}, {}
    for _, r in ipairs(participantes(S)) do
        if not derrotado(S, r) then
            local b = bonus_de(S, r)
            if r ~= reino then resumos[r] = resumo_reino(S, r) bonus_outros[r] = b end
            poderes[r] = guerra.poder(r, resumo_reino(S, r), b)
        end
    end
    local ocupando = 0
    for _, o in pairs(S.est.ocupacoes) do if o.reino == reino then ocupando = ocupando + 1 end end
    return {eu = reino, dia = S.est.dia, modelo = S.est.modelos[reino], diplo = diplo.publico(S.diplo),
            reinos = reinos, mercados = mercados, territorios = S.territorios,
            guerra = guerra.publico(S.est.guerra), resumos = resumos, derrotados = S.est.guerra.derrotados,
            -- v0.11
            tec = tecnologias_ativas(S) and estado_tec(S, reino) or nil, bonus = bonus_de(S, reino),
            bonus_outros = bonus_outros, poderes = poderes, placar = S.est.placar,
            ocupaveis = ocupaveis(S, reino), ocupando = ocupando, custo_ocupar = OCUPAR_CUSTO,
            -- v0.17: fronteiras (D-53)
            regioes = simulacao.regioes_do_reino(reino, S.territorios), limite_regioes = limite_regioes(S, reino),
            ameaca = ameaca_vitoria(S)}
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
            estrutura = d.estrutura, tropas = tropas, suprimentos = sup, equip = {armas = armas, armaduras = armaduras}}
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
    local paga = acao.tipo == 'pesquisar' or acao.tipo == 'ocupar' or acao.tipo == 'reconstruir'
    if paga then
        -- paga com itens de verdade, como um humano (os itens são consumidos pela pesquisa / pelos colonos / pela obra)
        local custo = acao.tipo == 'pesquisar' and tecnologias.custo(dados.tec, estado_tec(S, reino).esp)
            or acao.tipo == 'reconstruir' and estruturas.custo_reconstrucao(garantir_estruturas(S)[dados.estrutura])
            or OCUPAR_CUSTO
        local itens = m and simulacao.itens_do_custo(m, custo)
        if not itens then
            registrar(S, {reino = reino, acao = 'falhou', alvo = acao.alvo, motivo = M('ia.motivo.sem_estoque')})
            return
        end
        dados = {tec = dados.tec, regiao = dados.regiao, estrutura = dados.estrutura, itens = itens}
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
            if paga and m then simulacao.receber(m, dados.itens) end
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
            local por_dia = renda_do_reino(S, r)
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
                     riqueza = l.brutos.riqueza, territorio = l.brutos.territorio, militar = math.floor(l.brutos.militar),
                     tec = l.brutos.tecnologia}
        while #h > MAX_HISTORICO do table.remove(h, 1) end
    end
    acordos_do_mes(S, executar, avisos)
    renda_humanos(S)
    estatisticas_do_mes(S, avisos)
    economica_do_mes(S, avisos)
    if S.fase == 'fim' then return end
    politica_do_mes(S, avisos)
    eventos_do_mes(S, executar, avisos)
    estruturas_do_mes(S, executar, avisos)
end

-------------------------------------------------------------------------------
-- Guerra (v0.9): exércitos andam, lutam e voltam; o resultado vale de verdade dos dois lados
-------------------------------------------------------------------------------

local function jogador_mercado(S, reino)
    local j = jogador_do_reino(S, reino)
    return j and j.mercado or {}
end

ESTRUTURAS_DESTRUIDAS = 3        -- prédios destruídos no DF quando a capital de um humano é devastada (GUE-10)

-- baixas num reino humano: o censo guardado já reflete a perda (até o próximo censo da fortaleza)
local function baixas_no_censo(S, reino, n)
    local c = S.est.censos[reino]
    if not (c and c.populacao) then return end
    local p = c.populacao
    local s = math.min(n, p.soldados or 0)
    p.soldados = (p.soldados or 0) - s
    p.total = math.max(0, (p.total or 0) - n)
end

-- defesa da região: guarnição do dono (com moral e tecnologia) + exércitos aliados guarnecendo (GUE-12)
function defesa_com_reforcos(S, reino, regiao, atacante)
    local d = guerra.defesa_da_regiao(reino, resumo_reino(S, reino), regiao, moral(S, reino), bonus_de(S, reino))
    -- v0.13: torres e fortalezas da região (MUN-08) e artefatos contra o povo do atacante (Glamdring)
    local extra = (S.est.estruturas and estruturas.defesa_regiao(S.est.estruturas, regiao, reino) or 0)
                  + (atacante and itens.bonus_contra(S.est.artefatos, reino, atacante) or 0)
    d.mult = d.mult * (1 + extra)
    local rf = guerra.reforcos(S.est.guerra, regiao)
    if #rf == 0 then return d end
    local total = d.n * d.forca_media
    d.reforcos = {}
    for _, ex in ipairs(rf) do
        total = total + guerra.forca_exercito(ex) * (tonumber(ex.tec) or 1) / math.max(0.01, d.mult)
        d.n = d.n + #ex.tropas
        d.reforcos[#d.reforcos + 1] = {id = ex.id, n = #ex.tropas}
    end
    d.forca_media = d.n > 0 and total / d.n or 0
    return d
end

-- v0.12 (GUE-07): a batalha acontece dentro do DF do defensor quando ele é humano, está conectado e o exército
-- ataca a CAPITAL (a fortaleza). Regra da partida `batalha_df` (ligada por padrão)
function batalha_no_df(S, ex)
    if S.regras and S.regras.batalha_df == false then return false end
    if ex.objetivo == 'defender' or ex.objetivo == 'expedicao' or not ex.alvo then return false end
    if ex.destino ~= mapa.capital(ex.alvo) then return false end
    if S.est.modelos[ex.alvo] then return false end
    local j = jogador_do_reino(S, ex.alvo)
    return j ~= nil and j.conectado == true
end

-- só os aliados que guarnecem a capital (lutam diante dos muros antes da batalha no DF)
function defesa_reforcos(S, regiao)
    local rf = guerra.reforcos(S.est.guerra, regiao)
    local d = {n = 0, forca_media = 0, mult = 1, reforcos = {}}
    local total = 0
    for _, ex in ipairs(rf) do
        total = total + guerra.forca_exercito(ex) * (tonumber(ex.tec) or 1)
        d.n = d.n + #ex.tropas
        d.reforcos[#d.reforcos + 1] = {id = ex.id, n = #ex.tropas}
    end
    d.forca_media = d.n > 0 and total / d.n or 0
    return d
end

-- tecnologias feitas por um reino ({id = dia})
function feitas_de(S, reino)
    local t = S.est and S.est.tec and S.est.tec[reino]
    return (tecnologias_ativas(S) and t and t.feitas) or {}
end

-- tropas próprias do reino (RAC-10): tipo de cada soldado e força da elite
function classificar_tropas(S, ex)
    ex.tropas = tropas_mod.classificar(ex.reino, ex.tropas, feitas_de(S, ex.reino))
end

local function contexto_guerra(S)
    return {diplo = S.diplo, territorios = S.territorios, dia = S.est.dia,
            defesa = function(reino, regiao, atacante) return defesa_com_reforcos(S, reino, regiao, atacante) end,
            -- v0.13: expedições às estruturas do mapa
            estrutura = function(id, reino) return validar_expedicao(S, id, reino) end,
            expedicao = function(ex)
                local e = garantir_estruturas(S)[ex.estrutura]
                if not e or e.estado ~= 'intacta' then return nil end
                return estruturas.defesa(e)
            end,
            batalha_df = function(ex) return batalha_no_df(S, ex) end,
            reforcos_df = function(ex) return defesa_reforcos(S, ex.destino) end}
end

-- volta do exército: sobreviventes, saque e sobras de suprimento chegam ao dono
local function exercito_voltou(S, ex, avisos)
    local Gu = S.est.guerra
    local m = S.est.modelos[ex.reino]
    if m then
        simulacao.devolver_soldados(m, #ex.tropas)
        local saque = {}
        for _, it in ipairs(ex.saque) do if not it.artefato then saque[#saque + 1] = it end end
        simulacao.receber(m, saque)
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

-------------------------------------------------------------------------------
-- Estruturas do mapa e artefatos (v0.13: MUN-07/08, ITE-03)
-------------------------------------------------------------------------------

local function sorte_est(E)
    E.semente_est = (E.semente_est * 1103515245 + 12345) % 2147483648
    return E.semente_est / 2147483648
end

-- tecnologias de um reino para a renda regional e a reforja; sem tecnologias na partida, tudo vale
local function feitas_ou_tudo(S, reino)
    if not tecnologias_ativas(S) then return setmetatable({}, {__index = function() return true end}) end
    return feitas_de(S, reino)
end

-- expedições a caminho do reino ({id_estrutura = true})
local function expedicoes_de(S, reino)
    local l = {}
    for _, ex in pairs(S.est.guerra.exercitos) do
        if ex.reino == reino and ex.objetivo == 'expedicao' and ex.fase ~= 'fim' and ex.estrutura then
            l[ex.estrutura] = true
        end
    end
    return l
end

-- pode mandar a expedição? Retorna a região da estrutura | nil, motivo
function validar_expedicao(S, id, reino)
    local e = garantir_estruturas(S)[id]
    local ok, motivo = estruturas.pode_explorar(e, reino, {territorios = S.territorios,
        em_guerra = function(a, b) return diplo.em_guerra(S.diplo, a, b) end,
        aliados = function(a, b) return diplo.aliados(S.diplo, a, b) end, expedicoes = expedicoes_de(S, reino)})
    if not ok then return nil, motivo end
    return e.regiao
end

-- o artefato muda de dono. ex (opcional): vai no saque do exército (chega à fortaleza na volta); senão, se o
-- novo dono é humano, chega como evento. O humano que perde recebe o evento para tirar a peça da fortaleza
function transferir_artefato(S, id, de, para, ex)
    local E = S.est
    if not itens.conceder(E.artefatos, id, para, E.dia, feitas_ou_tudo(S, para)) then return false end
    local it = itens.item_df(id)
    if ex then guerra.adicionar_saque(ex, {it})
    elseif para and not E.modelos[para] and jogador_do_reino(S, para) then
        diplo.novo_evento(S.diplo, {tipo = 'artefato', de = para, para = para, chegada_tick = 0, artefato = id,
                                    itens = {it}})
    end
    if de and not E.modelos[de] and jogador_do_reino(S, de) then
        diplo.novo_evento(S.diplo, {tipo = 'perder_artefato', de = para or de, para = de, chegada_tick = 0, artefato = id})
    end
    registrar_acontecimento(S, para, 'artefato.acontecimento', {reino = R(para), artefato = '@artefato.' .. id .. '.nome'})
    return true
end

local function nome_estrutura(e) return '@' .. estruturas.chave_nome(e) end

-- resultado da expedição: saque de verdade, artefato, conquista da estrutura (e da região livre)
function expedicao_resultado(S, a, avisos)
    local E, ex = S.est, a.ex
    local e = garantir_estruturas(S)[ex.estrutura]
    if not e then return end
    if a.msg then avisos[#avisos + 1] = {para = ex.reino, msg = a.msg} end
    if not a.res.vitoria then
        estruturas.guardioes_perdidos(e, a.res.perdas_d)
        return
    end
    somar_estat(S, ex.reino, 'expedicoes')
    local r = estruturas.explorada(e, ex.reino, function() return sorte_est(E) end)
    local nome = nome_estrutura(e)
    local lista = {}
    for _, cat in ipairs(censo.RECURSOS) do
        local q, d = r.saque[cat], simulacao.CATALOGO[cat]
        if q and d then
            for _ = 1, math.ceil(q / d.unidades) do lista[#lista + 1] = simulacao.item_de(cat) end
        end
    end
    guerra.adicionar_saque(ex, lista)
    ex.achados = {estrutura = e.id, saque = r.saque, artefato = r.artefato}
    avisos[#avisos + 1] = M('estrutura.noticia.explorada', {reino = R(ex.reino), estrutura = nome,
                                                           regiao = '@regiao.' .. e.regiao})
    registrar_acontecimento(S, ex.reino, 'estrutura.noticia.explorada', {reino = R(ex.reino), estrutura = nome,
                                                                        regiao = '@regiao.' .. e.regiao})
    if r.artefato then
        transferir_artefato(S, r.artefato, nil, ex.reino, ex)
        local frag = E.artefatos[r.artefato].fragmentos
        avisos[#avisos + 1] = M(frag and 'artefato.noticia.fragmentos' or 'artefato.noticia.achado',
                                {reino = R(ex.reino), artefato = '@artefato.' .. r.artefato .. '.nome', estrutura = nome})
    end
    if r.conquistou and S.territorios[e.regiao] == nil then
        S.territorios[e.regiao] = ex.reino
        S.territorios_mudaram = true
        somar_estat(S, ex.reino, 'ocupadas')
        avisos[#avisos + 1] = M('estrutura.noticia.regiao', {reino = R(ex.reino), estrutura = nome,
                                                            regiao = '@regiao.' .. e.regiao})
    end
    if E.modelos[ex.reino] then
        registrar(S, {reino = ex.reino, acao = 'expedicao', motivo = M('estrutura.noticia.explorada',
            {reino = R(ex.reino), estrutura = nome, regiao = '@regiao.' .. e.regiao})})
    end
end

-- começa a reconstrução de uma estrutura (sala.H.reconstruir; humano ou IA). itens = pagamento já retirado
function reconstruir(S, reino, id, itens_pg)
    if derrotado(S, reino) then return nil, M('erro.guerra.derrotado') end
    local e = garantir_estruturas(S)[id]
    local ok, motivo = estruturas.pode_reconstruir(e, reino, S.territorios)
    if not ok then return nil, motivo end
    local k = tecnologias.falta_recurso(estruturas.custo_reconstrucao(e), simulacao.somar_itens(itens_pg))
    if k then return nil, M('tec.motivo.recurso', {recurso = '@recurso.' .. k}) end
    estruturas.iniciar_obra(e, S.est.dia)
    return e
end

-- todo dia: obras terminam, estruturas acompanham o dono da região
function estruturas_do_dia(S, avisos)
    local E = S.est
    local L = garantir_estruturas(S)
    for _, e in ipairs(estruturas.obras_do_dia(L, E.dia)) do
        local p = {reino = R(e.dono), estrutura = nome_estrutura(e), regiao = '@regiao.' .. e.regiao}
        avisos[#avisos + 1] = M('estrutura.noticia.reconstruida', p)
        registrar_acontecimento(S, e.dono, 'estrutura.noticia.reconstruida', p)
        somar_estat(S, e.dono, 'reconstruidas')
        -- MUN-08: a obra pode achar um tesouro esquecido
        if e.dono and sorte_est(E) < estruturas.CHANCE_ACHADO_OBRA then
            local achado = {ouro = 2, gemas = 2}
            local m = E.modelos[e.dono]
            if m then
                m.rec.ouro, m.rec.gemas = (m.rec.ouro or 0) + 2, (m.rec.gemas or 0) + 2
            elseif jogador_do_reino(S, e.dono) then
                local l = {}
                for cat, q in pairs(achado) do for _ = 1, q do l[#l + 1] = simulacao.item_de(cat) end end
                diplo.novo_evento(S.diplo, {tipo = 'renda', de = e.dono, para = e.dono, chegada_tick = 0, itens = l})
            end
            avisos[#avisos + 1] = {para = e.dono, msg = M('estrutura.aviso.achado_obra', p)}
        end
    end
    for _, m in ipairs(estruturas.sincronizar(L, S.territorios)) do
        if m.para then
            avisos[#avisos + 1] = M('estrutura.noticia.mudou_dono', {reino = R(m.para), estrutura = nome_estrutura(m.e),
                                                                    regiao = '@regiao.' .. m.e.regiao})
        end
    end
end

-- IA (v0.13): expedições às estruturas e reconstruções, uma decisão por mês e por reino (mesma API do humano)
IA_FOLGA_EXPEDICAO = 1.8          -- só manda quem tem esta vantagem sobre os guardiões
function estruturas_ia(S, executar)
    local E = S.est
    local L = garantir_estruturas(S)
    for _, r in ipairs(reinos_ia(S)) do
        local m = E.modelos[r]
        if m then
            local b = bonus_de(S, r)
            -- reconstruir a primeira estrutura que puder pagar
            for _, e in ipairs(estruturas.lista(L)) do
                if estruturas.pode_reconstruir(e, r, S.territorios)
                        and not tecnologias.falta_recurso(estruturas.custo_reconstrucao(e), simulacao.gastavel(m)) then
                    agir(S, r, {tipo = 'reconstruir', dados = {estrutura = e.id}, alvo = e.regiao,
                                motivo = M('ia.motivo.reconstruir', {estrutura = nome_estrutura(e)})}, executar)
                    break
                end
            end
            -- expedição: metade das vezes, com folga sobre os guardiões, sem deixar a capital vazia
            local disponiveis = math.floor(m.pop.soldados or 0) - 1
            if disponiveis >= 2 and sorte_est(E) < 0.5 and next(expedicoes_de(S, r)) == nil then
                local fs = guerra.forca_media(r, m.pop, m.rec) * (1 + (tonumber(b.forca) or 0))
                local melhor, melhor_v
                for _, e in ipairs(estruturas.lista(L)) do
                    if validar_expedicao(S, e.id, r) then
                        local precisa = math.max(2, math.ceil(e.guardioes * e.forca * IA_FOLGA_EXPEDICAO / math.max(1, fs)))
                        local dias = mapa.rota(mapa.capital(r), e.regiao, guerra.proibidas(S.diplo, S.territorios, r))
                        if precisa <= disponiveis and dias then
                            local v = (e.artefato and not e.oculto and 100 or 0) + (S.territorios[e.regiao] == nil and 10 or 0)
                                      - dias
                            if not melhor_v or v > melhor_v then melhor, melhor_v = {e = e, n = precisa}, v end
                        end
                    end
                end
                if melhor then
                    agir(S, r, {tipo = 'formar_exercito', alvo = melhor.e.regiao,
                                dados = {objetivo = 'expedicao', estrutura = melhor.e.id, destino = melhor.e.regiao,
                                         n = melhor.n, postura = 'equilibrada', recuo = 0.5},
                                motivo = M('ia.motivo.expedicao', {estrutura = nome_estrutura(melhor.e)})}, executar)
                end
            end
        end
    end
end

-- uma vez por mês: estruturas vazias podem ser reocupadas; a IA decide expedições e obras
function estruturas_do_mes(S, executar, avisos)
    local E = S.est
    for _, a in ipairs(estruturas.eventos_do_mes(garantir_estruturas(S), function() return sorte_est(E) end)) do
        avisos[#avisos + 1] = a
        registrar_acontecimento(S, nil, a.k, a.p)
    end
    estruturas_ia(S, executar)
end

local function aplicar_guerra(S, a, avisos)
    local Gu = S.est.guerra
    if a.tipo == 'evento' then
        avisos[#avisos + 1] = {para = a.ex.reino, msg = a.msg}
    elseif a.tipo == 'batalha' then
        avisos[#avisos + 1] = a.msg
        lembrar(S, a.ex.reino, a.res.vitoria and 'vitoria' or 'derrota')
        lembrar(S, a.defensor, 'atacado')
        if not a.res.vitoria then lembrar(S, a.defensor, 'vitoria') end
        local kd = a.res.perdas_d
        -- estatísticas (VIT-06) e feitos
        somar_estat(S, a.ex.reino, a.res.vitoria and 'batalhas_v' or 'batalhas_d')
        if not a.res.vitoria then somar_estat(S, a.defensor, 'defesas_v') end
        -- reforços na defesa perdem a sua parte (proporcional)
        for _, rf in ipairs((a.defesa or {}).reforcos or {}) do
            local ex_r = Gu.exercitos[rf.id]
            local k = math.min(kd, math.floor(kd * rf.n / math.max(1, a.defesa.n) + 0.5))
            if ex_r and k > 0 then
                guerra.baixas_exercito(ex_r, k, 'batalha')
                kd = kd - k
                if not a.res.vitoria then somar_estat(S, ex_r.reino, 'defesas_v') end
            end
        end
        local m = S.est.modelos[a.defensor]
        if kd > 0 then
            if m then
                simulacao.baixas(m, kd)
            elseif a.no_df then
                baixas_no_censo(S, a.defensor, kd)     -- no DF as baixas já aconteceram de verdade
            else
                baixas_no_censo(S, a.defensor, kd)
                diplo.novo_evento(S.diplo, {tipo = 'baixas', de = a.ex.reino, para = a.defensor, chegada_tick = 0,
                                            n = kd, exercito = a.ex.id})
            end
        end
        if not a.previa then
            guerra.guardar_relatorio(Gu, a.defensor, {defesa = true, atacante = a.ex.reino, regiao = a.regiao,
                vitoria = not a.res.vitoria, perdas = kd, perdas_inimigo = a.res.perdas_a, defensores = a.defesa.n,
                dia = S.est.dia, objetivo = a.ex.objetivo, no_df = a.no_df or nil, motivo = a.res.motivo})
        end
    elseif a.tipo == 'invasao' then
        -- v0.12: o exército chegou à fortaleza do humano; o cliente dele cria os invasores (GUE-07)
        local inv = batalha_df.montar(a.ex, tropas_mod)
        diplo.novo_evento(S.diplo, {tipo = 'invasao', de = a.ex.reino, para = a.defensor, chegada_tick = 0,
                                    exercito = a.ex.id, invasao = inv})
        avisos[#avisos + 1] = {para = a.defensor, msg = M('guerra.aviso.invasao', {de = R(a.ex.reino),
                                                                                  n = #inv.tropas})}
        avisos[#avisos + 1] = {para = a.ex.reino, msg = M('guerra.aviso.invasao_atacante',
                                                          {reino = R(a.defensor), n = #inv.tropas})}
    elseif a.tipo == 'fim_invasao' then
        diplo.novo_evento(S.diplo, {tipo = 'fim_invasao', de = a.ex.reino, para = a.defensor, chegada_tick = 0,
                                    exercito = a.ex.id})
    elseif a.tipo == 'saquear' then
        saquear(S, a.ex, a.defensor, a.capacidade)
        -- v0.13: saquear a capital leva o artefato mais valioso do defensor
        if a.ex.destino == mapa.capital(a.defensor) then
            local id = itens.mais_valioso(S.est.artefatos, a.defensor)
            if id then
                transferir_artefato(S, id, a.defensor, a.ex.reino, a.ex)
                avisos[#avisos + 1] = M('artefato.noticia.roubado', {a = R(a.ex.reino), b = R(a.defensor),
                                                                    artefato = '@artefato.' .. id .. '.nome'})
            end
        end
    elseif a.tipo == 'expedicao' then
        expedicao_resultado(S, a, avisos)
    elseif a.tipo == 'conquista' or a.tipo == 'eliminado' or a.tipo == 'devastada' then
        avisos[#avisos + 1] = a.msg
        S.territorios_mudaram = true
        if a.tipo == 'conquista' then
            somar_estat(S, a.ex.reino, 'regioes_conquistadas')
            somar_estat(S, a.de, 'regioes_perdidas')
        end
        if a.tipo == 'eliminado' then
            registrar(S, {reino = a.reino, acao = 'eliminado', alvo = a.por, motivo = a.msg})
            -- os artefatos do derrotado ficam com o conquistador
            for _, id in ipairs(itens.do_reino(S.est.artefatos, a.reino)) do transferir_artefato(S, id, a.reino, a.por) end
        end
        -- GUE-10 no DF: a capital de um humano devastada perde oficinas e prédios de verdade
        if a.tipo == 'devastada' and a.regiao == mapa.capital(a.ex.alvo) and not S.est.modelos[a.ex.alvo]
                and jogador_do_reino(S, a.ex.alvo) then
            diplo.novo_evento(S.diplo, {tipo = 'destruicao', de = a.ex.reino, para = a.ex.alvo, chegada_tick = 0,
                                        n = ESTRUTURAS_DESTRUIDAS})
        end
    elseif a.tipo == 'voltou' then
        exercito_voltou(S, a.ex, avisos)
    end
end

-- resultado da batalha no DF que o cliente do defensor manda (v0.12). d = {exercito, vitoria, motivo, mortos,
-- perdas_d, defensores, n, dias} ou {exercito, falhou = true}. Retorna os avisos (como avancar) ou nil, erro
function resultado_batalha_df(S, reino, d)
    if not (S.est and type(d) == 'table') then return nil, M('erro.so_partida') end
    local Gu = S.est.guerra
    local ex = Gu.exercitos[tonumber(d.exercito) or -1]
    if not (ex and ex.alvo == reino and ex.fase == 'batalha_df') then return nil, M('erro.guerra.sem_batalha') end
    local ctx = contexto_guerra(S)
    local saida
    if d.falhou then
        saida = guerra.plano_b(Gu, ex, ctx)
    else
        local r = batalha_df.validar_resultado(ex, d)
        if not r then return nil, M('erro.guerra.sem_batalha') end
        saida = guerra.resultado_df(Gu, ex, ctx, r)
    end
    local avisos = {}
    for _, a in ipairs(saida or {}) do
        if not (a.tipo == 'fim_invasao' and not d.falhou) then aplicar_guerra(S, a, avisos) end
    end
    if ex.fase == 'fim' then Gu.exercitos[ex.id] = nil end
    return avisos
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
    local ctx = contexto_guerra(S)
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
    local function excesso(reino)
        return simulacao.regioes_do_reino(reino, S.territorios) - limite_regioes(S, reino)
    end
    for _, r in ipairs(guerra.revoltas(E.guerra, S.diplo, S.territorios, E.dia, function() return sorte(E) end, excesso)) do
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
-- Povos e eventos (v0.10): bem-estar por raça, efeitos temporários, eventos aleatórios e históricos
-------------------------------------------------------------------------------

-- memória de guerra de um reino (vitória, derrota, atacado, guerra = último dia em guerra)
function lembrar(S, reino, o_que)
    if not (S.est and reino) then return end
    S.est.memoria[reino] = S.est.memoria[reino] or {}
    S.est.memoria[reino][o_que] = S.est.dia
end

local function em_guerra_com_alguem(S, reino)
    for _, o in ipairs(participantes(S)) do
        if o ~= reino and diplo.em_guerra(S.diplo, reino, o) then return true end
    end
    return false
end

-- contexto do bem-estar (racas.avaliar): o MESMO para humano (censo) e IA (modelo)
function contexto_racial(S, reino)
    local E = S.est
    local res = resumo_reino(S, reino)
    local m = E.modelos[reino]
    local pop = res.populacao or {}
    local moradia, arvores, fome
    if m then
        moradia, arvores, fome = m.moradia, m.cortes, m.fome
    else
        local c = E.censos[reino] or {}
        moradia = c.camas or pop.total          -- cliente antigo (sem camas no censo): não penaliza
        arvores = c.arvores or 0
    end
    local mem = E.memoria[reino] or {}
    local function desde(d) return d and (E.dia - d) or nil end
    local uc = S.diplo and S.diplo.ultimo_comercio and S.diplo.ultimo_comercio[reino]
    return {reino = reino, pop = pop, rec = res.recursos or {}, moradia = moradia, arvores = arvores, fome = fome,
            regioes = simulacao.regioes_do_reino(reino, S.territorios),
            dias_comercio = uc and E.tick and math.max(0, (E.tick - uc) / TICKS_POR_DIA) or nil,
            guerra = {dias_atacado = desde(mem.atacado), dias_vitoria = desde(mem.vitoria),
                      dias_paz = E.dia - (mem.guerra or 0)},
            efeitos = efeitos_com_tecnologia(S, reino), dia = E.dia, limite_extra = bonus_de(S, reino).regioes}
end

-- regiões que o reino administra sem sobre-extensão (D-53)
function limite_regioes(S, reino)
    return racas.limite_regioes(reino, bonus_de(S, reino).regioes)
end

-- efeitos temporários + o efeito permanente das tecnologias e estruturas no bem-estar (felicidade, moral, saúde)
function efeitos_com_tecnologia(S, reino)
    local l = {}
    for _, e in ipairs(S.est.efeitos[reino] or {}) do l[#l + 1] = e end
    local b = bonus_de(S, reino)
    if (b.felicidade or 0) ~= 0 or (b.moral or 0) ~= 0 or (b.saude or 0) ~= 0 then
        l[#l + 1] = {fonte = 'tec', nome = 'tec.efeito_nome', felicidade = b.felicidade, moral = b.moral, saude = b.saude}
    end
    return l
end

-- recalcula o bem-estar de todos os reinos (todo dia: efeitos vencem, estoques mudam)
function atualizar_bem(S)
    local E = S.est
    for _, r in ipairs(participantes(S)) do
        if derrotado(S, r) then
            E.bem[r] = nil
        else
            if em_guerra_com_alguem(S, r) then lembrar(S, r, 'guerra') end
            E.efeitos[r] = racas.limpar_efeitos(E.efeitos[r], E.dia)
            E.bem[r] = racas.avaliar(contexto_racial(S, r))
        end
    end
end

-- moral do reino (0..100) para a batalha; nil = neutro
function moral(S, reino)
    local b = S.est and S.est.bem and S.est.bem[reino]
    return b and b.moral or nil
end

-- renda diária de território já com a produtividade do povo e a regra dos homens (adaptáveis)
function renda_do_reino(S, reino)
    local prod = territorios_produtivos(S)
    local r = simulacao.renda_territorio(reino, prod, bonus_de(S, reino))
    -- v0.13: recursos raros das regiões (ITE-07), estruturas do reino e acampamentos orcs que atrapalham
    local minhas = {}
    for regiao, dono in pairs(prod) do if dono == reino then minhas[#minhas + 1] = regiao end end
    table.sort(minhas)
    for k, v in pairs(itens.renda_regional(minhas, feitas_ou_tudo(S, reino))) do r[k] = (r[k] or 0) + v end
    local L = S.est.estruturas
    if L then
        for k, v in pairs(estruturas.renda(L, reino, prod)) do r[k] = (r[k] or 0) + v end
        for _, regiao in ipairs(minhas) do
            local f = estruturas.saqueadores(L, regiao)
            if f > 0 and regiao ~= mapa.capital(reino) then
                for k, v in pairs(simulacao.RENDA_TERRENO[mapa.regiao(regiao).terreno] or {}) do r[k] = (r[k] or 0) - v * f end
            end
        end
    end
    for k, v in pairs(r) do if v < 0 then r[k] = 0 end end
    local b = S.est.bem[reino]
    local f = (b and b.produtividade or 1) * racas.multiplicador_renda(reino)
    for k, v in pairs(r) do r[k] = v * f end
    return r
end

local function terrenos_do_reino(S, reino)
    local t = {}
    for regiao, dono in pairs(S.territorios or {}) do
        if dono == reino then
            local reg = mapa.regiao(regiao)
            if reg then t[reg.terreno] = (t[reg.terreno] or 0) + 1 end
        end
    end
    return t
end

-- regiões que o reino tomou de outros (podem se revoltar)
local function conquistadas(S, reino)
    local ini, l = mapa.territorios_iniciais(), {}
    for regiao, dono in pairs(S.territorios or {}) do
        if dono == reino and ini[regiao] ~= reino and regiao ~= mapa.capital(reino) then l[#l + 1] = regiao end
    end
    table.sort(l)
    return l
end

local function contexto_evento(S, reino)
    local reg = mapa.regiao(mapa.capital(reino))
    return {reino = reino, resumo = resumo_reino(S, reino), bem = S.est.bem[reino], terrenos = terrenos_do_reino(S, reino),
            terreno_capital = reg and reg.terreno, conquistadas = conquistadas(S, reino), pop_max = simulacao.POP_MAX,
            resistencia = racas.resistencia_doenca(reino),
            poder = guerra.poder(reino, resumo_reino(S, reino)) * guerra.FORTIFICACAO_CAPITAL}
end

-- criaturas atacam a capital: batalha estratégica contra a guarnição (a mesma da guerra)
local function batalha_invasao(S, reino, inv)
    local E = S.est
    local tropas = {}
    for i = 1, math.max(1, inv.n or 1) do tropas[i] = {forca = inv.forca or guerra.FORCA_BASE} end
    local ex = {tropas = tropas, postura = 'agressiva', recuo = 0.75, fome = 0,
                rng = (E.semente_ev * 31 + E.dia * 7919) % 2147483648}
    local defesa = guerra.defesa_da_regiao(reino, resumo_reino(S, reino), mapa.capital(reino), moral(S, reino),
                                           bonus_de(S, reino))
    return guerra.batalha(ex, defesa)
end

-- sorteio dos eventos: semente própria (não mexe na sequência das revoltas)
local function sorte_ev(E)
    E.semente_ev = (E.semente_ev * 1103515245 + 12345) % 2147483648
    return E.semente_ev / 2147483648
end

function registrar_acontecimento(S, reino, chave, p)
    local E = S.est
    table.insert(E.acontecimentos, {dia = E.dia, reino = reino, k = chave, p = p})
    while #E.acontecimentos > eventos.MAX_REGISTRO do table.remove(E.acontecimentos, 1) end
end

-- aplica um evento (aleatório ou histórico) ao reino ev.reino: modelo da IA ou fortaleza do humano (PRO-07)
function aplicar_evento(S, ev, avisos)
    local E = S.est
    local r = ev.reino
    if ev.noticia then
        local k = eventos.chave_msg(ev)
        registrar_acontecimento(S, nil, k, nil)
        avisos[#avisos + 1] = M(k)
        return
    end
    local m = E.modelos[r]
    local chave = eventos.chave_msg(ev)
    local p = {reino = R(r)}
    if ev.historico then
        -- a notícia geral já saiu; o reino afetado recebe só o efeito
        chave, p.evento = 'historico.efeito', '@historico.' .. ev.historico .. '.nome'
    end
    local mortos = ev.mortos or 0
    local perda = ev.perda
    if ev.invasao then
        local res = batalha_invasao(S, r, ev.invasao)
        -- criaturas saqueiam e fogem: não exterminam o reino
        local pop = (resumo_reino(S, r).populacao or {})
        local adultos = math.max(0, (pop.total or 0) - (pop.criancas or 0))
        res.perdas_d = math.min(res.perdas_d, math.ceil(adultos * eventos.MAX_BAIXAS))
        mortos = mortos + res.perdas_d
        p.criaturas, p.n, p.mortos = '@criatura.' .. ev.invasao.criatura, ev.invasao.n, res.perdas_d
        p.resultado = res.vitoria and '@acontecimento.invasao_perdida' or '@acontecimento.invasao_repelida'
        local t = res.vitoria and {moral = -10, felicidade = -10, dias = 56} or {moral = 5, felicidade = 5, dias = 56}
        if res.vitoria then perda = {cat = 'alimentos', frac = 0.25} end
        E.efeitos[r] = E.efeitos[r] or {}
        table.insert(E.efeitos[r], {fonte = 'acontecimento.invasao', nome = 'evento_nome.invasao', felicidade = t.felicidade, moral = t.moral,
                                    ate = E.dia + t.dias})
        lembrar(S, r, 'atacado')
        if ev.historico then
            -- histórico com batalha: além da notícia geral, o reino recebe o resultado
            chave = 'acontecimento.invasao'
        end
    end
    local tmp = eventos.efeito_temporario(ev, E.dia)
    if tmp then
        E.efeitos[r] = E.efeitos[r] or {}
        table.insert(E.efeitos[r], tmp)
    end
    if ev.regiao_livre and S.territorios[ev.regiao_livre] == r then
        S.territorios[ev.regiao_livre] = nil
        S.territorios_mudaram = true
        p.regiao = '@regiao.' .. ev.regiao_livre
    end
    if perda then p.recurso = '@recurso.' .. perda.cat end
    if ev.migrantes then p.n = p.n or ev.migrantes end
    if ev.tipo == 'artefato' and not ev.historico then somar_estat(S, r, 'artefatos') end
    if m then
        -- IA: o efeito vai direto no modelo
        for cat, q in pairs(ev.itens or {}) do
            local d = simulacao.CATALOGO[cat]
            if d then m.rec[cat] = (m.rec[cat] or 0) + q * d.unidades end
        end
        if ev.extras then simulacao.receber(m, ev.extras) end
        if ev.tesouro then m.tesouro = m.tesouro + ev.tesouro end
        if perda then simulacao.perder(m, perda.cat, perda.frac) end
        if mortos > 0 then simulacao.baixas(m, mortos) end
        if ev.migrantes then simulacao.adicionar_pop(m, ev.migrantes) end
        registrar(S, {reino = r, acao = 'evento.' .. (ev.historico or ev.tipo), motivo = M(chave, p)})
    else
        -- humano: o cliente aplica no DF (itens de verdade, doença, mortes, migrantes, humor)
        local itens = {}
        for cat, q in pairs(ev.itens or {}) do
            for _ = 1, q do local it = simulacao.item_de(cat) if it then itens[#itens + 1] = it end end
        end
        for _, it in ipairs(ev.extras or {}) do itens[#itens + 1] = it end
        if mortos > 0 then baixas_no_censo(S, r, mortos) end
        diplo.novo_evento(S.diplo, {tipo = 'acontecimento', de = r, para = r, chegada_tick = 0, msg = M(chave, p),
                                    itens = itens, perda = perda, mortos = mortos, migrantes = ev.migrantes,
                                    doenca = ev.doenca, humor = ev.humor})
    end
    registrar_acontecimento(S, r, chave, p)
end

-- uma vez por mês, cada reino pode sofrer um evento aleatório (PRO-06), conforme a regra da partida
function eventos_do_mes(S, executar, avisos)
    local freq = (S.regras or {}).eventos or 'normais'
    if (eventos.FREQUENCIA[freq] or 0) <= 0 then return end
    local E = S.est
    if E.dia < eventos.DIAS_CARENCIA then return end
    for _, r in ipairs(participantes(S)) do
        if not derrotado(S, r) then
            local ctx = contexto_evento(S, r)
            local tipo = eventos.sortear(ctx, function() return sorte_ev(E) end, freq)
            if tipo then
                local ev = eventos.gerar(tipo, ctx, function() return sorte_ev(E) end)
                if ev then aplicar_evento(S, ev, avisos) end
            end
        end
    end
end

-- eventos históricos da Terceira Era (PRO-08): em momentos fixos da duração da partida
function historicos_do_dia(S, executar, avisos)
    if (S.regras or {}).historicos == false then return end
    local total = ((S.regras or {}).anos or 5) * simulacao.DIAS_POR_ANO
    local lista = eventos.historicos_do_dia(S.est.dia, total, S.est.historicos, participantes(S),
                                            function(r) return derrotado(S, r) end)
    for _, ev in ipairs(lista) do aplicar_evento(S, ev, avisos) end
end

-------------------------------------------------------------------------------
-- Tecnologias, ocupação, estatísticas e vitórias (v0.11)
-------------------------------------------------------------------------------

-- começa uma pesquisa (sala.H.pesquisar, humano ou IA). itens = pagamento já retirado (fortaleza / modelo)
function pesquisar(S, reino, tec, itens)
    if not tecnologias_ativas(S) then return nil, M('erro.tec.desligadas') end
    if derrotado(S, reino) then return nil, M('erro.guerra.derrotado') end
    local e = estado_tec(S, reino)
    local ctx = {reino = reino, estado = e, estruturas = estruturas_de(S, reino),
                 pop = (resumo_reino(S, reino).populacao or {})}
    local ok, motivo = tecnologias.pode_pesquisar(tec, ctx)
    if not ok then return nil, motivo end
    local k = tecnologias.falta_recurso(tecnologias.custo(tec, e.esp), simulacao.somar_itens(itens))
    if k then return nil, M('tec.motivo.recurso', {recurso = '@recurso.' .. k}) end
    tecnologias.iniciar(e, tec)
    return e.atual
end

function eh_legado(id)
    local t = tecnologias.obter(id)
    return t ~= nil and t.legado == true
end

-- v0.17 (D-55): quem está perto de vencer antes do tempo — mantendo a dominação, rico demais por meses seguidos
-- ou pesquisando o legado (só se a condição estiver ligada). As IAs exigem menos vantagem para atacá-lo.
function ameaca_vitoria(S)
    local E = S.est
    if not E then return nil end
    local d, e = E.vitoria.dominacao, E.vitoria.economica
    if d and d.reino and not derrotado(S, d.reino) then return d.reino end
    if e and e.reino and (e.meses or 0) >= 2 and not derrotado(S, e.reino) then return e.reino end
    if not (tecnologias_ativas(S) and regras.condicao(S.regras, 'tecnologica')) then return nil end
    local melhor, frac = nil, -1
    for _, r in ipairs(participantes(S)) do
        local t = E.tec[r]
        if t and t.atual and eh_legado(t.atual.id) and not derrotado(S, r) then
            local f = t.atual.progresso / math.max(1, t.atual.total)
            if f > frac then melhor, frac = r, f end
        end
    end
    return melhor
end

function especializar(S, reino, ramo)
    if not tecnologias_ativas(S) then return nil, M('erro.tec.desligadas') end
    return tecnologias.especializar(estado_tec(S, reino), ramo)
end

-- pesquisas andam todo dia: velocidade = bônus de pesquisa × produtividade do povo
function pesquisas_do_dia(S, avisos)
    if not tecnologias_ativas(S) then return end
    local E = S.est
    for _, r in ipairs(participantes(S)) do
        local e = E.tec[r]
        if e and e.atual and not derrotado(S, r) then
            local vel = tecnologias.velocidade(bonus_de(S, r), (E.bem[r] or {}).produtividade)
            local feita = tecnologias.avancar(e, vel, E.dia)
            if feita then
                local t = tecnologias.obter(feita)
                somar_estat(S, r, 'tecnologias')
                if t.legado then estat(S, r).legado = E.dia end
                -- v0.13: artefato concedido pela tecnologia (Frasco de Galadriel) e fragmentos reforjados (Andúril)
                local art = itens.artefato_da_tecnologia(feita, r)
                if art and not E.artefatos[art.id].dono then
                    transferir_artefato(S, art.id, nil, r)
                    avisos[#avisos + 1] = M('artefato.noticia.concedido', {reino = R(r), artefato = '@artefato.' .. art.id .. '.nome'})
                end
                for _, id in ipairs(itens.reforjar(E.artefatos, r, e.feitas)) do
                    avisos[#avisos + 1] = M('artefato.noticia.reforjado', {reino = R(r), artefato = '@artefato.' .. id .. '.nome'})
                    registrar_acontecimento(S, r, 'artefato.noticia.reforjado', {reino = R(r), artefato = '@artefato.' .. id .. '.nome'})
                end
                avisos[#avisos + 1] = M('tec.noticia.concluiu', {reino = R(r), tec = '@tec.' .. feita .. '.nome'})
                registrar_acontecimento(S, r, 'tec.noticia.concluiu', {reino = R(r), tec = '@tec.' .. feita .. '.nome'})
                if E.modelos[r] then
                    E.modelos[r].bonus = bonus_de(S, r)
                    registrar(S, {reino = r, acao = 'tecnologia', motivo = M('tec.noticia.concluiu',
                                                                             {reino = R(r), tec = '@tec.' .. feita .. '.nome'})})
                else
                    -- humano: receitas liberadas e treino dos especialistas no DF
                    diplo.novo_evento(S.diplo, {tipo = 'tecnologia', de = r, para = r, chegada_tick = 0, tec = feita})
                end
                if t.legado and regras.condicao(S.regras, 'tecnologica') then
                    avisos[#avisos + 1] = encerrar(S, 'tecnologica', r)
                    return
                end
            end
        end
    end
end

-- regiões livres vizinhas do reino que ninguém está ocupando (IA-07)
function ocupaveis(S, reino)
    local l, visto = {}, {}
    for regiao, dono in pairs(S.territorios or {}) do
        if dono == reino then
            for _, v in ipairs(mapa.VIZINHOS[regiao] or {}) do
                if S.territorios[v] == nil and not S.est.ocupacoes[v] and not visto[v] then
                    visto[v] = true
                    l[#l + 1] = v
                end
            end
        end
    end
    table.sort(l)
    return l
end

-- manda colonos para uma região livre: em `dias` ela passa a ser do reino (se ninguém chegar antes)
function ocupar(S, reino, regiao, itens)
    if derrotado(S, reino) then return nil, M('erro.guerra.derrotado') end
    if not mapa.regiao(regiao) then return nil, M('erro.ocupar.regiao') end
    if S.territorios[regiao] ~= nil then return nil, M('erro.ocupar.tem_dono') end
    if S.est.ocupacoes[regiao] then return nil, M('erro.ocupar.em_andamento') end
    local vizinha = false
    for _, v in ipairs(mapa.VIZINHOS[regiao] or {}) do if S.territorios[v] == reino then vizinha = true end end
    if not vizinha then return nil, M('erro.ocupar.longe') end
    local k = tecnologias.falta_recurso(OCUPAR_CUSTO, simulacao.somar_itens(itens))
    if k then return nil, M('tec.motivo.recurso', {recurso = '@recurso.' .. k}) end
    local dias = math.max(DIAS_OCUPAR_MIN, math.ceil(mapa.rota(mapa.capital(reino), regiao) or DIAS_OCUPAR_MIN))
    S.est.ocupacoes[regiao] = {reino = reino, chega = S.est.dia + dias, inicio = S.est.dia}
    return dias
end

function ocupacoes_do_dia(S, avisos)
    local E = S.est
    local ids = {}
    for regiao in pairs(E.ocupacoes) do ids[#ids + 1] = regiao end
    table.sort(ids)
    for _, regiao in ipairs(ids) do
        local o = E.ocupacoes[regiao]
        if derrotado(S, o.reino) then
            E.ocupacoes[regiao] = nil
        elseif E.dia >= o.chega then
            E.ocupacoes[regiao] = nil
            if S.territorios[regiao] == nil then
                S.territorios[regiao] = o.reino
                S.territorios_mudaram = true
                somar_estat(S, o.reino, 'ocupadas')
                avisos[#avisos + 1] = M('ocupar.noticia', {reino = R(o.reino), regiao = '@regiao.' .. regiao})
                registrar_acontecimento(S, o.reino, 'ocupar.noticia', {reino = R(o.reino), regiao = '@regiao.' .. regiao})
            else
                avisos[#avisos + 1] = {para = o.reino, msg = M('ocupar.falhou', {regiao = '@regiao.' .. regiao})}
            end
        end
    end
end

-- ordem de recuo de um exército do próprio reino
function recuar_exercito(S, reino, id)
    local ex = S.est.guerra.exercitos[tonumber(id) or -1]
    if not ex or ex.reino ~= reino then return nil, M('erro.guerra.exercito_alheio') end
    if not guerra.recuar(S.est.guerra, ex, {diplo = S.diplo, territorios = S.territorios, dia = S.est.dia}) then
        return nil, M('erro.guerra.nao_recua')
    end
    return ex
end

-- dominação militar (VIT-05): metade das regiões do mapa por DIAS_DOMINACAO dias
function dominacao_do_dia(S, avisos)
    if not regras.condicao(S.regras, 'dominacao') then return end
    local E = S.est
    local minimo = math.ceil(#mapa.REGIOES * FRACAO_DOMINACAO)
    local lider, n_lider = nil, 0
    for _, r in ipairs(participantes(S)) do
        local n = simulacao.regioes_do_reino(r, S.territorios)
        if n > n_lider then lider, n_lider = r, n end
    end
    local d = E.vitoria.dominacao
    if lider and n_lider >= minimo then
        if not d or d.reino ~= lider then
            E.vitoria.dominacao = {reino = lider, desde = E.dia}
            avisos[#avisos + 1] = M('vitoria.aviso_dominacao', {reino = R(lider), n = math.ceil(DIAS_DOMINACAO / 28)})
        elseif E.dia - d.desde >= DIAS_DOMINACAO then
            avisos[#avisos + 1] = encerrar(S, 'dominacao', lider)
        end
    else
        E.vitoria.dominacao = nil
    end
end

-- superioridade econômica (VIT-05): riqueza muito acima do segundo por MESES_ECONOMICA meses seguidos
function economica_do_mes(S, avisos)
    if not regras.condicao(S.regras, 'economica') then return end
    local E = S.est
    local l = {}
    for _, r in ipairs(participantes(S)) do
        if not derrotado(S, r) then l[#l + 1] = {r = r, v = tonumber(resumo_reino(S, r).riqueza) or 0} end
    end
    table.sort(l, function(a, b) if a.v ~= b.v then return a.v > b.v end return a.r < b.r end)
    local e = E.vitoria.economica
    if #l >= 2 and l[1].v >= RIQUEZA_ECONOMICA and l[1].v >= RAZAO_ECONOMICA * math.max(1, l[2].v) then
        if not e or e.reino ~= l[1].r then
            E.vitoria.economica = {reino = l[1].r, meses = 1}
            avisos[#avisos + 1] = M('vitoria.aviso_economica', {reino = R(l[1].r), n = MESES_ECONOMICA})
        else
            e.meses = e.meses + 1
            if e.meses >= MESES_ECONOMICA then avisos[#avisos + 1] = encerrar(S, 'economica', e.reino) end
        end
    else
        E.vitoria.economica = nil
    end
end

-- estatísticas do mês (picos) e feitos (VIT-06)
function estatisticas_do_mes(S, avisos)
    local E = S.est
    for _, r in ipairs(participantes(S)) do
        if not derrotado(S, r) then
            local e = estat(S, r)
            local res = resumo_reino(S, r)
            e.pico_pop = math.max(e.pico_pop or 0, (res.populacao or {}).total or 0)
            e.riqueza_max = math.max(e.riqueza_max or 0, tonumber(res.riqueza) or 0)
            e.estruturas = tecnologias.contar_estruturas(estruturas_de(S, r))
            e.regioes_max = math.max(e.regioes_max or 0, simulacao.regioes_do_reino(r, S.territorios))
            E.feitos[r] = E.feitos[r] or {}
            for _, f in ipairs(pontuacao.feitos_novos(e, E.feitos[r])) do
                E.feitos[r][f] = E.dia
                avisos[#avisos + 1] = {para = r, msg = M('feito.aviso', {feito = '@feito.' .. f .. '.nome'})}
                registrar_acontecimento(S, r, 'feito.acontecimento', {reino = R(r), feito = '@feito.' .. f .. '.nome'})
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
    atualizar_bem(S)
    for _, r in ipairs(reinos_ia(S)) do
        local m = E.modelos[r]
        if m then
            local bem = E.bem[r] or {}
            m.bonus = bonus_de(S, r)
            local oc = simulacao.passo_dia(m, {eficiencia = dif.eficiencia, renda = renda_do_reino(S, r),
                                               produtividade = bem.produtividade, natalidade = bem.natalidade})
            for _, o in ipairs(oc) do
                if o.tipo == 'migrantes' or o.tipo == 'morte' then
                    registrar(S, {reino = r, acao = 'economia.' .. o.tipo, motivo = M('ia.motivo.' .. o.tipo, {n = o.n})})
                elseif o.tipo == 'estrutura' then
                    registrar(S, {reino = r, acao = 'estrutura', motivo = M('ia.motivo.estrutura_pronta',
                                                                           {estrutura = '@estrutura.' .. o.id})})
                end
            end
        end
    end
    pesquisas_do_dia(S, avisos)
    if S.fase == 'fim' then return end
    ocupacoes_do_dia(S, avisos)
    guerra_dia(S, avisos)
    estruturas_do_dia(S, avisos)
    if S.fase == 'fim' then return end
    dominacao_do_dia(S, avisos)
    if S.fase == 'fim' then return end
    historicos_do_dia(S, executar, avisos)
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
    local fim = ({dominacao = 'aviso.fim_dominacao', economica = 'aviso.fim_economica',
                  tecnologica = 'aviso.fim_tecnologica'})[motivo]
    if fim then return M(fim, {reino = vs[1] or '?'}) end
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
        atualizar_bem(S)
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
    local bem, efeitos = {}, {}
    for r, b in pairs(E.bem or {}) do bem[r] = racas.publico(b) end
    for r, l in pairs(E.efeitos or {}) do efeitos[r] = l end
    local ac = {}
    local lista = E.acontecimentos or {}
    for i = math.max(1, #lista - 29), #lista do ac[#ac + 1] = lista[i] end
    local tec, ocup = {}, {}
    for r, t in pairs(E.tec or {}) do tec[r] = tecnologias.publico(t) end
    for regiao, o in pairs(E.ocupacoes or {}) do ocup[regiao] = {reino = o.reino, dias = math.max(0, o.chega - E.dia)} end
    local estr = {}
    for _, r in ipairs(participantes(S)) do estr[r] = estruturas_de(S, r) end
    -- v0.13: estruturas e artefatos; o dono do Palantír vê o tesouro escondido (a tela só mostra para ele)
    local est_pub
    if E.estruturas then
        est_pub = estruturas.publico(E.estruturas, false)
        local pal = E.artefatos.palantir
        if pal and pal.dono and not pal.fragmentos then
            for _, e in ipairs(est_pub) do
                if e.oculto then e.revelado_para, e.artefato_revelado = pal.dono, E.estruturas[e.id].artefato end
            end
        end
    end
    return {inicio_tick = E.inicio_tick, tick = E.tick, fim_tick = fim_tick, dia = E.dia, placar = E.placar,
            estruturas_mapa = est_pub, artefatos = itens.publico(E.artefatos),
            resultado = E.resultado, guerra = guerra.publico(E.guerra), batedores = batedores(S),
            bem = bem, efeitos = efeitos, acontecimentos = ac,
            -- v0.11
            tec = tec, ocupacoes = ocup, estruturas = estr, estat = E.estat, feitos = E.feitos, vitoria = E.vitoria,
            tecnologias = tecnologias_ativas(S)}
end

function para_salvar(E)
    return E
end
