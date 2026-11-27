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
local guerra = reqscript('internal/terra-media/guerra')

local function M(k, p) return {k = k, p = p} end
local function R(id) return '@reino.' .. tostring(id) end

DIAS_RECUSA = 84                 -- não repete a mesma proposta recusada por uma estação
DIAS_TROCA = 30                  -- uma troca cobre a falta de ~1 mês
MAX_ITENS_TROCA = 40             -- por linha de pedido
DIAS_ESTOQUE_BOM = 90
MIN_SOLDADOS_ATAQUE = 5          -- exército menor que isso não vale a marcha
FRACAO_ATAQUE = 0.8              -- parte dos soldados que sai (o resto guarda a casa)
MOBILIZACAO_GUERRA = 0.15        -- foco extra em soldados enquanto está em guerra
MIN_REP_CHAMADO = 40             -- aliado com fama pior que isso não arrasta a IA para a guerra (DIP-07)
RAZAO_ULTIMATO = 2.5             -- × agr.ataque: quanto mais forte a IA precisa ser para fazer um ultimato (DIP-05)
-- quanto o outro precisa ser mais forte para a IA ceder (× 1/agr.paz: pacíficos cedem antes)
RAZAO_CEDER = 2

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
function foco_desejado(m, agr, em_guerra)
    local f = {}
    for k, v in pairs(simulacao.FOCO_PADRAO) do f[k] = v end
    f.soldados = agr and agr.soldados or f.soldados
    if em_guerra then f.soldados = f.soldados + MOBILIZACAO_GUERRA end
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
    if p.tipo == 'chamado' or diplo.TIPOS_PROPOSTA[p.tipo] then
        return avaliar_guerra(visao, p, params, rep)
    end
    return false, M('ia.nao_negocia')
end

-- ultimato, tratados de guerra e chamado (DIP-05..07), pela razão de forças
function avaliar_guerra(visao, p, params, rep)
    local m, agr = visao.modelo, params.agr
    local pd = visao.poder or {}
    local eu = p.para
    local razao = (pd.de or 0) / math.max(1, pd.eu or 0)            -- quanto quem propõe é mais forte
    local ceder = RAZAO_CEDER / math.max(0.1, agr.paz or 0.6)
    local em_guerra = diplo.em_guerra(visao.diplo, eu, p.de)
    local function r1(x) return math.floor(x * 10 + 0.5) / 10 end
    local function cede(fator, linhas)
        if razao < ceder * fator then return false, M('ia.motivo.nao_cede', {reino = R(p.de), razao = r1(razao)}) end
        if linhas and not (m and pode_entregar(m, linhas, 2)) then return false, M('ia.motivo.sem_estoque') end
        return true, M('ia.motivo.cede', {reino = R(p.de), razao = r1(razao)})
    end
    if p.tipo == 'chamado' then
        if rep < MIN_REP_CHAMADO then return false, M('ia.reputacao_insuficiente') end
        if (pd.eu or 0) + (pd.de or 0) < (pd.inimigo or 0) then
            return false, M('ia.motivo.inimigo_forte', {reino = R(p.inimigo)})
        end
        return true, M('ia.motivo.chamado_aceito', {reino = R(p.de), inimigo = R(p.inimigo)})
    elseif p.tipo == 'ultimato' then
        if p.exige == 'tributo' then return cede(1, p.linhas) end
        return cede(1.5)
    elseif p.tipo == 'tributo' then
        if p.paga ~= eu then return true, M('ia.motivo.ganha_tratado') end
        if not em_guerra then return false, M('ia.nao_negocia') end
        return cede(1, p.linhas)
    elseif p.tipo == 'vassalagem' then
        if p.vassalo ~= eu then return true, M('ia.motivo.ganha_tratado') end
        if not em_guerra then return false, M('ia.nao_negocia') end
        return cede(1.5, p.linhas)
    elseif p.tipo == 'cessao' then
        if p.cedente ~= eu then return true, M('ia.motivo.ganha_tratado') end
        if not em_guerra then return false, M('ia.nao_negocia') end
        return cede(1)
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
    local em_guerra = false
    for r in pairs(visao.reinos or {}) do
        if r ~= eu and diplo.relacao_publica(pub, eu, r).estado == 'guerra' then em_guerra = true end
    end
    if m then
        m.foco = foco_desejado(m, params.agr, em_guerra)
        simulacao.reorganizar(m, 1)
    end
    if (mem.proxima or 0) > dia then return acoes, log end
    mem.proxima = dia + params.dif.dias_reavaliar
    if not m then return acoes, log end

    local nec = necessidades(m)
    local outros = {}
    for r in pairs(visao.reinos or {}) do if r ~= eu then outros[#outros + 1] = r end end
    table.sort(outros)

    -- 0) em guerra: atacar onde a vantagem compensa (pela mesma API de um humano: formar_exercito)
    local ataque = planejar_ataque(visao, params)
    if ataque then
        acoes[#acoes + 1] = ataque
        return acoes, log
    end

    -- 0b) em guerra: chamar os aliados que ainda não lutam (DIP-07)
    local chamado = chamar_aliados(visao, mem, outros)
    if chamado then
        acoes[#acoes + 1] = chamado
        return acoes, log
    end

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

    -- 3a) forte demais perto de um vizinho fraco: ultimato (DIP-05)
    local ultimato = planejar_ultimato(visao, mem, params, outros)
    if ultimato then
        acoes[#acoes + 1] = ultimato
        return acoes, log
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

-------------------------------------------------------------------------------
-- Guerra (v0.9)
-------------------------------------------------------------------------------

-- escolhe uma região inimiga que dá para tomar ou saquear: força própria / defesa estimada (batedores) acima da
-- exigência da agressividade, preferindo capitais e alvos perto. Retorna a ação ou nil
function planejar_ataque(visao, params)
    local m, eu = visao.modelo, visao.eu
    if not m or m.pop.soldados < MIN_SOLDADOS_ATAQUE then return nil end
    for _, ex in ipairs((visao.guerra or {}).exercitos or {}) do
        if ex.reino == eu then return nil end            -- um exército por vez
    end
    local n = math.floor(m.pop.soldados * FRACAO_ATAQUE)
    if n < MIN_SOLDADOS_ATAQUE then return nil end
    local meu = n * guerra.forca_media(eu, m.pop, m.rec)
    local exigencia = (params.agr and params.agr.ataque) or 1.6
    local regioes = {}
    for regiao in pairs(visao.territorios or {}) do regioes[#regioes + 1] = regiao end
    table.sort(regioes)
    local melhor
    for _, regiao in ipairs(regioes) do
        local dono = visao.territorios[regiao]
        if dono ~= eu and not (visao.derrotados or {})[dono] and diplo.em_guerra(visao.diplo, eu, dono)
                and (visao.resumos or {})[dono] then
            local def = guerra.defesa_da_regiao(dono, visao.resumos[dono], regiao)
            local razao = meu / math.max(1, def.n * def.forca_media * def.mult)
            local sup = guerra.suprimentos_necessarios(eu, n, regiao, visao.diplo, visao.territorios, visao.dia)
            local tem_comida = sup and (m.rec.alimentos >= sup.alimentos * 0.8 and m.rec.bebida >= sup.bebida * 0.8)
            if sup and tem_comida and razao >= exigencia then
                local valor = (def.capital and 3 or 1) * math.min(razao, 4) / sup.ida
                if not melhor or valor > melhor.valor then
                    melhor = {valor = valor, regiao = regiao, dono = dono, razao = razao}
                end
            end
        end
    end
    if not melhor then return nil end
    local objetivo = melhor.razao >= 2 and 'conquistar' or 'saquear'
    return {tipo = 'formar_exercito', alvo = melhor.dono,
            dados = {alvo = melhor.dono, destino = melhor.regiao, objetivo = objetivo, postura = 'equilibrada',
                     recuo = 0.5, n = n},
            motivo = M('ia.motivo.ataque', {reino = R(melhor.dono), regiao = '@regiao.' .. melhor.regiao,
                                            objetivo = '@guerra.objetivo.' .. objetivo,
                                            razao = math.floor(melhor.razao * 10 + 0.5) / 10})}
end

function chamar_aliados(visao, mem, outros)
    local pub, eu, dia = visao.diplo, visao.eu, visao.dia
    for _, inimigo in ipairs(outros) do
        if diplo.relacao_publica(pub, eu, inimigo).estado == 'guerra' and not (visao.derrotados or {})[inimigo] then
            for _, r in ipairs(outros) do
                local rel_ri = diplo.relacao_publica(pub, r, inimigo)
                if r ~= inimigo and diplo.relacao_publica(pub, eu, r).alianca and rel_ri.estado ~= 'guerra'
                        and not rel_ri.alianca and not (visao.reinos[r] or {}).ausente
                        and not (visao.derrotados or {})[r] and not proposta_pendente(pub, eu, r, 'chamado')
                        and not recusada_recente(mem, r, 'chamado', dia) then
                    return {tipo = 'propor', alvo = r, dados = {para = r, tipo = 'chamado', inimigo = inimigo},
                            motivo = M('ia.motivo.chama_aliado', {reino = R(r), inimigo = R(inimigo)})}
                end
            end
        end
    end
end

-- poder do próprio reino pelo modelo da IA (mesma conta de guerra.poder)
local function poder_modelo(eu, m)
    local civis = math.max(0, (m.pop.total or 0) - m.pop.soldados - (m.pop.criancas or 0))
    return m.pop.soldados * guerra.forca_media(eu, m.pop, m.rec) + civis * guerra.FORCA_CIVIL
end

-- muito mais forte que um vizinho em paz: exige uma região de fronteira sob ameaça de guerra (DIP-05)
function planejar_ultimato(visao, mem, params, outros)
    local m, eu, pub, dia = visao.modelo, visao.eu, visao.diplo, visao.dia
    if not m then return nil end
    local meu = poder_modelo(eu, m)
    local exigencia = RAZAO_ULTIMATO * ((params.agr and params.agr.ataque) or 1.6)
    local fronteira = mapa.fronteira_do_reino(visao.territorios or {}, eu)
    table.sort(fronteira, function(a, b) return a.para < b.para end)
    for _, r in ipairs(outros) do
        local rel = diplo.relacao_publica(pub, eu, r)
        local resumo = (visao.resumos or {})[r]
        if resumo and rel.estado ~= 'guerra' and not rel.alianca and not rel.vassalo
                and not (visao.reinos[r] or {}).ausente and not proposta_pendente(pub, eu, r)
                and not recusada_recente(mem, r, 'ultimato', dia)
                and meu >= exigencia * math.max(1, guerra.poder(r, resumo)) then
            for _, f in ipairs(fronteira) do
                if f.dono == r and f.para ~= mapa.capital(r) then
                    return {tipo = 'propor', alvo = r, dados = {para = r, tipo = 'ultimato', exige = 'regiao', regiao = f.para},
                            motivo = M('ia.motivo.ultimato', {reino = R(r), regiao = '@regiao.' .. f.para})}
                end
            end
        end
    end
end

-- a sala avisa o resultado de uma proposta da IA (para não insistir)
function lembrar_recusa(mem, alvo, tipo, dia)
    mem.recusas = mem.recusas or {}
    mem.recusas[alvo .. ':' .. tipo] = dia
end
