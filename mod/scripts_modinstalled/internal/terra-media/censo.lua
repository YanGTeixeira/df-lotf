--@ module = true
-- Censo do reino: transforma dados brutos (vindos do adaptador do DF) em um resumo estratégico.
-- Funções puras: não tocam em df.* — podem ser testadas com dados inventados.

local reinos = reqscript('internal/terra-media/reinos')
local tecnologias = reqscript('internal/terra-media/tecnologias')

-- profissões agrupadas (tokens de df.profession)
local GRUPOS_PROFISSAO = {
    mineiro = {MINER = true},
    metal = {METALSMITH = true, WEAPONSMITH = true, ARMORER = true, BLACKSMITH = true, METALCRAFTER = true,
             SMELTER = true, FURNACE_OPERATOR = true},
    artesao = {CARPENTER = true, MASON = true, CRAFTSMAN = true, WOODCRAFTER = true, STONECRAFTER = true,
               LEATHERWORKER = true, BONE_CARVER = true, WEAVER = true, CLOTHIER = true, GLASSMAKER = true,
               POTTER = true, GLAZER = true, WAX_WORKER = true, BOWYER = true, ENGRAVER = true, MECHANIC = true,
               SIEGE_ENGINEER = true, JEWELER = true, GEM_CUTTER = true, GEM_SETTER = true, STRAND_EXTRACTOR = true,
               ENGINEER = true, STONEWORKER = true, WOODWORKER = true},
}

-- categorias de recurso por tipo de item (tokens de df.item_type)
local CATEGORIA_ITEM = {
    FOOD = 'alimentos', MEAT = 'alimentos', FISH = 'alimentos', CHEESE = 'alimentos', EGG = 'alimentos',
    PLANT = 'alimentos', PLANT_GROWTH = 'alimentos',
    DRINK = 'bebida',
    WOOD = 'madeira',
    BLOCKS = 'pedra',
    WEAPON = 'armas', AMMO = 'armas', TRAPCOMP = 'armas',
    ARMOR = 'armaduras', HELM = 'armaduras', SHOES = 'armaduras', GLOVES = 'armaduras', PANTS = 'armaduras',
    SHIELD = 'armaduras',
    CLOTH = 'tecido', THREAD = 'tecido',
    GEM = 'gemas', ROUGH = 'gemas', SMALLGEM = 'gemas',
}

local METAIS = {IRON = 'ferro', STEEL = 'ferro', PIG_IRON = 'ferro', GOLD = 'ouro', MITHRIL = 'mithril'}

RECURSOS = {'alimentos', 'bebida', 'madeira', 'pedra', 'minerio', 'ferro', 'ouro', 'mithril', 'outros_metais',
            'armas', 'armaduras', 'roupas', 'tecido', 'gemas'}

-- consumo estimado por pessoa (unidades por dia de jogo)
CONSUMO_DIARIO = {alimentos = 1 / 10, bebida = 1 / 5}

function categoria_do_item(item)
    if item.tipo == 'BOULDER' then
        return item.minerio and 'minerio' or 'pedra'
    end
    if item.tipo == 'BAR' then
        return METAIS[item.material] or (item.metal and 'outros_metais') or nil
    end
    if item.tipo == 'COIN' then
        return item.material == 'GOLD' and 'ouro' or nil
    end
    if item.nivel_armadura ~= nil then
        -- roupas comuns (meias, vestidos, luvas) não são armadura
        return item.nivel_armadura > 0 and 'armaduras' or 'roupas'
    end
    return CATEGORIA_ITEM[item.tipo]
end

function classificar_unidade(u)
    if u.crianca then return 'criancas' end
    if u.militar then return 'soldados' end
    if u.nobre then return 'nobres' end
    if GRUPOS_PROFISSAO.mineiro[u.profissao] then return 'mineiros' end
    if GRUPOS_PROFISSAO.metal[u.profissao] then return 'metalurgicos' end
    if GRUPOS_PROFISSAO.artesao[u.profissao] then return 'artesaos' end
    return 'trabalhadores'
end

-- índices estratégicos a partir de população e recursos. Usado pelo censo (humanos) E pela simulação (IA):
-- a mesma fórmula para todos garante a paridade (ECO-03). bonus (opcional, v0.11) = tecnologias.bonus(...)
-- v0.17 (D-56): estoque útil — nos índices cada recurso conta só até este tanto por habitante (mínimo de 10
-- habitantes). Antes, os estoques da IA cresciam sem limite e um povo minerador ganhava riqueza, economia e
-- militar ao mesmo tempo só por guardar barras; agora os índices medem capacidade (gente + estoque razoável).
ESTOQUE_UTIL = {minerio = 5, pedra = 20, ferro = 3, ouro = 1, mithril = 0.5, outros_metais = 3, alimentos = 15,
                madeira = 10, armas = 1, armaduras = 1}
function estoque_util(rec, pop, k)
    local q = tonumber(rec[k]) or 0
    local lim = ESTOQUE_UTIL[k]
    if not lim then return q end
    return math.min(q, lim * math.max(10, tonumber(pop.total) or 0))
end

function calcular_indices(pop, rec, reino, bonus)
    local function m(chave) return reinos.modificador(reino, chave) * tecnologias.fator(bonus, chave) end
    local function r(k) return estoque_util(rec, pop, k) end
    local adultos = (pop.total or 0) - (pop.criancas or 0)
    local indices = {
        mineracao = ((pop.mineiros or 0) * 10 + r('minerio') * 0.5 + r('pedra') * 0.05) * m('mineracao'),
        metalurgia = ((pop.metalurgicos or 0) * 10 + r('ferro') + r('ouro') + r('mithril') * 3 + r('outros_metais') * 0.5)
                     * m('metalurgia'),
        agricultura = ((pop.trabalhadores or 0) * 3 + r('alimentos') * 0.1 + r('madeira') * 0.05 * m('floresta'))
                      * m('agricultura'),
        militar = ((pop.soldados or 0) * 10 + (r('armas') + r('armaduras')) * 2 * m('equipamento')) * m('militar'),
        recrutamento = math.max(0, adultos - (pop.soldados or 0)) * 0.25 * m('recrutamento'),
    }
    indices.economia = (indices.mineracao + indices.metalurgia + indices.agricultura + (pop.artesaos or 0) * 8)
                       * m('comercio')
    return indices
end

-- dias de comida/bebida (o menor dos dois), ou nil sem população. Povo que não come (reino.nao_come):
-- DIAS_SEM_FOME (v0.17)
DIAS_SEM_FOME = 999
function calcular_abastecimento(pop, rec, reino)
    if (pop.total or 0) <= 0 then return nil end
    if reinos.nao_come(reino) then return DIAS_SEM_FOME end
    local dias_comida = (rec.alimentos or 0) / (pop.total * CONSUMO_DIARIO.alimentos)
    local dias_bebida = (rec.bebida or 0) / (pop.total * CONSUMO_DIARIO.bebida)
    return math.floor(math.min(dias_comida, dias_bebida))
end

-- dados = {data={ano,tick}, unidades={...}, itens={...}, riqueza?}; reino = tabela de reinos.REINOS (ou nil)
function resumir(dados, reino)
    local pop = {total = 0, trabalhadores = 0, mineiros = 0, metalurgicos = 0, artesaos = 0, soldados = 0,
                 nobres = 0, criancas = 0}
    for _, u in ipairs(dados.unidades or {}) do
        local c = classificar_unidade(u)
        pop[c] = pop[c] + 1
        pop.total = pop.total + 1
    end

    local rec = {}
    for _, k in ipairs(RECURSOS) do rec[k] = 0 end
    for _, it in ipairs(dados.itens or {}) do
        local c = categoria_do_item(it)
        if c then rec[c] = rec[c] + (it.qtd or 1) end
    end

    local indices = calcular_indices(pop, rec, reino)
    local abastecimento = calcular_abastecimento(pop, rec, reino)

    return {
        data = dados.data,
        populacao = pop,
        recursos = rec,
        indices = indices,
        abastecimento_dias = abastecimento,
        riqueza = dados.riqueza,    -- riqueza criada da fortaleza (medida pelo DF), se o adaptador informar
    }
end
