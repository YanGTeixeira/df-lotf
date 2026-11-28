--@ module = true
-- Tecnologias e estruturas (PRO-01..05, IA-04). PURO: só dados e contas.
--
-- Árvore em dados: um ramo comum (todos os reinos) e quatro tecnologias próprias de cada povo; a última de cada
-- povo é o "legado" (vitória tecnológica, VIT-05). Cada tecnologia pertence a um ramo, que também é uma
-- ESPECIALIZAÇÃO (PRO-04): o reino escolhe uma vez a sua e paga menos e pesquisa mais rápido naquele ramo.
--
-- Pesquisar (PRO-02) exige: tecnologias anteriores, ESTRUTURAS (prédios de verdade no DF para o humano; obras do
-- modelo para a IA), ESPECIALISTAS (a população por função, a mesma do censo e do modelo), adultos e RECURSOS
-- reais (itens retirados da fortaleza / estoque do modelo), e leva dias do relógio da partida.
-- Efeitos (PRO-03): modificadores de produção, força e defesa na batalha, renda, velocidade de pesquisa, bem-estar
-- e marcha — iguais para humano e IA — e, no DF do humano, receitas liberadas (P-04) e treino dos especialistas.

RAMOS = {'economica', 'militar', 'cultural', 'cientifica'}
ESPECIALIZACAO = {custo = 0.75, dias = 0.75}            -- desconto no ramo escolhido
EFEITO_ESPECIALIZACAO = {
    economica = {producao = 0.10},
    militar = {forca = 0.10},
    cultural = {felicidade = 6},
    cientifica = {pesquisa = 0.25},
}
-- chaves de efeito que somam aos modificadores do reino (reinos.lua)
MODIFICADORES = {mineracao = true, metalurgia = true, equipamento = true, agricultura = true, comercio = true,
                 floresta = true, recrutamento = true, militar = true}
PONTOS = {comum = 1, raca = 2, legado = 5}              -- para a pontuação "tecnologia"

-- Estruturas (IA-04). `df` = como o adaptador reconhece o prédio na fortaleza do humano.
ESTRUTURAS = {
    {id = 'fazenda', custo = {madeira = 10}, dias = 7, df = 'fazenda'},
    {id = 'oficina', custo = {pedra = 10, madeira = 5}, dias = 7, df = 'oficina'},
    {id = 'fundicao', custo = {pedra = 20}, dias = 14, df = 'fundicao'},
    {id = 'forja', custo = {pedra = 15, ferro = 3}, dias = 14, df = 'forja'},
    {id = 'mercado', custo = {madeira = 25}, dias = 14, df = 'mercado', efeitos = {comercio = 0.05}},
    {id = 'biblioteca', custo = {madeira = 20, tecido = 5}, dias = 14, df = 'biblioteca', efeitos = {pesquisa = 0.15}},
    {id = 'quartel', custo = {madeira = 15, ferro = 5}, dias = 14, df = 'quartel', efeitos = {forca = 0.05}},
    {id = 'templo', custo = {pedra = 30}, dias = 21, df = 'templo', efeitos = {felicidade = 4}},
    {id = 'muralha', custo = {pedra = 80}, dias = 28, df = 'muralha', efeitos = {defesa = 0.10}},
}
MURALHA_CONSTRUCOES = 30         -- no DF: construções (paredes, pisos...) que contam como muralha

local RECEITAS_LIGAS = {'BRONZE_MAKING', 'BRONZE_MAKING2', 'BRASS_MAKING', 'BRASS_MAKING2', 'BISMUTH_BRONZE_MAKING',
    'ELECTRUM_MAKING', 'ELECTRUM_MAKING2', 'BILLON_MAKING', 'BILLON_MAKING2', 'BLACK_BRONZE_MAKING',
    'STERLING_SILVER_MAKING', 'ROSE_GOLD_MAKING', 'NICKEL_SILVER_MAKING', 'PEWTER_FINE_MAKING', 'PEWTER_FINE_MAKING2',
    'PEWTER_TRIFLE_MAKING', 'PEWTER_TRIFLE_MAKING2', 'PEWTER_LAY_MAKING'}

-- v0.17 (D-54): as três tecnologias de cada povo duram o mesmo (42 dias) e todo legado dura DIAS_LEGADO, sem
-- desconto da especialização — nenhum povo chega antes à vitória tecnológica só pela tabela
DIAS_LEGADO = 168

-- raca = nil: ramo comum; legado = vitória tecnológica
TECNOLOGIAS = {
    -- comum ------------------------------------------------------------------------------------------------
    {id = 'agricultura_avancada', ramo = 'economica', custo = {madeira = 20, pedra = 10}, dias = 28,
     estruturas = {'fazenda'}, especialistas = {trabalhadores = 4}, efeitos = {agricultura = 0.10}},
    {id = 'mineracao_aprimorada', ramo = 'economica', custo = {madeira = 15, ferro = 3}, dias = 28,
     especialistas = {mineiros = 2}, efeitos = {mineracao = 0.10}, habilidade = {grupo = 'mineiros', niveis = 1}},
    {id = 'ligas', ramo = 'economica', custo = {ferro = 4, pedra = 20}, dias = 28, estruturas = {'fundicao'},
     especialistas = {metalurgicos = 1}, efeitos = {metalurgia = 0.05, equipamento = 0.05},
     receitas = RECEITAS_LIGAS, receitas_mod = {'TM_PRATA_FINA'}},
    {id = 'metalurgia_avancada', ramo = 'economica', requer = {'mineracao_aprimorada'}, custo = {ferro = 10, madeira = 30},
     dias = 42, estruturas = {'fundicao'}, especialistas = {metalurgicos = 2}, efeitos = {metalurgia = 0.15},
     receitas = {'PIG_IRON_MAKING', 'STEEL_MAKING', 'BITUMINOUS_COAL_TO_COKE', 'LIGNITE_TO_COKE'}},
    {id = 'comercio_organizado', ramo = 'economica', custo = {madeira = 20, ouro = 1}, dias = 28,
     estruturas = {'mercado'}, efeitos = {comercio = 0.10, renda = 0.05}},
    {id = 'treinamento_militar', ramo = 'militar', custo = {armas = 2, alimentos = 30}, dias = 28,
     estruturas = {'quartel'}, especialistas = {soldados = 2}, efeitos = {forca = 0.10},
     habilidade = {grupo = 'soldados', niveis = 1}},
    {id = 'fortificacoes', ramo = 'militar', custo = {pedra = 60}, dias = 42, estruturas = {'oficina'},
     efeitos = {defesa = 0.15}},
    {id = 'logistica', ramo = 'militar', requer = {'treinamento_militar'}, custo = {alimentos = 40, madeira = 20},
     dias = 28, efeitos = {marcha = 0.15, regioes = 1}},
    {id = 'escrita', ramo = 'cientifica', custo = {madeira = 10, tecido = 5}, dias = 28, adultos = 10,
     efeitos = {pesquisa = 0.15},
     receitas = {'MAKE_PARCHMENT', 'MAKE_SCROLL', 'MAKE_QUIRE', 'BIND_BOOK', 'MAKE_SHEET_FROM_PLANT',
                 'MAKE_SLURRY_FROM_PLANT', 'PRESS_PLANT_PAPER'}},
    {id = 'medicina', ramo = 'cientifica', requer = {'escrita'}, custo = {tecido = 10, alimentos = 20}, dias = 42,
     efeitos = {saude = 15}, receitas = {'MAKE_SOAP_FROM_TALLOW', 'MAKE_SOAP_FROM_OIL'}},
    -- v0.13 (ITE-04/05): alquimia (bálsamo de athelas) e culinária de viagem (lembas, só os elfos têm a receita)
    {id = 'alquimia', ramo = 'cientifica', requer = {'medicina'}, custo = {tecido = 10, alimentos = 20, gemas = 1},
     dias = 42, efeitos = {saude = 10, pesquisa = 0.05}, receitas_mod = {'TM_BALSAMO_ATHELAS'}},
    {id = 'culinaria_de_viagem', ramo = 'economica', custo = {alimentos = 40, bebida = 20}, dias = 28,
     efeitos = {marcha = 0.05, agricultura = 0.05}, receitas_mod = {'TM_LEMBAS'}},
    {id = 'festivais', ramo = 'cultural', custo = {bebida = 40, alimentos = 30}, dias = 28, efeitos = {felicidade = 5}},
    {id = 'arquitetura', ramo = 'cultural', requer = {'fortificacoes'}, custo = {pedra = 60, madeira = 20}, dias = 42,
     estruturas = {'templo'}, efeitos = {felicidade = 4, moral = 4, regioes = 1}},
    -- Erebor -----------------------------------------------------------------------------------------------
    {id = 'mineracao_profunda', raca = 'erebor', ramo = 'economica', requer = {'mineracao_aprimorada'},
     custo = {madeira = 20, ferro = 8}, dias = 42, especialistas = {mineiros = 4}, efeitos = {mineracao = 0.20},
     habilidade = {grupo = 'mineiros', niveis = 1}},
    {id = 'forja_ana', raca = 'erebor', ramo = 'militar', requer = {'metalurgia_avancada'}, custo = {ferro = 20, ouro = 2},
     dias = 42, estruturas = {'forja'}, especialistas = {metalurgicos = 3}, efeitos = {equipamento = 0.20, forca = 0.10},
     habilidade = {grupo = 'metalurgicos', niveis = 1}},
    {id = 'grandes_saloes', raca = 'erebor', ramo = 'cultural', requer = {'fortificacoes'}, custo = {pedra = 100},
     dias = 42, efeitos = {felicidade = 6, defesa = 0.10}},
    {id = 'legado_de_durin', raca = 'erebor', ramo = 'cientifica', legado = true,
     requer = {'mineracao_profunda', 'forja_ana', 'grandes_saloes', 'escrita'},
     custo = {ouro = 15, gemas = 15, ferro = 40, pedra = 100}, dias = DIAS_LEGADO, estruturas = {'biblioteca', 'forja'},
     efeitos = {felicidade = 10, moral = 10}},
    -- Gondor -----------------------------------------------------------------------------------------------
    {id = 'agricultura_de_rio', raca = 'gondor', ramo = 'economica', requer = {'agricultura_avancada'},
     custo = {madeira = 20, pedra = 20}, dias = 42, especialistas = {trabalhadores = 6}, efeitos = {agricultura = 0.20}},
    {id = 'cantaria', raca = 'gondor', ramo = 'militar', requer = {'fortificacoes'}, custo = {pedra = 120}, dias = 42,
     estruturas = {'muralha'}, efeitos = {defesa = 0.15}},   -- v0.17: era 0.25
    {id = 'guarda_da_cidadela', raca = 'gondor', ramo = 'militar', requer = {'treinamento_militar'},
     custo = {armas = 4, armaduras = 4}, dias = 42, especialistas = {soldados = 4}, efeitos = {forca = 0.15, moral = 5},
     habilidade = {grupo = 'soldados', niveis = 1}},
    {id = 'arvore_branca', raca = 'gondor', ramo = 'cultural', legado = true,
     requer = {'agricultura_de_rio', 'cantaria', 'guarda_da_cidadela', 'escrita'},
     custo = {ouro = 10, gemas = 10, pedra = 150, madeira = 60}, dias = DIAS_LEGADO, estruturas = {'biblioteca', 'templo'},
     efeitos = {felicidade = 10, moral = 10}},
    -- Lothlórien -------------------------------------------------------------------------------------------
    {id = 'arcos_elficos', raca = 'lothlorien', ramo = 'militar', requer = {'treinamento_militar'},
     custo = {madeira = 40}, dias = 42, especialistas = {soldados = 2}, efeitos = {forca = 0.15},
     habilidade = {grupo = 'soldados', niveis = 1}},
    {id = 'cordas_de_lorien', raca = 'lothlorien', ramo = 'economica', custo = {tecido = 15}, dias = 42,
     especialistas = {artesaos = 2}, efeitos = {comercio = 0.10, floresta = 0.15}},
    {id = 'cancoes_de_lorien', raca = 'lothlorien', ramo = 'cultural', requer = {'festivais'},
     custo = {bebida = 20, tecido = 10, gemas = 2}, dias = 42, efeitos = {felicidade = 8, moral = 5}},
    {id = 'espelho_de_galadriel', raca = 'lothlorien', ramo = 'cientifica', legado = true,
     requer = {'arcos_elficos', 'cordas_de_lorien', 'cancoes_de_lorien', 'escrita'},
     custo = {gemas = 15, ouro = 8, tecido = 40, madeira = 80}, dias = DIAS_LEGADO, estruturas = {'biblioteca'},
     efeitos = {felicidade = 10, moral = 10}},
    -- Mordor -----------------------------------------------------------------------------------------------
    {id = 'forja_negra', raca = 'mordor', ramo = 'militar', requer = {'metalurgia_avancada'},
     custo = {ferro = 20, madeira = 40}, dias = 42, estruturas = {'forja'}, especialistas = {metalurgicos = 2},
     efeitos = {equipamento = 0.20, forca = 0.10}, habilidade = {grupo = 'metalurgicos', niveis = 1},
     receitas_mod = {'TM_FERRO_NEGRO'}},
    {id = 'tuneis', raca = 'mordor', ramo = 'economica', requer = {'mineracao_aprimorada'}, custo = {madeira = 30},
     dias = 42, especialistas = {mineiros = 3}, efeitos = {mineracao = 0.15, marcha = 0.10}},
    {id = 'disciplina_de_ferro', raca = 'mordor', ramo = 'cultural', requer = {'treinamento_militar'},
     custo = {armas = 6, alimentos = 20}, dias = 42, efeitos = {moral = 10, producao = 0.05}},
    {id = 'olho_sem_palpebra', raca = 'mordor', ramo = 'militar', legado = true,
     requer = {'forja_negra', 'tuneis', 'disciplina_de_ferro', 'fortificacoes'},
     custo = {ferro = 60, gemas = 10, ouro = 10, pedra = 100}, dias = DIAS_LEGADO, estruturas = {'forja', 'quartel'},
     efeitos = {forca = 0.10, moral = 10}},
}

-- balanceamento (simulação de 10 anos): com os dias da tabela, a IA chegava ao legado em ~15 meses.
-- Os dias de pesquisa valem o triplo e o legado ainda exige um reino que já domina boa parte da árvore.
-- v0.17: com 14 a vitória tecnológica encerrava ~90% das partidas em 3,5 anos; agora a árvore inteira (17)
FATOR_DIAS = 4                 -- v0.17: era 3 (legado em ~4 anos); agora ~5 anos para a IA
LEGADO_MINIMO = 17             -- tecnologias concluídas antes de poder pesquisar o legado (a árvore inteira do povo)

POR_ID, ESTRUTURA = {}, {}
for i, t in ipairs(TECNOLOGIAS) do
    t.ordem = i
    t.dias = t.dias * FATOR_DIAS
    if t.legado then t.minimo = LEGADO_MINIMO end
    POR_ID[t.id] = t
end
for _, e in ipairs(ESTRUTURAS) do ESTRUTURA[e.id] = e end

local function n(x) return tonumber(x) or 0 end

function obter(id) return POR_ID[id] end

-- tecnologias que o reino pode ter (comuns + as do seu povo), na ordem da árvore
function do_reino(reino)
    local l = {}
    for _, t in ipairs(TECNOLOGIAS) do
        if not t.raca or t.raca == reino then l[#l + 1] = t end
    end
    return l
end

function legado_de(reino)
    for _, t in ipairs(TECNOLOGIAS) do if t.raca == reino and t.legado then return t end end
end

-- todas as receitas do DF controladas por tecnologias -> id da tecnologia
RECEITA_TEC = {}
for _, t in ipairs(TECNOLOGIAS) do
    for _, r in ipairs(t.receitas or {}) do RECEITA_TEC[r] = t.id end
    for _, r in ipairs(t.receitas_mod or {}) do RECEITA_TEC[r] = t.id end      -- reações do mod (v0.13)
end

-- receitas ainda bloqueadas para quem pesquisou `feitas`
function receitas_bloqueadas(feitas)
    local l = {}
    for r, tec in pairs(RECEITA_TEC) do
        if not (feitas or {})[tec] then l[r] = true end
    end
    return l
end

-------------------------------------------------------------------------------
-- Estado de pesquisa de um reino: {feitas = {id = dia}, atual = {id, progresso, total}, esp = ramo}
-------------------------------------------------------------------------------

function novo_estado() return {feitas = {}} end

function normalizar_estado(e)
    e = type(e) == 'table' and e or {}
    local feitas = {}
    for id, d in pairs(type(e.feitas) == 'table' and e.feitas or {}) do
        if POR_ID[id] then feitas[id] = tonumber(d) or 0 end
    end
    e.feitas = feitas
    if type(e.atual) ~= 'table' or not POR_ID[e.atual.id] then e.atual = nil
    else
        e.atual.progresso = math.max(0, n(e.atual.progresso))
        e.atual.total = math.max(1, n(e.atual.total))
    end
    local ok = false
    for _, r in ipairs(RAMOS) do if r == e.esp then ok = true end end
    if not ok then e.esp = nil end
    return e
end

function quantas(e)
    local c = 0
    for _ in pairs((e or {}).feitas or {}) do c = c + 1 end
    return c
end

-- pontos de tecnologia (pontuação): comuns 1, do povo 2, legado 5
function pontos(e)
    local p = 0
    for id in pairs((e or {}).feitas or {}) do
        local t = POR_ID[id]
        p = p + (t.legado and PONTOS.legado or (t.raca and PONTOS.raca or PONTOS.comum))
    end
    return p
end

-- custo (recursos) e duração já com a especialização
function custo(id, esp)
    local t = POR_ID[id]
    if not t then return {} end
    local f = (esp and esp == t.ramo and not t.legado) and ESPECIALIZACAO.custo or 1
    local c = {}
    for k, v in pairs(t.custo or {}) do c[k] = math.max(1, math.ceil(v * f)) end
    return c
end

function dias(id, esp)
    local t = POR_ID[id]
    if not t then return 0 end
    local f = (esp and esp == t.ramo and not t.legado) and ESPECIALIZACAO.dias or 1
    return math.max(1, math.ceil(t.dias * f))
end

-- soma de efeitos: tecnologias feitas + especialização + estruturas presentes
function bonus(e, estruturas)
    local b = {}
    local function somar(ef)
        for k, v in pairs(ef or {}) do b[k] = (b[k] or 0) + v end
    end
    for id in pairs((e or {}).feitas or {}) do somar(POR_ID[id].efeitos) end
    if e and e.esp then somar(EFEITO_ESPECIALIZACAO[e.esp]) end
    for id, q in pairs(estruturas or {}) do
        if n(q) > 0 and ESTRUTURA[id] then somar(ESTRUTURA[id].efeitos) end
    end
    return b
end

-- multiplicador de um modificador do reino (ex.: 'mineracao') com os bônus; produção geral entra em todos
function fator(b, chave)
    return 1 + n((b or {})[chave]) + (MODIFICADORES[chave] and n((b or {}).producao) or 0)
end

-- velocidade da pesquisa (progresso por dia)
function velocidade(b, produtividade)
    return (1 + n((b or {}).pesquisa)) * (produtividade or 1)
end

local function M(k, p) return {k = k, p = p} end

-- tem recursos? rec = estoque por categoria (o que pode ser gasto)
function falta_recurso(c, rec)
    for _, k in ipairs({'alimentos', 'bebida', 'madeira', 'pedra', 'minerio', 'ferro', 'ouro', 'mithril',
                        'outros_metais', 'armas', 'armaduras', 'roupas', 'tecido', 'gemas'}) do
        if c[k] and n((rec or {})[k]) < c[k] then return k end
    end
end

-- pode pesquisar? ctx = {reino, estado, estruturas = {id = n}, pop = {funcao = n}, rec (opcional: confere custo)}
-- retorna true | false, motivo (mensagem)
function pode_pesquisar(id, ctx)
    local t = POR_ID[id]
    if not t then return false, M('tec.motivo.desconhecida') end
    local e = ctx.estado or {}
    if t.raca and t.raca ~= ctx.reino then return false, M('tec.motivo.outro_povo') end
    if (e.feitas or {})[id] then return false, M('tec.motivo.feita') end
    if e.atual then
        if e.atual.id == id then return false, M('tec.motivo.em_andamento') end
        return false, M('tec.motivo.ocupado', {tec = '@tec.' .. e.atual.id .. '.nome'})
    end
    for _, r in ipairs(t.requer or {}) do
        if not (e.feitas or {})[r] then return false, M('tec.motivo.requer', {tec = '@tec.' .. r .. '.nome'}) end
    end
    if t.minimo and quantas(e) < t.minimo then return false, M('tec.motivo.minimo', {n = t.minimo}) end
    for _, s in ipairs(t.estruturas or {}) do
        if n((ctx.estruturas or {})[s]) <= 0 then return false, M('tec.motivo.estrutura', {estrutura = '@estrutura.' .. s}) end
    end
    local pop = ctx.pop or {}
    for f, q in pairs(t.especialistas or {}) do
        if n(pop[f]) < q then return false, M('tec.motivo.especialistas', {n = q, funcao = '@pop.' .. f}) end
    end
    if t.adultos and n(pop.total) - n(pop.criancas) < t.adultos then
        return false, M('tec.motivo.adultos', {n = t.adultos})
    end
    if ctx.rec then
        local k = falta_recurso(custo(id, e.esp), ctx.rec)
        if k then return false, M('tec.motivo.recurso', {recurso = '@recurso.' .. k}) end
    end
    return true
end

-- começa a pesquisa (o custo já foi pago por quem chamou)
function iniciar(e, id)
    e.atual = {id = id, progresso = 0, total = dias(id, e.esp)}
end

-- avança um dia; devolve o id concluído (ou nil)
function avancar(e, vel, dia)
    local a = e.atual
    if not a then return nil end
    a.progresso = a.progresso + math.max(0, vel or 1)
    if a.progresso >= a.total then
        e.feitas[a.id] = dia or 0
        e.atual = nil
        return a.id
    end
end

-- escolhe a especialização (uma vez por partida)
function especializar(e, ramo)
    if e.esp then return false, M('tec.motivo.ja_especializado') end
    for _, r in ipairs(RAMOS) do
        if r == ramo then e.esp = ramo return true end
    end
    return false, M('tec.motivo.ramo_invalido')
end

-- estruturas: a obra exige que não haja outra em andamento e que o reino ainda não tenha a estrutura
function pode_construir(id, estruturas, obra, rec)
    local d = ESTRUTURA[id]
    if not d then return false, M('tec.motivo.desconhecida') end
    if n((estruturas or {})[id]) > 0 then return false, M('tec.motivo.ja_tem') end
    if obra then return false, M('tec.motivo.obra') end
    if rec then
        local k = falta_recurso(d.custo, rec)
        if k then return false, M('tec.motivo.recurso', {recurso = '@recurso.' .. k}) end
    end
    return true
end

function contar_estruturas(estruturas)
    local c = 0
    for _, e in ipairs(ESTRUTURAS) do if n((estruturas or {})[e.id]) > 0 then c = c + 1 end end
    return c
end

-- visão pública (snapshot)
function publico(e)
    if not e then return nil end
    local f = {}
    for id, d in pairs(e.feitas or {}) do f[id] = d end
    return {feitas = f, atual = e.atual and {id = e.atual.id, progresso = math.floor(e.atual.progresso * 10) / 10,
                                             total = e.atual.total} or nil, esp = e.esp}
end
