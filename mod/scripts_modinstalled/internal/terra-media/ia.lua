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
local tecnologias = reqscript('internal/terra-media/tecnologias')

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
FOLGA_AMBICAO = 1.25             -- v0.11: vizinho este tanto mais fraco desperta a ambição de conquista (objetivo atacar)...
DESCONTO_AMBICAO = 0.5           -- ...e com esse objetivo o ultimato exige só metade da vantagem
-- quanto o outro precisa ser mais forte para a IA ceder (× 1/agr.paz: pacíficos cedem antes)
RAZAO_CEDER = 2
FORCA_ESTIMADA = 16              -- força por soldado de um exército inimigo visto pelos batedores (só o número é público)
DIAS_OBJETIVO = 28               -- objetivos de médio prazo reavaliados a cada mês (05-ia)
RAZAO_RECUO = 0.8                -- exército da IA recua se a defesa estimada do alvo passar disso da sua força
FRACAO_REFORCO = 0.5             -- parte dos soldados que vai reforçar um aliado
MAX_CONVOCADOS = 0.3             -- fração dos adultos que pega em armas numa emergência
DESCONTO_AMEACA = 0.6            -- v0.17 (D-55): contra quem está perto de vencer, a vantagem exigida cai a isto
BONUS_OBJETIVO_AMEACA = 1.0      -- ...e o objetivo "atacar" ganha este peso se ele for vizinho

-- Personalidades (IA-10, RAC-08): por povo/cultura. ataque multiplica a vantagem exigida para atacar (menor =
-- ataca antes); soldados, o recrutamento; paz, a vontade de fazer as pazes; comercio, a disposição para trocar;
-- expansao, o interesse em ocupar regiões livres; defesa_aliados, o reforço aos aliados; ramos, o peso de cada
-- ramo de tecnologia; especializacao, a escolhida.
PERSONALIDADES = {
    erebor = {tipo = 'mercantil', ataque = 1.15, soldados = 1.0, paz = 1.0, comercio = 1.5, expansao = 1.0,
              defesa_aliados = 1.0, especializacao = 'economica',
              ramos = {economica = 1.5, militar = 1.0, cultural = 0.8, cientifica = 1.0},
              estruturas = {'forja', 'mercado', 'fundicao'}},
    gondor = {tipo = 'guardia', ataque = 1.25, soldados = 1.1, paz = 1.2, comercio = 1.1, expansao = 1.0,
              defesa_aliados = 1.6, especializacao = 'militar',
              ramos = {economica = 1.0, militar = 1.4, cultural = 1.0, cientifica = 0.9},
              estruturas = {'quartel', 'muralha', 'mercado'}},
    lothlorien = {tipo = 'defensiva', ataque = 1.6, soldados = 0.8, paz = 1.5, comercio = 0.9, expansao = 1.0,
                  defesa_aliados = 1.2, especializacao = 'cultural',
                  ramos = {economica = 1.0, militar = 0.9, cultural = 1.5, cientifica = 1.2},
                  estruturas = {'templo', 'biblioteca'}},
    mordor = {tipo = 'expansionista', ataque = 0.8, soldados = 1.4, paz = 0.5, comercio = 0.6, expansao = 1.6,
              defesa_aliados = 0.6, especializacao = 'militar',
              ramos = {economica = 0.8, militar = 1.6, cultural = 0.7, cientifica = 0.6},
              estruturas = {'quartel', 'forja'}},
}
local NEUTRA = {tipo = 'neutra', ataque = 1, soldados = 1, paz = 1, comercio = 1, expansao = 1, defesa_aliados = 1,
                especializacao = 'economica', ramos = {economica = 1, militar = 1, cultural = 1, cientifica = 1},
                estruturas = {}}
OBJETIVOS = {'crescer', 'armar', 'expandir', 'pesquisar', 'atacar'}
-- estruturas que todo reino quer ter cedo (a ordem é a prioridade)
ESTRUTURAS_BASE = {'fazenda', 'oficina', 'quartel', 'fundicao'}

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

-- distribuição de trabalho desejada conforme a situação (pers e objetivo: v0.11)
function foco_desejado(m, agr, em_guerra, pers, objetivo)
    local f = {}
    for k, v in pairs(simulacao.FOCO_PADRAO) do f[k] = v end
    f.soldados = (agr and agr.soldados or f.soldados) * ((pers or NEUTRA).soldados or 1)
    if em_guerra then f.soldados = f.soldados + MOBILIZACAO_GUERRA end
    if objetivo == 'armar' then f.soldados, f.metalurgicos = f.soldados + 0.05, f.metalurgicos + 0.04 end
    if objetivo == 'crescer' then f.trabalhadores = f.trabalhadores + 0.06 end
    if objetivo == 'pesquisar' then f.artesaos, f.nobres = f.artesaos + 0.03, f.nobres + 0.02 end
    local dias = simulacao.abastecimento(m) or 999
    if dias < 20 then f.trabalhadores = f.trabalhadores + 0.30
    elseif dias < 45 then f.trabalhadores = f.trabalhadores + 0.15
    elseif dias > 250 then f.trabalhadores = f.trabalhadores - 0.08 end
    if m.rec.minerio > 40 and m.rec.ferro < 20 then f.metalurgicos = f.metalurgicos + 0.06 end
    if m.rec.minerio < 5 then f.mineiros = f.mineiros + 0.05 end
    local soma = 0
    for _, v in pairs(f) do soma = soma + math.max(0, v) end
    for k, v in pairs(f) do f[k] = math.max(0, v) / soma end
    -- v0.17: povo que precisa de chefes e guerreiros (orcs, regra "hierarquia") mantém a fração mínima deles
    local org = (pers or NEUTRA).organizacao
    if org and f.soldados + f.nobres < org then
        local falta = org - f.soldados - f.nobres
        local resto = 1 - f.soldados - f.nobres
        for k, v in pairs(f) do
            if k ~= 'soldados' and k ~= 'nobres' then f[k] = v * math.max(0, resto - falta) / math.max(1e-9, resto) end
        end
        f.soldados = f.soldados + falta
    end
    -- equipar (IA-05): forja o que falta para os soldados
    local s = math.max(1, m.pop.soldados)
    if m.rec.armas < s and m.rec.armaduras >= s then f.armas = 0.8
    elseif m.rec.armaduras < s and m.rec.armas >= s then f.armas = 0.3
    else f.armas = 0.5 end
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
local function montar_troca(visao, alvo, nec, limiar)
    limiar = limiar or 1.4
    local m = visao.modelo
    local mercado = visao.mercados and visao.mercados[alvo] or {}
    -- 1) o que falta e o alvo tem
    local pedido, valor_pedido, falta_cat
    local cons = simulacao.consumo(m)
    for _, cat in ipairs(censo.RECURSOS) do
        if (nec[cat] or 1) >= limiar then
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

-------------------------------------------------------------------------------
-- Personalidade, objetivos e ruído (IA-08, IA-10, RAC-08)
-------------------------------------------------------------------------------

-- personalidade do povo ajustada pela situação: o mais fraco fica acuado (defensivo), o líder com folga fica
-- cauteloso, quem tem muitos inimigos na fronteira recruta mais
function personalidade(reino, visao)
    local base = PERSONALIDADES[reino] or NEUTRA
    local p = {}
    for k, v in pairs(base) do p[k] = v end
    p.situacao = 'normal'
    local poder = (visao or {}).poderes or {}
    local meu, outros, mais_fraco = poder[reino], 0, true
    for r, v in pairs(poder) do
        if r ~= reino then
            outros = outros + 1
            if meu and v < meu then mais_fraco = false end
        end
    end
    if meu and outros > 0 and mais_fraco then
        p.ataque, p.soldados, p.situacao = p.ataque * 1.3, p.soldados * 1.15, 'acuado'
    end
    local pl = (visao or {}).placar
    if pl and pl[1] and pl[2] and pl[1].reino == reino and (pl[1].total or 0) - (pl[2].total or 0) > 15 then
        p.ataque, p.situacao = p.ataque * 1.1, 'lider'
    end
    local inimigos = 0
    for _, f in ipairs(mapa.fronteira_do_reino((visao or {}).territorios or {}, reino)) do
        if f.dono and f.dono ~= reino and diplo.em_guerra((visao or {}).diplo, reino, f.dono) then inimigos = inimigos + 1 end
    end
    if inimigos >= 2 then p.soldados = p.soldados * 1.1 end
    return p
end

-- ruído determinístico da avaliação (dificuldade fácil erra mais): 1 ± ruido
local function ruido(mem, intensidade)
    if not intensidade or intensidade <= 0 then return 1 end
    mem.rng = ((mem.rng or 12345) * 1103515245 + 12345) % 2147483648
    return 1 + intensidade * (mem.rng / 2147483648 - 0.5) * 2
end

local function em_guerra_alguem(visao)
    for r in pairs(visao.reinos or {}) do
        if r ~= visao.eu and diplo.relacao_publica(visao.diplo, visao.eu, r).estado == 'guerra' then return true end
    end
    return false
end

-- objetivo de médio prazo (05-ia): reavaliado a cada mês para evitar comportamento errático
function escolher_objetivo(visao, mem, pers, params, ameacado)
    local m = visao.modelo
    local u = {}
    local dias = simulacao.abastecimento(m) or 999
    u.crescer = (dias < 60 and 2 or 0.6) + (m.pop.total < 20 and 0.8 or 0)
    local mais_forte = false
    local meu = (visao.poderes or {})[visao.eu] or 0
    for r, v in pairs(visao.poderes or {}) do
        if r ~= visao.eu and v > meu * 1.5 and vizinhos_publico(visao, r) then mais_forte = true end
    end
    u.armar = ((em_guerra_alguem(visao) and 1.6 or 0.4) + (ameacado and 1.5 or 0) + (mais_forte and 0.6 or 0)) * pers.soldados
    u.expandir = (#(visao.ocupaveis or {}) > 0 and cabe_regiao(visao, pers) and 0.9 or 0) * pers.expansao
    local r_max = 0
    for _, v in pairs(pers.ramos) do r_max = math.max(r_max, v) end
    u.pesquisar = visao.tec and 0.8 * r_max or 0
    -- atacar: um inimigo bem mais fraco; ou, em paz, um vizinho mais fraco que não é aliado (ambição de conquista:
    -- pesa a personalidade e a agressividade da partida; com esse objetivo o ultimato sai com vantagem menor)
    local alvo_fraco, vizinho_fraco = false, false
    for r, v in pairs(visao.poderes or {}) do
        if r ~= visao.eu then
            local rel = diplo.relacao_publica(visao.diplo, visao.eu, r)
            if rel.estado == 'guerra' and v * 1.5 < meu then alvo_fraco = true end
            if rel.estado ~= 'guerra' and not rel.alianca and v * FOLGA_AMBICAO < meu and vizinhos_publico(visao, r) then
                vizinho_fraco = true
            end
        end
    end
    local agr_ataque = (params.agr and params.agr.ataque) or 1.6
    u.atacar = ((alvo_fraco and 1.2 or 0) + (vizinho_fraco and 0.9 * 1.6 / agr_ataque or 0)) / pers.ataque
    local am = visao.ameaca
    if am and am ~= visao.eu and vizinhos_publico(visao, am)
            and not diplo.relacao_publica(visao.diplo, visao.eu, am).alianca then
        u.atacar = u.atacar + BONUS_OBJETIVO_AMEACA
    end
    local melhor, valor = 'crescer', -1
    for _, o in ipairs(OBJETIVOS) do
        local v = u[o] * ruido(mem, params.dif.ruido)
        if v > valor then melhor, valor = o, v end
    end
    return melhor
end

function vizinhos_publico(visao, r)
    for _, f in ipairs(mapa.fronteira_do_reino(visao.territorios or {}, visao.eu)) do
        if f.dono == r then return true end
    end
    return false
end

-------------------------------------------------------------------------------
-- Tecnologias e obras (IA-04)
-------------------------------------------------------------------------------

local PESO_OBJETIVO_RAMO = {armar = 'militar', crescer = 'economica', pesquisar = 'cientifica', atacar = 'militar'}

-- utilidade de uma tecnologia para a personalidade e o objetivo do momento
local function utilidade_tec(t, pers, objetivo)
    local u = pers.ramos[t.ramo] or 1
    if PESO_OBJETIVO_RAMO[objetivo] == t.ramo then u = u * 1.5 end
    if t.legado then u = u * 2.5 end
    if t.raca then u = u * 1.2 end
    -- v0.17: o que acelera a pesquisa vale mais cedo para todos (antes um povo pouco "científico" deixava a
    -- escrita para o fim e chegava ao legado meses depois só por isso)
    if t.efeitos and t.efeitos.pesquisa then u = math.max(u, 1.2) * 1.5 end
    local custo = 0
    for k, q in pairs(t.custo or {}) do custo = custo + q * (simulacao.VALOR[k] or 1) end
    return u / (1 + custo / 2000 + t.dias / 84)
end

-- próxima pesquisa (ação da API da sala) ou, se faltar só uma estrutura, a estrutura desejada
function escolher_pesquisa(visao, mem, pers, params)
    local m, eu, est = visao.modelo, visao.eu, visao.tec
    if not (m and est) or est.atual then return nil end
    local rec = simulacao.gastavel(m)
    local melhor, valor, falta_estrutura, valor_falta
    for _, t in ipairs(tecnologias.do_reino(eu)) do
        if not est.feitas[t.id] then
            local ctx = {reino = eu, estado = est, estruturas = m.estruturas, pop = m.pop, rec = rec}
            local ok, motivo = tecnologias.pode_pesquisar(t.id, ctx)
            local u = utilidade_tec(t, pers, mem.objetivo) * ruido(mem, params.dif.ruido)
            if ok then
                if not valor or u > valor then melhor, valor = t, u end
            elseif motivo and motivo.k == 'tec.motivo.estrutura' then
                -- só falta a estrutura? (requisitos de tecnologia cumpridos)
                local requisitos = true
                for _, r in ipairs(t.requer or {}) do if not est.feitas[r] then requisitos = false end end
                if requisitos and (not valor_falta or u > valor_falta) then
                    for _, s in ipairs(t.estruturas or {}) do
                        if (m.estruturas[s] or 0) <= 0 then falta_estrutura, valor_falta = s, u break end
                    end
                end
            end
        end
    end
    if melhor then
        return {tipo = 'pesquisar', dados = {tec = melhor.id},
                motivo = M('ia.motivo.pesquisa', {tec = '@tec.' .. melhor.id .. '.nome', ramo = '@tec.ramo.' .. melhor.ramo})}
    end
    mem.quer_estrutura = falta_estrutura
end

-- estrutura a construir no modelo (uma obra por vez)
function escolher_obra(visao, mem, pers)
    local m = visao.modelo
    if not m or m.obra then return nil end
    local function pode(id) return (tecnologias.pode_construir(id, m.estruturas, m.obra, simulacao.gastavel(m))) end
    if mem.quer_estrutura and pode(mem.quer_estrutura) then return mem.quer_estrutura end
    for _, id in ipairs(ESTRUTURAS_BASE) do if pode(id) then return id end end
    if mem.alerta and pode('muralha') then return 'muralha' end
    for _, id in ipairs(pers.estruturas or {}) do if pode(id) then return id end end
    if (simulacao.abastecimento(m) or 0) > 90 then
        for _, e in ipairs(tecnologias.ESTRUTURAS) do if pode(e.id) then return e.id end end
    end
end

-------------------------------------------------------------------------------
-- Ameaças, reforço, recuo e expansão (IA-05..07, GUE-12)
-------------------------------------------------------------------------------

-- exércitos inimigos vindo para as minhas regiões (batedores: só o que é público), dentro da antecedência da
-- dificuldade. Retorna {{ex, regiao, chega, forca, defesa}}
function perceber_ameacas(visao, params)
    local m, eu = visao.modelo, visao.eu
    local l = {}
    if not m then return l end
    local resumo = simulacao.resumo(m)
    for _, ex in ipairs((visao.guerra or {}).exercitos or {}) do
        if ex.alvo == eu and ex.reino ~= eu and ex.objetivo ~= 'defender' and ex.fase == 'marcha'
                and (ex.dias_restantes or 99) <= (params.dif.antecipa or 10) then
            local def = guerra.defesa_da_regiao(eu, resumo, ex.destino, nil, visao.bonus)
            l[#l + 1] = {ex = ex, regiao = ex.destino, chega = ex.dias_restantes, forca = ex.n * FORCA_ESTIMADA,
                         defesa = def.n * def.forca_media * def.mult, capital = def.capital}
        end
    end
    table.sort(l, function(a, b) return a.chega < b.chega end)
    return l
end

-- reação (IA-06): convoca civis, chama de volta o exército se a capital está em perigo, pede ajuda aos aliados
function reagir_ameacas(visao, mem, params, ameacas, registrar)
    local m, eu = visao.modelo, visao.eu
    local acoes = {}
    mem.convocou = mem.convocou or {}
    for _, a in ipairs(ameacas) do
        if a.forca > a.defesa * 0.8 and not mem.convocou[tostring(a.ex.id)] then
            mem.convocou[tostring(a.ex.id)] = visao.dia
            local fs = guerra.forca_media(eu, m.pop, m.rec)
            local precisa = math.ceil((a.forca - a.defesa) / math.max(1, fs)) + 1
            local adultos = m.pop.total - m.pop.criancas
            local k = simulacao.convocar(m, math.max(0, math.min(precisa, math.floor(adultos * MAX_CONVOCADOS))))
            registrar('ameaca', a.ex.reino, M('ia.motivo.ameaca', {reino = R(a.ex.reino), regiao = '@regiao.' .. a.regiao,
                                                                     dias = a.chega, n = k}))
            if a.capital and (params.dif.inteligencia or 2) >= 2 then
                for _, ex in ipairs((visao.guerra or {}).exercitos or {}) do
                    if ex.reino == eu and (ex.fase == 'marcha' or ex.fase == 'cerco' or ex.fase == 'guarnicao') then
                        acoes[#acoes + 1] = {tipo = 'recuar_exercito', alvo = ex.alvo, dados = {id = ex.id},
                                             motivo = M('ia.motivo.volta_defender', {regiao = '@regiao.' .. a.regiao})}
                    end
                end
            end
        end
    end
    return acoes
end

-- reforço a um aliado ameaçado (GUE-12): manda parte dos soldados guarnecer a região antes do inimigo chegar
function planejar_reforco(visao, mem, pers, params)
    local m, eu = visao.modelo, visao.eu
    if not m or (params.dif.inteligencia or 2) < 2 or pers.defesa_aliados < 1 then return nil end
    if m.pop.soldados < MIN_SOLDADOS_ATAQUE * 2 then return nil end
    for _, ex in ipairs((visao.guerra or {}).exercitos or {}) do
        if ex.reino == eu then return nil end                 -- um exército por vez
    end
    for _, ex in ipairs((visao.guerra or {}).exercitos or {}) do
        local aliado = ex.alvo
        if ex.fase == 'marcha' and ex.objetivo ~= 'defender' and aliado ~= eu and ex.reino ~= eu
                and diplo.relacao_publica(visao.diplo, eu, aliado).alianca and not (visao.derrotados or {})[aliado] then
            local n = math.floor(m.pop.soldados * FRACAO_REFORCO)
            local sup = guerra.suprimentos_necessarios(eu, n, ex.destino, visao.diplo, visao.territorios, visao.dia)
            if sup and sup.ida <= (ex.dias_restantes or 0) + 2 and m.rec.alimentos >= sup.alimentos
                    and m.rec.bebida >= sup.bebida then
                return {tipo = 'formar_exercito', alvo = aliado,
                        dados = {alvo = aliado, destino = ex.destino, objetivo = 'defender', postura = 'cautelosa',
                                 recuo = 0.5, n = n},
                        motivo = M('ia.motivo.reforco', {reino = R(aliado), regiao = '@regiao.' .. ex.destino,
                                                         inimigo = R(ex.reino)})}
            end
        end
    end
end

-- recuo (IA-05): o alvo ficou forte demais para o exército que está marchando
function planejar_recuo(visao, params)
    local eu = visao.eu
    if (params.dif.inteligencia or 2) < 3 then return nil end
    for _, ex in ipairs((visao.guerra or {}).exercitos or {}) do
        if ex.reino == eu and ex.fase == 'marcha' and ex.objetivo ~= 'defender' and (visao.resumos or {})[ex.alvo] then
            local def = guerra.defesa_da_regiao(ex.alvo, visao.resumos[ex.alvo], ex.destino)
            local deles = def.n * def.forca_media * def.mult
            local nosso = ex.n * FORCA_ESTIMADA
            if deles > 0 and nosso / deles < RAZAO_RECUO then
                return {tipo = 'recuar_exercito', alvo = ex.alvo, dados = {id = ex.id},
                        motivo = M('ia.motivo.recuo', {regiao = '@regiao.' .. ex.destino})}
            end
        end
    end
end

-- v0.17 (D-53): ainda cabe mais uma região sem sobre-extensão? Expansionistas aceitam uma além do limite.
FOLGA_EXPANSIONISTA = 1.5        -- personalidade com expansao >= isto aceita +1 região
function cabe_regiao(visao, pers)
    if not visao.limite_regioes then return true end
    local folga = (pers and pers.expansao or 1) >= FOLGA_EXPANSIONISTA and 1 or 0
    return (visao.regioes or 0) + (visao.ocupando or 0) < visao.limite_regioes + folga
end

-- expansão (IA-07): ocupa a região livre vizinha que mais rende
function planejar_expansao(visao, mem, pers, params)
    local m = visao.modelo
    if not m or #(visao.ocupaveis or {}) == 0 or (visao.ocupando or 0) > 0 then return nil end
    if not cabe_regiao(visao, pers) then return nil end
    if mem.objetivo ~= 'expandir' and ruido(mem, 0.5) * pers.expansao < 1.1 then return nil end
    if tecnologias.falta_recurso(visao.custo_ocupar or {}, simulacao.gastavel(m)) then return nil end
    local melhor, valor
    for _, regiao in ipairs(visao.ocupaveis) do
        local reg = mapa.regiao(regiao)
        local v = 0
        for cat, q in pairs((reg and simulacao.RENDA_TERRENO[reg.terreno]) or {}) do v = v + q * (simulacao.VALOR[cat] or 1) end
        v = v * ruido(mem, params.dif.ruido)
        if not valor or v > valor then melhor, valor = regiao, v end
    end
    if not melhor then return nil end
    return {tipo = 'ocupar', dados = {regiao = melhor},
            motivo = M('ia.motivo.expansao', {regiao = '@regiao.' .. melhor})}
end

-------------------------------------------------------------------------------
-- Decisões do dia
-------------------------------------------------------------------------------

-- decisões do dia. visao = {eu, dia, modelo, diplo (público), reinos = {[r] = {humano, ausente}},
--                            mercados = {[r] = grupos}, territorios, guerra, resumos, derrotados,
--                            v0.11: tec (estado de pesquisa próprio), bonus, poderes, placar, ocupaveis, ocupando,
--                            custo_ocupar}
-- mem = memória do agente (salva junto da sala); params = {dif, agr}
-- Retorna lista de ações {tipo, dados, motivo, alvo} e lista de registros para o log
function decidir(visao, mem, params)
    local acoes, log = {}, {}
    local eu, dia, m, pub = visao.eu, visao.dia, visao.modelo, visao.diplo
    mem.recusas = mem.recusas or {}
    local function registrar(acao, alvo, motivo) log[#log + 1] = {dia = dia, reino = eu, acao = acao, alvo = alvo, motivo = motivo} end
    local pers = personalidade(eu, visao)
    local em_guerra = em_guerra_alguem(visao)

    -- todo dia: percebe ameaças, reorganiza o trabalho devagar, cuida das obras e da pesquisa
    local ameacas = m and perceber_ameacas(visao, params) or {}
    if #ameacas > 0 then mem.alerta = dia elseif mem.alerta and dia - mem.alerta > 56 then mem.alerta = nil end
    if m then
        m.foco = foco_desejado(m, params.agr, em_guerra or mem.alerta ~= nil, pers, mem.objetivo)
        simulacao.reorganizar(m, 1)
        if visao.tec then
            local obra = escolher_obra(visao, mem, pers)
            if obra and simulacao.construir(m, obra) then
                registrar('construir', nil, M('ia.motivo.construir', {estrutura = '@estrutura.' .. obra}))
            end
        end
        if #ameacas > 0 then
            for _, a in ipairs(reagir_ameacas(visao, mem, params, ameacas, registrar)) do acoes[#acoes + 1] = a end
        end
        if visao.tec then
            if not visao.tec.esp then
                acoes[#acoes + 1] = {tipo = 'especializar', dados = {ramo = pers.especializacao},
                                     motivo = M('ia.motivo.especializa', {ramo = '@tec.ramo.' .. pers.especializacao,
                                                                          tipo = '@ia.pers.' .. pers.tipo})}
            end
            local p = escolher_pesquisa(visao, mem, pers, params)
            if p then acoes[#acoes + 1] = p end
        end
    end
    if (mem.proxima or 0) > dia then return acoes, log end
    mem.proxima = dia + params.dif.dias_reavaliar
    if not m then return acoes, log end

    -- objetivo de médio prazo (a cada mês)
    if not mem.objetivo or dia - (mem.dia_objetivo or -999) >= DIAS_OBJETIVO then
        local o = escolher_objetivo(visao, mem, pers, params, mem.alerta ~= nil)
        if o ~= mem.objetivo then
            registrar('objetivo', nil, M('ia.motivo.objetivo', {objetivo = '@ia.objetivo.' .. o,
                                                                 situacao = '@ia.situacao.' .. pers.situacao}))
        end
        mem.objetivo, mem.dia_objetivo = o, dia
    end

    local nec = necessidades(m)
    local outros = {}
    for r in pairs(visao.reinos or {}) do if r ~= eu then outros[#outros + 1] = r end end
    table.sort(outros)
    local function fim(a) acoes[#acoes + 1] = a return acoes, log end

    -- 0) recuar de um alvo que ficou forte demais
    local recuo = planejar_recuo(visao, params)
    if recuo then return fim(recuo) end

    -- 0a) em guerra: atacar onde a vantagem compensa (pela mesma API de um humano: formar_exercito)
    local ataque = planejar_ataque(visao, params, pers)
    if ataque then return fim(ataque) end

    -- 0b) em guerra: chamar os aliados que ainda não lutam (DIP-07)
    local chamado = chamar_aliados(visao, mem, outros)
    if chamado then return fim(chamado) end

    -- 0c) aliado ameaçado: mandar reforço (GUE-12)
    local reforco = planejar_reforco(visao, mem, pers, params)
    if reforco then return fim(reforco) end

    -- 1) em guerra: tentar a paz (agressivos tentam menos; a personalidade pesa)
    for _, r in ipairs(outros) do
        local rel = diplo.relacao_publica(pub, eu, r)
        if rel.estado == 'guerra' and not proposta_pendente(pub, eu, r, 'paz') and not recusada_recente(mem, r, 'paz', dia)
                and ((dia // params.dif.dias_reavaliar) % 10) / 10 < params.agr.paz * pers.paz then
            return fim({tipo = 'propor', alvo = r, dados = {para = r, tipo = 'paz'},
                        motivo = M('ia.motivo.quer_paz', {reino = R(r)})})
        end
    end

    -- 1b) objetivo de conquista: o ultimato vem antes do comércio e da colonização (senão nunca sai)
    if mem.objetivo == 'atacar' then
        local u = planejar_ultimato(visao, mem, params, outros, pers)
        if u then return fim(u) end
    end

    -- 2) faltas: troca com quem tem (reino em paz, não ausente); mercantis trocam com menos falta
    local limiar = pers.comercio >= 1.4 and 1.2 or 1.4
    local faltas = {}
    for _, c in ipairs(censo.RECURSOS) do if (nec[c] or 1) >= limiar then faltas[#faltas + 1] = c end end
    if #faltas > 0 and pers.comercio >= 0.6 then
        for _, r in ipairs(outros) do
            local info = visao.reinos[r] or {}
            local rel = diplo.relacao_publica(pub, eu, r)
            if rel.estado ~= 'guerra' and not info.ausente and not proposta_pendente(pub, eu, r)
                    and not recusada_recente(mem, r, 'troca', dia) then
                local pedido, oferta, cat = montar_troca(visao, r, nec, limiar)
                if pedido then
                    return fim({tipo = 'propor', alvo = r,
                        dados = {para = r, tipo = 'troca', oferta_selecao = oferta, pedido = pedido},
                        motivo = M('ia.motivo.falta', {recurso = '@recurso.' .. cat, reino = R(r)})})
                end
            end
        end
        registrar('sem_parceiro', nil, M('ia.motivo.sem_parceiro', {recurso = '@recurso.' .. faltas[1]}))
    end

    -- 2b) expansão: ocupar uma região livre vizinha (IA-07)
    local expansao = planejar_expansao(visao, mem, pers, params)
    if expansao then return fim(expansao) end

    -- 3a) forte demais perto de um vizinho fraco: ultimato (DIP-05)
    local ultimato = planejar_ultimato(visao, mem, params, outros, pers)
    if ultimato then return fim(ultimato) end

    -- 3) diplomacia: passagem com vizinhos, aliança com quem tem boa reputação
    for _, r in ipairs(outros) do
        local rel = diplo.relacao_publica(pub, eu, r)
        local rep = diplo.reputacao(pub, r)
        if rel.estado ~= 'guerra' and not (visao.reinos[r] or {}).ausente and not proposta_pendente(pub, eu, r) then
            if not rel.passagem and not rel.alianca and vizinhos(visao.territorios, eu, r) and rep >= 40
                    and not recusada_recente(mem, r, 'passagem', dia) then
                return fim({tipo = 'propor', alvo = r, dados = {para = r, tipo = 'passagem'},
                            motivo = M('ia.motivo.vizinho', {reino = R(r)})})
            end
            if rel.passagem and not rel.alianca and rep >= 70 and params.agr.soldados * pers.soldados < 0.15
                    and not recusada_recente(mem, r, 'alianca', dia) then
                return fim({tipo = 'propor', alvo = r, dados = {para = r, tipo = 'alianca'},
                            motivo = M('ia.motivo.confia', {reino = R(r), rep = rep})})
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
function planejar_ataque(visao, params, pers)
    local m, eu = visao.modelo, visao.eu
    if not m or m.pop.soldados < MIN_SOLDADOS_ATAQUE then return nil end
    for _, ex in ipairs((visao.guerra or {}).exercitos or {}) do
        if ex.reino == eu then return nil end            -- um exército por vez
    end
    local n = math.floor(m.pop.soldados * FRACAO_ATAQUE)
    if n < MIN_SOLDADOS_ATAQUE then return nil end
    local meu = n * guerra.forca_media(eu, m.pop, m.rec)
    local exigencia0 = ((params.agr and params.agr.ataque) or 1.6) * ((pers or NEUTRA).ataque or 1)
    local regioes = {}
    for regiao in pairs(visao.territorios or {}) do regioes[#regioes + 1] = regiao end
    table.sort(regioes)
    local melhor
    for _, regiao in ipairs(regioes) do
        local dono = visao.territorios[regiao]
        if dono ~= eu and not (visao.derrotados or {})[dono] and diplo.em_guerra(visao.diplo, eu, dono)
                and (visao.resumos or {})[dono] then
            local def = guerra.defesa_da_regiao(dono, visao.resumos[dono], regiao, nil, (visao.bonus_outros or {})[dono])
            local razao = meu / math.max(1, def.n * def.forca_media * def.mult)
            local exigencia = dono == visao.ameaca and exigencia0 * DESCONTO_AMEACA or exigencia0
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
function planejar_ultimato(visao, mem, params, outros, pers)
    local m, eu, pub, dia = visao.modelo, visao.eu, visao.diplo, visao.dia
    if not m then return nil end
    local meu = poder_modelo(eu, m) * (1 + (tonumber((visao.bonus or {}).forca) or 0))
    local exigencia = RAZAO_ULTIMATO * ((params.agr and params.agr.ataque) or 1.6) * ((pers or NEUTRA).ataque or 1)
    if mem.objetivo == 'atacar' then exigencia = exigencia * DESCONTO_AMBICAO end
    local fronteira = mapa.fronteira_do_reino(visao.territorios or {}, eu)
    table.sort(fronteira, function(a, b) return a.para < b.para end)
    for _, r in ipairs(outros) do
        local rel = diplo.relacao_publica(pub, eu, r)
        local resumo = (visao.resumos or {})[r]
        if resumo and rel.estado ~= 'guerra' and not rel.alianca and not rel.vassalo
                and not (visao.reinos[r] or {}).ausente and not proposta_pendente(pub, eu, r)
                and not recusada_recente(mem, r, 'ultimato', dia)
                and meu >= exigencia * (r == visao.ameaca and DESCONTO_AMEACA or 1)
                           * math.max(1, guerra.poder(r, resumo, (visao.bonus_outros or {})[r])) then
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
