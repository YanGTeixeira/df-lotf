--@ module = true
-- Modelo estratégico de reino (ECO-02) e economia simulada dos reinos da IA (ECO-03). PURO.
--
-- Humanos e IA têm o MESMO modelo: população por função, estoques por categoria (as mesmas de censo.lua),
-- riqueza e índices (censo.calcular_indices). O de um humano vem do censo da fortaleza real; o da IA é
-- simulado aqui, dia a dia, com as mesmas taxas de consumo do censo e taxas de produção por função
-- (TAXAS), calibradas para uma fortaleza média do DF. Nada é infinito: produzir minério gasta trabalho,
-- fundir gasta minério e lenha, forjar gasta barras, e todo mundo come e bebe.
--
-- A IA comercia ITENS DE VERDADE: o catálogo (CATALOGO) diz que item do DF representa cada categoria.
-- "Retirar" do modelo gera os itens serializados (iguais aos do adaptador) e baixa o estoque; "receber"
-- classifica os itens que chegam e soma ao estoque. Assim a mesma caravana serve a humanos e IAs.

local censo = reqscript('internal/terra-media/censo')
local reinos = reqscript('internal/terra-media/reinos')
local mapa = reqscript('internal/terra-media/mapa')
local racas = reqscript('internal/terra-media/racas')
local tecnologias = reqscript('internal/terra-media/tecnologias')

DIAS_POR_MES = 28
DIAS_POR_ESTACAO = 84
DIAS_POR_ANO = 336
POP_MAX = 200                  -- teto de população (como o limite usual do DF)
FOME_PARA_MORTE = 10           -- dias seguidos sem comida/bebida até alguém morrer
RESERVA_DIAS = 60              -- comida/bebida guardada (não vai ao mercado)

-- valor unitário de cada categoria (aproximação do valor do DF, para riqueza e trocas)
-- calibrado com dfhack.items.getValue nos itens do CATALOGO (DF 53.10, qualidade comum)
VALOR = {alimentos = 4, bebida = 3, madeira = 3, pedra = 3, minerio = 24, ferro = 50, ouro = 150, mithril = 1500,
         outros_metais = 10, armas = 100, armaduras = 100, roupas = 60, tecido = 34, gemas = 120}

-- produção por pessoa por dia (antes dos modificadores do reino e da eficiência da dificuldade)
TAXAS = {
    trabalhadores = {alimentos = 0.45, bebida = 0.60, madeira = 0.30},   -- no DF uma planta fermentada rende 5 doses
    mineiros = {pedra = 3.0, minerio = 0.35, gemas = 0.04, ouro = 0.01},
    metalurgicos = {fundir = 0.6, lenha_por_barra = 0.5, forjar = 0.25, ferro_por_peca = 1.0},
    artesaos = {tecido = 0.30, roupas = 0.15, tecido_por_roupa = 1.0, artesanato = 0.8, valor_artesanato = 3},
}
MOD_RECURSO = {alimentos = 'agricultura', bebida = 'agricultura', madeira = 'floresta', pedra = 'mineracao',
               minerio = 'mineracao', gemas = 'mineracao', ouro = 'mineracao'}

-- renda diária de cada região controlada, por terreno (ECO-08). A capital não rende: ela É a fortaleza.
RENDA_TERRENO = {
    planicie = {alimentos = 1.0, bebida = 0.4},
    floresta = {madeira = 1.2, alimentos = 0.3},
    montanha = {pedra = 2.0, minerio = 0.25, gemas = 0.02},
    colinas = {pedra = 1.0, alimentos = 0.5, minerio = 0.1},
    pantano = {alimentos = 0.4},
    deserto = {pedra = 0.3, gemas = 0.01},
    cinzas = {minerio = 0.3, pedra = 0.5},
}

NASCIMENTOS_POR_ADULTO_DIA = 0.0004
CRESCIMENTO_DIAS = 12 * DIAS_POR_ANO      -- criança vira adulto
FOCO_PADRAO = {trabalhadores = 0.45, mineiros = 0.15, metalurgicos = 0.12, artesaos = 0.13, soldados = 0.10,
               nobres = 0.05}
FUNCOES = {'trabalhadores', 'mineiros', 'metalurgicos', 'artesaos', 'soldados', 'nobres'}

-- item do DF que representa cada categoria; `unidades` = quanto da categoria um item vale (pilha)
CATALOGO = {
    alimentos = {tipo = 'PLANT', material = 'PLANT:MUSHROOM_HELMET_PLUMP:STRUCTURAL', pilha = 5, unidades = 5},
    bebida = {tipo = 'BARREL', material = 'PLANT:OAK:WOOD', unidades = 10,
              conteudo = {tipo = 'DRINK', material = 'PLANT:MUSHROOM_HELMET_PLUMP:DRINK', pilha = 10}},
    madeira = {tipo = 'WOOD', material = 'PLANT:OAK:WOOD', unidades = 1},
    pedra = {tipo = 'BOULDER', material = 'INORGANIC:GRANITE', unidades = 1},
    minerio = {tipo = 'BOULDER', material = 'INORGANIC:HEMATITE', unidades = 1},
    ferro = {tipo = 'BAR', material = 'INORGANIC:IRON', unidades = 1},
    ouro = {tipo = 'BAR', material = 'INORGANIC:GOLD', unidades = 1},
    mithril = {tipo = 'BAR', material = 'INORGANIC:MITHRIL', unidades = 1},
    outros_metais = {tipo = 'BAR', material = 'INORGANIC:COPPER', unidades = 1},
    armas = {tipo = 'WEAPON', subtipo = 'ITEM_WEAPON_SPEAR', material = 'INORGANIC:IRON', unidades = 1},
    armaduras = {tipo = 'ARMOR', subtipo = 'ITEM_ARMOR_MAIL_SHIRT', material = 'INORGANIC:IRON', unidades = 1},
    roupas = {tipo = 'ARMOR', subtipo = 'ITEM_ARMOR_SHIRT', material = 'PLANT:GRASS_TAIL_PIG:THREAD', unidades = 1},
    tecido = {tipo = 'CLOTH', material = 'PLANT:GRASS_TAIL_PIG:THREAD', unidades = 1},
    gemas = {tipo = 'ROUGH', material = 'INORGANIC:AMETHYST', unidades = 1},
}

-- minérios metálicos comuns (para classificar pedras recebidas)
MINERIOS = {HEMATITE = true, MAGNETITE = true, LIMONITE = true, NATIVE_GOLD = true, NATIVE_SILVER = true,
            NATIVE_COPPER = true, MALACHITE = true, GALENA = true, SPHALERITE = true, CASSITERITE = true,
            TETRAHEDRITE = true, GARNIERITE = true, NATIVE_PLATINUM = true, HORN_SILVER = true,
            BISMUTHINITE = true, NATIVE_ALUMINUM = true}
TIPOS_COMIDA = {FOOD = true, MEAT = true, FISH = true, CHEESE = true, EGG = true, PLANT = true, PLANT_GROWTH = true}
TIPOS_ARMADURA = {ARMOR = true, HELM = true, SHOES = true, GLOVES = true, PANTS = true}

local function copiar(t)
    local c = {}
    for k, v in pairs(t or {}) do c[k] = v end
    return c
end

local function rec_vazio()
    local r = {}
    for _, k in ipairs(censo.RECURSOS) do r[k] = 0 end
    return r
end

local function pop_vazia()
    return {total = 0, trabalhadores = 0, mineiros = 0, metalurgicos = 0, artesaos = 0, soldados = 0,
            nobres = 0, criancas = 0}
end

local function recontar(pop)
    local t = pop.criancas or 0
    for _, f in ipairs(FUNCOES) do t = t + (pop[f] or 0) end
    pop.total = t
end

-------------------------------------------------------------------------------
-- Criação
-------------------------------------------------------------------------------

-- reino da IA no início: o equivalente a um embarque padrão de um humano (7 adultos e suprimentos)
TESOURO_INICIAL = 6000

function novo_ia(reino_id)
    local pop = pop_vazia()
    pop.trabalhadores, pop.mineiros, pop.metalurgicos, pop.artesaos = 3, 2, 1, 1
    recontar(pop)
    local rec = rec_vazio()
    rec.alimentos, rec.bebida, rec.madeira, rec.outros_metais = 60, 80, 20, 2
    rec.armas, rec.roupas, rec.tecido = 2, 14, 5
    -- tesouro inicial: carroça, ferramentas e bens da expedição; numa fortaleza recém-embarcada do DF
    -- a soma de getValue fica em torno de 7 mil (medido em 53.10), então a IA começa parecida
    return {reino = reino_id, origem = 'ia', pop = pop, rec = rec, tesouro = TESOURO_INICIAL, frac = {}, fome = 0,
            dia = 0, foco = copiar(FOCO_PADRAO), moradia = 0, cortes = 0,
            -- v0.11: estruturas prontas, obra em andamento ({id, faltam}) e bônus das tecnologias (posto pela partida)
            estruturas = {}, obra = nil, bonus = {}}
end

-- modelo de um reino humano a partir do censo (só leitura: a economia dele roda no DF)
function de_censo(reino_id, resumo)
    resumo = resumo or {}
    local pop = pop_vazia()
    for k, v in pairs(resumo.populacao or {}) do if pop[k] ~= nil then pop[k] = tonumber(v) or 0 end end
    recontar(pop)
    local rec = rec_vazio()
    for k, v in pairs(resumo.recursos or {}) do if rec[k] ~= nil then rec[k] = math.max(0, tonumber(v) or 0) end end
    return {reino = reino_id, origem = 'humano', pop = pop, rec = rec, tesouro = 0, frac = {}, fome = 0,
            dia = 0, riqueza_df = tonumber(resumo.riqueza)}
end

-- garante campos (modelo vindo do save)
function normalizar(m, reino_id)
    if type(m) ~= 'table' then return novo_ia(reino_id) end
    m.reino = m.reino or reino_id
    local pop = pop_vazia()
    for k in pairs(pop) do pop[k] = math.max(0, math.floor(tonumber((m.pop or {})[k]) or 0)) end
    recontar(pop)
    m.pop = pop
    local rec = rec_vazio()
    for k in pairs(rec) do rec[k] = math.max(0, tonumber((m.rec or {})[k]) or 0) end
    m.rec = rec
    m.tesouro = math.max(0, tonumber(m.tesouro) or 0)
    m.frac = type(m.frac) == 'table' and m.frac or {}
    m.fome = tonumber(m.fome) or 0
    m.dia = tonumber(m.dia) or 0
    m.foco = type(m.foco) == 'table' and m.foco or copiar(FOCO_PADRAO)
    m.moradia = math.max(0, tonumber(m.moradia) or 0)
    m.cortes = math.max(0, tonumber(m.cortes) or 0)
    m.estruturas = type(m.estruturas) == 'table' and m.estruturas or {}
    if type(m.obra) ~= 'table' or not tecnologias.ESTRUTURA[m.obra.id] then m.obra = nil end
    m.bonus = type(m.bonus) == 'table' and m.bonus or {}
    return m
end

-------------------------------------------------------------------------------
-- Consultas
-------------------------------------------------------------------------------

function riqueza(m)
    if m.origem == 'humano' and m.riqueza_df then return m.riqueza_df end
    local v = m.tesouro or 0
    for k, q in pairs(m.rec) do v = v + q * (VALOR[k] or 0) end
    return math.floor(v)
end

function abastecimento(m)
    return censo.calcular_abastecimento(m.pop, m.rec, m.reino)
end

-- mesmo formato do censo.resumir (o que painel, IA e pontuação esperam)
function resumo(m)
    local rec = {}
    for k, v in pairs(m.rec) do rec[k] = math.floor(v) end
    return {populacao = copiar(m.pop), recursos = rec,
            indices = censo.calcular_indices(m.pop, m.rec, reinos.obter(m.reino), m.bonus),
            abastecimento_dias = abastecimento(m), riqueza = riqueza(m)}
end

-- consumo diário de comida e bebida
function consumo(m)
    if reinos.nao_come(m.reino) then return {alimentos = 0, bebida = 0} end
    return {alimentos = m.pop.total * censo.CONSUMO_DIARIO.alimentos,
            bebida = m.pop.total * censo.CONSUMO_DIARIO.bebida}
end

-------------------------------------------------------------------------------
-- Território (ECO-08)
-------------------------------------------------------------------------------

-- renda diária das regiões do reino (sem a capital), já com os modificadores do reino e os bônus (v0.11)
function renda_territorio(reino_id, territorios, bonus)
    local r, def = {}, reinos.obter(reino_id)
    local capital = mapa.capital(reino_id)
    for regiao, dono in pairs(territorios or {}) do
        if dono == reino_id and regiao ~= capital then
            local reg = mapa.regiao(regiao)
            for cat, q in pairs((reg and RENDA_TERRENO[reg.terreno]) or {}) do
                local k = MOD_RECURSO[cat] or ''
                r[cat] = (r[cat] or 0) + q * reinos.modificador(def, k) * tecnologias.fator(bonus, k)
                         * (1 + (tonumber((bonus or {}).renda) or 0))
            end
        end
    end
    return r
end

function regioes_do_reino(reino_id, territorios)
    local n = 0
    for _, dono in pairs(territorios or {}) do if dono == reino_id then n = n + 1 end end
    return n
end

-------------------------------------------------------------------------------
-- Produção e passo diário
-------------------------------------------------------------------------------

-- produção bruta de um dia (sem aplicar): mesmo cálculo para qualquer modelo (paridade, ECO-03)
-- retorna {ganho = {cat = q}, gasto = {cat = q}, tesouro = v}
function producao(m, eficiencia)
    local e = eficiencia or 1
    local def = reinos.obter(m.reino)
    local function mod(k) return reinos.modificador(def, k) * tecnologias.fator(m.bonus, k) end
    local p, rec = m.pop, m.rec
    local ganho, gasto = {}, {}
    local function soma(t, k, v) if v > 0 then t[k] = (t[k] or 0) + v end end
    for cat, taxa in pairs(TAXAS.trabalhadores) do
        soma(ganho, cat, p.trabalhadores * taxa * mod(MOD_RECURSO[cat]) * e)
    end
    for cat, taxa in pairs(TAXAS.mineiros) do
        soma(ganho, cat, p.mineiros * taxa * mod(MOD_RECURSO[cat]) * e)
    end
    -- metalúrgicos: metade funde (minério + lenha -> barras), metade forja (barras -> armas/armaduras)
    local T = TAXAS.metalurgicos
    local fundidores = p.metalurgicos / 2
    local barras = math.min(fundidores * T.fundir * mod('metalurgia') * e, rec.minerio,
                            rec.madeira / T.lenha_por_barra)
    if barras > 0 then
        soma(gasto, 'minerio', barras)
        soma(gasto, 'madeira', barras * T.lenha_por_barra)
        soma(ganho, 'ferro', barras)
    end
    local ferreiros = p.metalurgicos - fundidores
    local pecas = math.min(ferreiros * T.forjar * mod('equipamento') * e, (rec.ferro + barras) / T.ferro_por_peca)
    if pecas > 0 then
        soma(gasto, 'ferro', pecas * T.ferro_por_peca)
        local armas = pecas * (m.foco.armas or 0.5)
        soma(ganho, 'armas', armas)
        soma(ganho, 'armaduras', pecas - armas)
    end
    -- artesãos: tecido, roupas (gastam tecido) e artesanato de pedra (vira riqueza)
    local A = TAXAS.artesaos
    soma(ganho, 'tecido', p.artesaos * A.tecido * e)
    local roupas = math.min(p.artesaos * A.roupas * e, (rec.tecido + p.artesaos * A.tecido * e) / A.tecido_por_roupa)
    if roupas > 0 then
        soma(gasto, 'tecido', roupas * A.tecido_por_roupa)
        soma(ganho, 'roupas', roupas)
    end
    local pedras = math.min(p.artesaos * A.artesanato * e, rec.pedra)
    soma(gasto, 'pedra', pedras)
    return {ganho = ganho, gasto = gasto, tesouro = pedras * A.valor_artesanato}
end

local function adultos(m) return m.pop.total - m.pop.criancas end

-- coloca `n` adultos novos nas funções mais abaixo do foco
local function distribuir(m, n)
    for _ = 1, n do
        local melhor, falta = 'trabalhadores', -math.huge
        local total = adultos(m) + 1
        for _, f in ipairs(FUNCOES) do
            local d = (m.foco[f] or 0) * total - m.pop[f]
            if d > falta then melhor, falta = f, d end
        end
        m.pop[melhor] = m.pop[melhor] + 1
    end
    recontar(m.pop)
end

-- tira `n` pessoas (fome): primeiro de quem sobra mais em relação ao foco; crianças por último
local function remover(m, n)
    for _ = 1, n do
        local pior, sobra = nil, -math.huge
        local total = math.max(1, adultos(m))
        for _, f in ipairs(FUNCOES) do
            if m.pop[f] > 0 then
                local s = m.pop[f] - (m.foco[f] or 0) * total
                if s > sobra then pior, sobra = f, s end
            end
        end
        if not pior and m.pop.criancas > 0 then pior = 'criancas' end
        if not pior then break end
        m.pop[pior] = m.pop[pior] - 1
    end
    recontar(m.pop)
end

-- guerra (v0.9) ----------------------------------------------------------------
-- baixas de batalha: morrem primeiro os soldados, depois os outros adultos. Retorna quantos morreram
function baixas(m, n)
    n = math.max(0, math.floor(n or 0))
    local s = math.min(n, m.pop.soldados)
    m.pop.soldados = m.pop.soldados - s
    recontar(m.pop)
    local resto = math.min(n - s, adultos(m))
    if resto > 0 then remover(m, resto) end
    return s + resto
end

-- soldados saem do reino para formar um exército (retorna quantos saíram)
function tirar_soldados(m, n)
    n = math.max(0, math.min(math.floor(n or 0), m.pop.soldados))
    m.pop.soldados = m.pop.soldados - n
    recontar(m.pop)
    return n
end

-- sobreviventes voltam (sem passar do teto de população)
function devolver_soldados(m, n)
    n = math.max(0, math.min(math.floor(n or 0), POP_MAX - m.pop.total))
    m.pop.soldados = m.pop.soldados + n
    recontar(m.pop)
    return n
end

-- acumula frações e devolve a parte inteira (para nascimentos, migrantes etc.)
local function acumular(m, chave, v)
    local f = (m.frac[chave] or 0) + v
    local inteiro = math.floor(f)
    m.frac[chave] = f - inteiro
    return inteiro
end

-- reajusta a população às funções do foco (a IA "reorganiza os trabalhos"): move até `limite` pessoas
function reorganizar(m, limite)
    limite = limite or 2
    for _ = 1, limite do
        local total = adultos(m)
        local sobra_f, sobra, falta_f, falta = nil, 0.99, nil, 0.99
        for _, f in ipairs(FUNCOES) do
            local d = m.pop[f] - (m.foco[f] or 0) * total
            if d > sobra then sobra_f, sobra = f, d end
            if -d > falta then falta_f, falta = f, -d end
        end
        if not (sobra_f and falta_f) then break end
        m.pop[sobra_f] = m.pop[sobra_f] - 1
        m.pop[falta_f] = m.pop[falta_f] + 1
    end
end

-- v0.10: moradia construída pelos artesãos (e um pouco pelos trabalhadores); cada vaga gasta uma pedra.
-- Elfos vivem nos talans: não gastam pedra.
MORADIA_POR_DIA = {artesaos = 0.15, trabalhadores = 0.02}

-- migrantes, eventos: `n` adultos novos (sem passar do teto). Retorna quantos entraram
function adicionar_pop(m, n)
    n = math.max(0, math.min(math.floor(n or 0), POP_MAX - m.pop.total))
    if n > 0 then distribuir(m, n) end
    return n
end

-- desastres: perde a fração `frac` do estoque de uma categoria. Retorna quanto perdeu
function perder(m, cat, frac)
    local q = m.rec[cat]
    if not q then return 0 end
    local p = q * math.max(0, math.min(1, frac or 0))
    m.rec[cat] = q - p
    return p
end

-- avança um dia. ctx = {eficiencia, renda = {cat = q} (território), produtividade (bem-estar, v0.10),
-- natalidade (povo)}. Retorna lista de ocorrências
-- ({tipo = 'migrantes'|'nascimento'|'fome'|'morte', n}) para o log.
function passo_dia(m, ctx)
    ctx = ctx or {}
    local ocorrencias = {}
    local e = (ctx.eficiencia or 1) * (ctx.produtividade or 1)
    local prod = producao(m, e)
    -- árvores derrubadas no último mês (média móvel): a madeira dos trabalhadores
    local toras = m.pop.trabalhadores * TAXAS.trabalhadores.madeira * reinos.modificador(reinos.obter(m.reino), 'floresta')
                  * tecnologias.fator(m.bonus, 'floresta') * e
    m.cortes = m.cortes * (DIAS_POR_MES - 1) / DIAS_POR_MES + toras * racas.fracao_corte(m.reino) * racas.ARVORES_POR_TORA
    -- moradia
    if m.moradia < POP_MAX then
        local vagas = (m.pop.artesaos * MORADIA_POR_DIA.artesaos + m.pop.trabalhadores * MORADIA_POR_DIA.trabalhadores) * e
        if racas.povo(m.reino).pesos.moradia > 0 then
            vagas = math.min(vagas, math.max(0, m.rec.pedra - (prod.gasto.pedra or 0)))
            prod.gasto.pedra = (prod.gasto.pedra or 0) + vagas
        end
        m.moradia = math.min(POP_MAX, m.moradia + vagas)
    end
    -- obra (v0.11): avança com o trabalho dos artesãos e trabalhadores
    if m.obra then
        local braco = math.max(0.25, math.min(1.5, (m.pop.artesaos + m.pop.trabalhadores * 0.25) / 4))
        m.obra.faltam = m.obra.faltam - braco * e
        if m.obra.faltam <= 0 then
            m.estruturas[m.obra.id] = 1
            ocorrencias[#ocorrencias + 1] = {tipo = 'estrutura', id = m.obra.id}
            m.obra = nil
        end
    end
    for k, v in pairs(prod.gasto) do m.rec[k] = m.rec[k] - v end
    for k, v in pairs(prod.ganho) do m.rec[k] = m.rec[k] + v end
    for k, v in pairs(ctx.renda or {}) do m.rec[k] = (m.rec[k] or 0) + v end
    m.tesouro = m.tesouro + prod.tesouro
    -- consumo
    local c = consumo(m)
    m.rec.alimentos = m.rec.alimentos - c.alimentos
    m.rec.bebida = m.rec.bebida - c.bebida
    local faltou = m.rec.alimentos < 0 or m.rec.bebida < 0
    for k, v in pairs(m.rec) do
        if v ~= v or v < 0 then m.rec[k] = 0 end    -- nunca negativo nem NaN
        if v == math.huge then m.rec[k] = 0 end
    end
    if faltou then
        m.fome = m.fome + 1
        if m.fome >= FOME_PARA_MORTE and m.pop.total > 0 then
            remover(m, 1)
            m.fome = FOME_PARA_MORTE // 2
            ocorrencias[#ocorrencias + 1] = {tipo = 'morte', n = 1}
        end
    else
        m.fome = math.max(0, m.fome - 1)
    end
    local dias_estoque = abastecimento(m) or 0
    -- nascimentos (só com estoque) e crianças crescendo
    if dias_estoque >= 30 and m.pop.total < POP_MAX then
        local n = acumular(m, 'nascimentos', adultos(m) * NASCIMENTOS_POR_ADULTO_DIA * (ctx.natalidade or 1))
        if n > 0 then
            m.pop.criancas = m.pop.criancas + n
            recontar(m.pop)
            ocorrencias[#ocorrencias + 1] = {tipo = 'nascimento', n = n}
        end
    end
    if m.pop.criancas > 0 then
        local n = math.min(m.pop.criancas, acumular(m, 'crescer', m.pop.criancas / CRESCIMENTO_DIAS))
        if n > 0 then
            m.pop.criancas = m.pop.criancas - n
            distribuir(m, n)
        end
    end
    m.dia = m.dia + 1
    -- migrantes no começo de cada estação, se houver comida e não houver fome (como as ondas do DF)
    if m.dia % DIAS_POR_ESTACAO == 0 and m.fome == 0 and dias_estoque >= 20 then
        local onda = math.min(12, 3 + math.floor(riqueza(m) / 4000))
        onda = math.max(0, math.min(onda, POP_MAX - m.pop.total))
        if onda > 0 then
            distribuir(m, onda)
            ocorrencias[#ocorrencias + 1] = {tipo = 'migrantes', n = onda}
        end
    end
    return ocorrencias
end

-------------------------------------------------------------------------------
-- Estruturas e custos (v0.11, IA-04)
-------------------------------------------------------------------------------

-- o que o modelo pode gastar de cada categoria (sem a reserva de comida/bebida e o equipamento dos soldados)
function gastavel(m)
    local r = {}
    for _, k in ipairs(censo.RECURSOS) do r[k] = disponivel(m, k) end
    return r
end

-- paga um custo {cat = q} do estoque; false se faltar algo (nada é tirado)
function pagar(m, custo)
    for k, q in pairs(custo or {}) do
        if disponivel(m, k) + 1e-9 < q then return false end
    end
    for k, q in pairs(custo or {}) do m.rec[k] = m.rec[k] - q end
    return true
end

-- começa uma obra (estrutura do modelo): paga o custo e conta os dias. Retorna true | false, motivo
function construir(m, id)
    local ok, motivo = tecnologias.pode_construir(id, m.estruturas, m.obra, gastavel(m))
    if not ok then return false, motivo end
    local d = tecnologias.ESTRUTURA[id]
    pagar(m, d.custo)
    m.obra = {id = id, faltam = d.dias}
    return true
end

-- emergência (IA-06): trabalhadores e artesãos pegam em armas na hora (como um humano convocando um esquadrão)
function convocar(m, n)
    local k = 0
    for _, f in ipairs({'trabalhadores', 'artesaos', 'mineiros'}) do
        while k < n and m.pop[f] > 1 do
            m.pop[f] = m.pop[f] - 1
            m.pop.soldados = m.pop.soldados + 1
            k = k + 1
        end
    end
    recontar(m.pop)
    return k
end

-- itens que representam um custo {cat = q} (o modelo paga com itens de verdade, como um humano). Paga itens
-- inteiros: um barril de bebida vale 10 doses, mesmo que o custo seja menor
function itens_do_custo(m, custo)
    local inteiro = {}
    for cat, q in pairs(custo or {}) do
        local d = CATALOGO[cat]
        if not d then return nil end
        inteiro[cat] = math.ceil(q / d.unidades) * d.unidades
    end
    if not pagar(m, inteiro) then return nil end
    local itens = {}
    for cat, q in pairs(inteiro) do
        for _ = 1, q // CATALOGO[cat].unidades do itens[#itens + 1] = item_de(cat) end
    end
    return itens
end

-- soma por categoria de uma lista de itens (para conferir um pagamento)
function somar_itens(itens)
    local s = {}
    local function um(it)
        if type(it) ~= 'table' then return end
        if it.conteudo then for _, c in ipairs(it.conteudo) do um(c) end if it.categoria then return end end
        if it.cat_pagamento and CATALOGO[it.cat_pagamento] then
            -- item da fortaleza de um humano: o adaptador já disse a categoria (a mesma do censo)
            s[it.cat_pagamento] = (s[it.cat_pagamento] or 0) + math.max(0, tonumber(it.pilha) or 1)
            return
        end
        local cat, n = classificar(it)
        if cat then s[cat] = (s[cat] or 0) + (n or 1) end
    end
    for _, it in ipairs(itens or {}) do um(it) end
    return s
end

-------------------------------------------------------------------------------
-- Mercadorias: itens de verdade a partir do modelo (e de volta)
-------------------------------------------------------------------------------

local function chave_de(d)
    local ch = d.tipo .. ':' .. (d.subtipo or '') .. ':' .. d.material
    if d.conteudo then ch = d.conteudo.tipo .. ':' .. (d.conteudo.subtipo or '') .. ':' .. d.conteudo.material
                             .. '@' .. d.tipo end
    return ch
end

CHAVES = {}         -- chave do item -> categoria
for cat, d in pairs(CATALOGO) do
    d.chave = chave_de(d)
    CHAVES[d.chave] = cat
end

-- item serializado (mesmo formato do adaptador) que representa uma unidade de venda da categoria
function item_de(cat)
    local d = CATALOGO[cat]
    if not d then return nil end
    local it = {chave = d.chave, tipo = d.tipo, subtipo = d.subtipo, material = d.material, pilha = d.pilha,
                qualidade = 0, valor = (VALOR[cat] or 0) * d.unidades, categoria = cat,
                nome = {k = 'mercadoria.' .. cat}}
    if d.conteudo then
        it.conteudo = {{tipo = d.conteudo.tipo, material = d.conteudo.material, pilha = d.conteudo.pilha,
                        chave = d.conteudo.tipo .. '::' .. d.conteudo.material}}
    end
    return it
end

-- quanto da categoria pode ir ao mercado sem comprometer o reino
function disponivel(m, cat)
    local q = m.rec[cat] or 0
    if cat == 'alimentos' or cat == 'bebida' then q = q - consumo(m)[cat] * RESERVA_DIAS end
    if cat == 'armas' or cat == 'armaduras' then q = q - m.pop.soldados end
    if cat == 'madeira' then q = q - 10 end
    return math.max(0, q)
end

-- mercado publicado (mesmo formato do mercado de um humano): {{chave, nome, quantidade, valor}}
function mercado(m)
    local lista = {}
    for _, cat in ipairs(censo.RECURSOS) do
        local d = CATALOGO[cat]
        if d then
            local n = math.floor(disponivel(m, cat) / d.unidades)
            if n > 0 then
                lista[#lista + 1] = {chave = d.chave, nome = {k = 'mercadoria.' .. cat}, quantidade = n,
                                     valor = n * (VALOR[cat] or 0) * d.unidades, categoria = cat}
            end
        end
    end
    table.sort(lista, function(a, b) return a.valor > b.valor end)
    return lista
end

-- retira itens do modelo. selecao = {{chave, quantidade}} (quantidade em itens). Retorna itens | nil, 'falta'
function retirar(m, selecao)
    local precisa = {}
    for _, l in ipairs(selecao or {}) do
        local cat = CHAVES[l.chave]
        local n = math.floor(tonumber(l.quantidade) or 0)
        if not cat or n < 1 then return nil, 'falta' end
        precisa[cat] = (precisa[cat] or 0) + n
    end
    for cat, n in pairs(precisa) do
        if n * CATALOGO[cat].unidades > disponivel(m, cat) + 1e-9 then return nil, 'falta' end
    end
    local itens = {}
    for cat, n in pairs(precisa) do
        m.rec[cat] = m.rec[cat] - n * CATALOGO[cat].unidades
        for _ = 1, n do itens[#itens + 1] = item_de(cat) end
    end
    return itens
end

local function material_inorganico(mat)
    return type(mat) == 'string' and mat:match('^INORGANIC:([%w_]+)$')
end

-- categoria e unidades de um item serializado (de um humano ou da IA)
function classificar(it)
    if it.categoria and CATALOGO[it.categoria] then return it.categoria, CATALOGO[it.categoria].unidades end
    if CHAVES[it.chave] then local c = CHAVES[it.chave] return c, CATALOGO[c].unidades end
    local n = tonumber(it.pilha) or 1
    local inorg = material_inorganico(it.material)
    if it.tipo == 'DRINK' then return 'bebida', n end
    if TIPOS_COMIDA[it.tipo] then return 'alimentos', n end
    if TIPOS_ARMADURA[it.tipo] then return inorg and 'armaduras' or 'roupas', n end
    local cat = censo.categoria_do_item({tipo = it.tipo, material = inorg, metal = inorg ~= nil and it.tipo == 'BAR',
                                         minerio = inorg and MINERIOS[inorg] or false})
    return cat, n
end

-- soma ao modelo os itens que chegaram (caravana, devolução, renda). Recipientes contam o conteúdo.
function receber(m, itens)
    local total = 0
    local function um(it)
        if type(it) ~= 'table' then return end
        local cat, n = classificar(it)
        if it.conteudo then
            for _, c in ipairs(it.conteudo) do um(c) end
            if it.categoria then return end          -- barril do catálogo: o valor já está no conteúdo
        end
        if cat and m.rec[cat] then
            m.rec[cat] = m.rec[cat] + n
            total = total + n
        else
            m.tesouro = m.tesouro + math.max(0, tonumber(it.valor) or 0)
        end
    end
    for _, it in ipairs(itens or {}) do um(it) end
    return total
end

-- transforma uma quantidade fracionária de cada categoria em itens inteiros (renda mensal dos humanos).
-- acum = {cat = fração guardada}; devolve itens e atualiza acum
function itens_de_renda(renda, acum)
    local itens = {}
    for _, cat in ipairs(censo.RECURSOS) do
        local d = CATALOGO[cat]
        if d and (renda[cat] or 0) > 0 then
            local total = (acum[cat] or 0) + renda[cat]
            local n = math.floor(total / d.unidades)
            acum[cat] = total - n * d.unidades
            for _ = 1, n do itens[#itens + 1] = item_de(cat) end
        end
    end
    return itens
end

-- valor que o reino dá a uma carga, pesando a necessidade (a IA paga mais pelo que falta)
function valor_para(m, itens, necessidade)
    local v = 0
    for _, it in ipairs(itens or {}) do
        local cat = classificar(it)
        v = v + (tonumber(it.valor) or 0) * ((necessidade and cat and necessidade[cat]) or 1)
    end
    return v
end
