--@ module = true
-- Agente estratégico de um reino da IA (IA-01..03, IA-12). PURO.
--
-- Percepção: o próprio modelo (simulacao.lua) + a visão PÚBLICA do mundo (a mesma que um humano tem:
-- relações, reputação, propostas, mercados publicados, resumo dos reinos).
-- Avaliação: utilidade simples (valor × necessidade), pesada pela dificuldade e pela agressividade.
-- Ação: devolve AÇÕES DA API DA SALA ({tipo = 'propor' | 'responder_proposta' | ..., dados}), que a sala
-- executa pelos mesmos handlers e validações de um jogador humano. A única coisa feita "por dentro" é
-- reorganizar o trabalho da própria população (o equivalente a o humano mandar nos seus anões).
-- Cada decisão sai com um motivo (mensagem) para o log legível (IA-12).

local simulacao = reqscript('internal/terra-media/simulacao')
local diplo = reqscript('internal/terra-media/diplomacia')
local mapa = reqscript('internal/terra-media/mapa')
local censo = reqscript('internal/terra-media/censo')

local function M(k, p) return {k = k, p = p} end
local function R(id) return '@reino.' .. tostring(id) end

DIAS_RECUSA = 84                 -- não repete a mesma proposta recusada por uma estação
DIAS_TROCA = 30                  -- uma troca cobre a falta de ~1 mês
MAX_ITENS_TROCA = 40             -- por linha de pedido
DIAS_ESTOQUE_BOM = 90

-------------------------------------------------------------------------------
-- Itens e valores
-------------------------------------------------------------------------------

-- 'TIPO:SUBTIPO:MATERIAL[@RECIPIENTE]' -> item serializado mínimo (para classificar)
function item_da_chave(chave)
    if type(chave) ~= 'string' then return nil end
    local base, recipiente = chave:match('^(.-)@([%w_]+)$')
    base = base or chave
    local tipo, subtipo, material = base:match('^([%w_]+):([%w_]*):(.+)$')
    if not tipo then return nil end
    local it = {chave = chave, tipo = tipo, subtipo = subtipo ~= '' and subtipo or nil, material = material}
    if recipiente then
        return {chave = chave, tipo = recipiente, material = '?', conteudo = {it}}
    end
    return it
end

-- categoria de uma chave de mercadoria (nil = não interessa à economia estratégica)
function categoria_da_chave(chave)
    local it = item_da_chave(chave)
    if not it then return nil end
    if it.conteudo then it = it.conteudo[1] end
    return (simulacao.classificar(it))
end

-- valor estimado de uma linha {chave, quantidade, valor_unit?}
local function valor_linha(l)
    local cat = categoria_da_chave(l.chave)
    local d = cat and simulacao.CATALOGO[cat]
    local unit = tonumber(l.valor_unit) or (cat and (simulacao.VALOR[cat] or 0) * (d and d.unidades or 1)) or 10
    return unit * (tonumber(l.quantidade) or 0)
end

-------------------------------------------------------------------------------
-- Necessidades e foco econômico
-------------------------------------------------------------------------------

-- peso de cada categoria para o reino: > 1 falta, < 1 sobra
function necessidades(m)
    local nec = {}
    for _, c in ipairs(censo.RECURSOS) do nec[c] = 1 end
    local cons = simulacao.consumo(m)
    for _, c in ipairs({'alimentos', 'bebida'}) do
        local dias = cons[c] > 0 and m.rec[c] / cons[c] or 999
        if dias < 30 then nec[c] = 3 elseif dias < 60 then nec[c] = 2 elseif dias < DIAS_ESTOQUE_BOM then nec[c] = 1.4
        elseif dias > 300 then nec[c] = 0.6 end
    end
    if m.rec.madeira < 20 then nec.madeira = 1.6 elseif m.rec.madeira > 200 then nec.madeira = 0.7 end
    if m.pop.metalurgicos > 0 and m.rec.minerio < 10 then nec.minerio = 1.5 end
    if m.rec.ferro < 10 then nec.ferro = 1.4 end
    if m.rec.armas + m.rec.armaduras < m.pop.soldados * 2 then nec.armas, nec.armaduras = 1.4, 1.4 end
    if m.rec.pedra > 300 then nec.pedra = 0.6 end
    return nec
end

-- distribuição de trabalho desejada conforme a situação
function foco_desejado(m, agr)
    local f = {}
    for k, v in pairs(simulacao.FOCO_PADRAO) do f[k] = v end
    f.soldados = agr and agr.soldados or f.soldados
    local dias = simulacao.abastecimento(m) or 999
    if dias < 20 then f.trabalhadores = f.trabalhadores + 0.30
    elseif dias < 45 then f.trabalhadores = f.trabalhadores + 0.15
    elseif dias > 250 then f.trabalhadores = f.trabalhadores - 0.08 end
    if m.rec.minerio > 40 and m.rec.ferro < 20 then f.metalurgicos = f.metalurgicos + 0.06 end
    if m.rec.minerio < 5 then f.mineiros = f.mineiros + 0.05 end
    local soma = 0
    for _, v in pairs(f) do soma = soma + math.max(0, v) end
    for k, v in pairs(f) do f[k] = math.max(0, v) / soma end
    f.armas = 0.5
    return f
end

-------------------------------------------------------------------------------
-- Avaliação de propostas recebidas
-------------------------------------------------------------------------------

local function contar_linhas(linhas)
    local c = {}
    for _, l in ipairs(linhas or {}) do c[l.chave] = (c[l.chave] or 0) + (tonumber(l.quantidade) or 0) end
    return c
end

-- o modelo consegue entregar estas linhas (agora, ou `vezes` vezes num acordo)?
local function pode_entregar(m, linhas, vezes)
    for chave, q in pairs(contar_linhas(linhas)) do
        local cat = simulacao.CHAVES[chave]
        if not cat then return false end
        if q * simulacao.CATALOGO[cat].unidades * (vezes or 1) > simulacao.disponivel(m, cat) then return false end
    end
    return true
end

local function valor_entregue(m, linhas, nec)
    local v = 0
    for _, l in ipairs(linhas or {}) do
        local cat = categoria_da_chave(l.chave)
        -- dar o que falta custa mais caro
        v = v + valor_linha(l) * math.max(1, (cat and nec[cat]) or 1)
    end
    return v
end

local function valor_recebido_linhas(linhas, nec)
    local v = 0
    for _, l in ipairs(linhas or {}) do
        local cat = categoria_da_chave(l.chave)
        v = v + valor_linha(l) * ((cat and nec[cat]) or 0.5)    -- o que não serve à economia vale metade
    end
    return v
end

-- visao.diplo = estado da diplomacia (completo ou público); p = proposta COMPLETA (com a oferta)
-- retorna aceitar, motivo (mensagem), selecao (linhas que a IA entrega, numa troca)
function avaliar_proposta(visao, p, params)
    local dif, agr = params.dif, params.agr
    local rep = diplo.reputacao(visao.diplo, p.de)
    local m = visao.modelo
    if p.tipo == 'paz' then
        local minimo = math.floor(100 * (1 - (agr.paz or 0.6)) * 0.5)
        if rep >= minimo then return true, M('ia.motivo.paz_aceita', {rep = rep}) end
        return false, M('ia.reputacao_insuficiente')
    elseif p.tipo == 'passagem' or p.tipo == 'alianca' then
        local minimo = diplo.IA_MIN_REPUTACAO[p.tipo] + ((agr.soldados or 0.1) > 0.15 and 10 or 0)
        if rep >= minimo then return true, M('ia.motivo.tratado_aceito', {rep = rep, minimo = minimo}) end
        return false, M('ia.reputacao_insuficiente')
    elseif p.tipo == 'troca' then
        if not m then return false, M('ia.nao_negocia') end
        if not pode_entregar(m, p.pedido) then return false, M('ia.motivo.sem_estoque') end
        local nec = necessidades(m)
        local recebe = simulacao.valor_para(m, p.oferta, nec)
        local da = valor_entregue(m, p.pedido, nec)
        if recebe >= da * dif.margem_troca then
            return true, M('ia.motivo.troca_boa', {recebe = math.floor(recebe), da = math.floor(da)}), p.pedido
        end
        return false, M('ia.motivo.troca_ruim', {recebe = math.floor(recebe), da = math.floor(da)})
    elseif p.tipo == 'acordo' then
        if not m then return false, M('ia.nao_negocia') end
        -- p.entrega = o que quem propõe manda (a IA recebe); p.recebe = o que a IA manda
        if not pode_entregar(m, p.recebe, 2) then return false, M('ia.motivo.sem_estoque') end
        local nec = necessidades(m)
        local recebe = valor_recebido_linhas(p.entrega, nec)
        local da = valor_entregue(m, p.recebe, nec)
        if recebe >= da * dif.margem_troca then
            return true, M('ia.motivo.troca_boa', {recebe = math.floor(recebe), da = math.floor(da)})
        end
        return false, M('ia.motivo.troca_ruim', {recebe = math.floor(recebe), da = math.floor(da)})
    end
    return false, M('ia.nao_negocia')
end

-------------------------------------------------------------------------------
-- Iniciativa
-------------------------------------------------------------------------------

local function recusada_recente(mem, alvo, tipo, dia)
    local d = mem.recusas and mem.recusas[alvo .. ':' .. tipo]
    return d and dia - d < DIAS_RECUSA
end

local function proposta_pendente(pub, de, para, tipo)
    for _, p in ipairs(pub.propostas or {}) do
        if p.de == de and p.para == para and (not tipo or p.tipo == tipo) then return true end
    end
    return false
end

local function vizinhos(territorios, a, b)
    for _, f in ipairs(mapa.fronteira_do_reino(territorios or {}, a)) do
        if f.dono == b then return true end
    end
    return false
end

-- monta uma troca: o que pedir (de quem tem) e o que oferecer (das sobras), ou nil
local function montar_troca(visao, alvo, nec)
    local m = visao.modelo
    local mercado = visao.mercados and visao.mercados[alvo] or {}
    -- 1) o que falta e o alvo tem
    local pedido, valor_pedido, falta_cat
    local cons = simulacao.consumo(m)
    for _, cat in ipairs(censo.RECURSOS) do
        if (nec[cat] or 1) >= 1.4 then
            for _, g in ipairs(mercado) do
                if categoria_da_chave(g.chave) == cat and (g.quantidade or 0) > 0 then
                    local un = ai_unidades(g.chave)
                    local quero = math.ceil(10 / un)
                    if cat == 'alimentos' or cat == 'bebida' then quero = math.ceil(cons[cat] * DIAS_TROCA / un) end
                    local q = math.max(1, math.min(quero, g.quantidade, MAX_ITENS_TROCA))
                    local unit = (g.valor or 0) / math.max(1, g.quantidade)
                    pedido = {{chave = g.chave, nome = g.nome, quantidade = q, valor_unit = unit}}
                    valor_pedido = q * (unit > 0 and unit or valor_linha({chave = g.chave, quantidade = 1}))
                    falta_cat = cat
                    break
                end
            end
        end
        if pedido then break end
    end
    if not pedido then return nil end
    -- 2) oferta: sobras (necessidade <= 1) que cubram o valor com folga
    local alvo_valor = valor_pedido * 1.1
    local oferta, total = {}, 0
    local mercado_meu = simulacao.mercado(m)
    for _, g in ipairs(mercado_meu) do
        if g.categoria ~= falta_cat and (nec[g.categoria] or 1) <= 1 and total < alvo_valor then
            local unit = g.valor / g.quantidade
            local q = math.min(g.quantidade, math.ceil((alvo_valor - total) / unit), MAX_ITENS_TROCA)
            if q > 0 then
                oferta[#oferta + 1] = {chave = g.chave, quantidade = q}
                total = total + q * unit
            end
        end
    end
    if total < valor_pedido then return nil end
    return pedido, oferta, falta_cat
end

-- unidades da categoria que um item da chave representa
function ai_unidades(chave)
    local cat = simulacao.CHAVES[chave]
    if cat then return simulacao.CATALOGO[cat].unidades end
    local it = item_da_chave(chave)
    if it and it.conteudo then it = it.conteudo[1] end
    return math.max(1, tonumber(it and it.pilha) or 1)
end

-- decisões do dia. visao = {eu, dia, modelo, diplo (público), reinos = {[r] = {humano, ausente}},
--                            mercados = {[r] = grupos}, territorios}
-- mem = memória do agente (salva junto da sala); params = {dif, agr}
-- Retorna lista de ações {tipo, dados, motivo, alvo} e lista de registros para o log
function decidir(visao, mem, params)
    local acoes, log = {}, {}
    local eu, dia, m, pub = visao.eu, visao.dia, visao.modelo, visao.diplo
    mem.recusas = mem.recusas or {}
    local function registrar(acao, alvo, motivo) log[#log + 1] = {dia = dia, reino = eu, acao = acao, alvo = alvo, motivo = motivo} end

    -- reorganiza o trabalho todo dia, devagar (como um humano movendo poucos anões por vez)
    if m then
        m.foco = foco_desejado(m, params.agr)
        simulacao.reorganizar(m, 1)
    end
    if (mem.proxima or 0) > dia then return acoes, log end
    mem.proxima = dia + params.dif.dias_reavaliar
    if not m then return acoes, log end

    local nec = necessidades(m)
    local outros = {}
    for r in pairs(visao.reinos or {}) do if r ~= eu then outros[#outros + 1] = r end end
    table.sort(outros)

    -- 1) em guerra: tentar a paz (agressivos tentam menos)
    for _, r in ipairs(outros) do
        local rel = diplo.relacao_publica(pub, eu, r)
        if rel.estado == 'guerra' and not proposta_pendente(pub, eu, r, 'paz') and not recusada_recente(mem, r, 'paz', dia)
                and ((dia // params.dif.dias_reavaliar) % 10) / 10 < params.agr.paz then
            acoes[#acoes + 1] = {tipo = 'propor', alvo = r, dados = {para = r, tipo = 'paz'},
                                 motivo = M('ia.motivo.quer_paz', {reino = R(r)})}
            return acoes, log
        end
    end

    -- 2) faltas: troca com quem tem (reino em paz, não ausente)
    local faltas = {}
    for _, c in ipairs(censo.RECURSOS) do if (nec[c] or 1) >= 1.4 then faltas[#faltas + 1] = c end end
    if #faltas > 0 then
        for _, r in ipairs(outros) do
            local info = visao.reinos[r] or {}
            local rel = diplo.relacao_publica(pub, eu, r)
            if rel.estado ~= 'guerra' and not info.ausente and not proposta_pendente(pub, eu, r)
                    and not recusada_recente(mem, r, 'troca', dia) then
                local pedido, oferta, cat = montar_troca(visao, r, nec)
                if pedido then
                    acoes[#acoes + 1] = {tipo = 'propor', alvo = r,
                        dados = {para = r, tipo = 'troca', oferta_selecao = oferta, pedido = pedido},
                        motivo = M('ia.motivo.falta', {recurso = '@recurso.' .. cat, reino = R(r)})}
                    return acoes, log
                end
            end
        end
        registrar('sem_parceiro', nil, M('ia.motivo.sem_parceiro', {recurso = '@recurso.' .. faltas[1]}))
    end

    -- 3) diplomacia: passagem com vizinhos, aliança com quem tem boa reputação
    for _, r in ipairs(outros) do
        local rel = diplo.relacao_publica(pub, eu, r)
        local rep = diplo.reputacao(pub, r)
        if rel.estado ~= 'guerra' and not (visao.reinos[r] or {}).ausente and not proposta_pendente(pub, eu, r) then
            if not rel.passagem and not rel.alianca and vizinhos(visao.territorios, eu, r) and rep >= 40
                    and not recusada_recente(mem, r, 'passagem', dia) then
                acoes[#acoes + 1] = {tipo = 'propor', alvo = r, dados = {para = r, tipo = 'passagem'},
                                     motivo = M('ia.motivo.vizinho', {reino = R(r)})}
                return acoes, log
            end
            if rel.passagem and not rel.alianca and rep >= 70 and params.agr.soldados < 0.15
                    and not recusada_recente(mem, r, 'alianca', dia) then
                acoes[#acoes + 1] = {tipo = 'propor', alvo = r, dados = {para = r, tipo = 'alianca'},
                                     motivo = M('ia.motivo.confia', {reino = R(r), rep = rep})}
                return acoes, log
            end
        end
    end
    return acoes, log
end

-- a sala avisa o resultado de uma proposta da IA (para não insistir)
function lembrar_recusa(mem, alvo, tipo, dia)
    mem.recusas = mem.recusas or {}
    mem.recusas[alvo .. ':' .. tipo] = dia
end
