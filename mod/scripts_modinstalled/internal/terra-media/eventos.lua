--@ module = true
-- Eventos aleatórios e históricos (PRO-06..08). PURO e determinístico: o sorteio vem de fora (sorte()).
--
-- Uma vez por mês cada reino pode sofrer um evento, com chance definida pela regra da partida (`eventos`).
-- O tipo é sorteado por pesos que dependem do reino (terreno, população, moral, povo). O evento gerado é só
-- dados; a partida aplica o MESMO efeito dos dois lados (PRO-07):
--   * IA: no modelo da simulação (estoques, população, baixas);
--   * humano: vira um evento da sala que o cliente executa no DF (itens de verdade, doença, mortes, migrantes,
--     pensamentos/estresse dos cidadãos).
-- Efeitos temporários (moral, felicidade, produtividade, saúde) entram no bem-estar (racas.lua) de ambos.
-- Eventos históricos da Terceira Era (opcionais, regra `historicos`) acontecem em momentos fixos da partida.

FREQUENCIA = {nenhum = 0, raros = 0.15, normais = 0.3, frequentes = 0.5}   -- chance por reino por mês
ORDEM_FREQUENCIA = {'nenhum', 'raros', 'normais', 'frequentes'}
MAX_REGISTRO = 60

TIPOS = {'mina_rara', 'epidemia', 'invasao', 'disputa_interna', 'migracao', 'desastre', 'descoberta', 'revolta',
         'artefato'}
PESO_BASE = {mina_rara = 1, epidemia = 0.8, invasao = 1, disputa_interna = 0.6, migracao = 1, desastre = 0.8,
             descoberta = 0.7, revolta = 1, artefato = 0.3}

-- criaturas que atacam, pelo terreno da capital: força de cada uma e quantas vêm no máximo. O bando é do tamanho
-- da defesa do reino (ctx.poder) vezes um sorteio em FORCA_BANDO: às vezes vence, às vezes é repelido
FORCA_BANDO = {0.5, 1.4}
MAX_BAIXAS = 0.25                -- um ataque de criaturas mata no máximo esta fração dos adultos
DIAS_CARENCIA = 56               -- nenhum evento aleatório nos 2 primeiros meses da partida
CRIATURAS = {
    wargs = {forca = 14, n = {4, 8}},
    trolls = {forca = 45, n = {1, 3}},
    aranhas = {forca = 12, n = {5, 9}},
    orcs = {forca = 15, n = {4, 8}},
}
CRIATURA_DO_TERRENO = {planicie = 'wargs', montanha = 'trolls', colinas = 'orcs', floresta = 'aranhas',
                       cinzas = 'aranhas', pantano = 'orcs', deserto = 'wargs'}

-- desastres: categoria que se perde e fração
DESASTRES = {
    incendio = {cat = 'madeira', frac = 0.35},
    desabamento = {cat = 'pedra', frac = 0.3, mortos = 1},
    inundacao = {cat = 'alimentos', frac = 0.25},
    praga = {cat = 'alimentos', frac = 0.3},
}

-- pensamentos/emoções no DF (tokens; o adaptador ignora os que não existirem nesta versão do DF)
HUMOR = {
    disputa = {estresse = 8000, emocao = 'ANGER', pensamento = 'Argument', fracao = 0.5},
    revolta = {estresse = 12000, emocao = 'ANGER', pensamento = 'Argument', fracao = 0.7},
    alegria = {estresse = -8000, emocao = 'JOY', pensamento = 'AcquiredItem', fracao = 1},
    artefato = {estresse = -12000, emocao = 'JOY', pensamento = 'AcquireArtifact', fracao = 1},
    luto = {estresse = 5000, emocao = 'SADNESS', pensamento = 'Cavein', fracao = 1},
    medo = {estresse = 6000, emocao = 'FEAR', pensamento = 'Attacked', fracao = 1},
}

-- arma lendária de cada povo (artefato)
ARTEFATOS = {
    erebor = {tipo = 'WEAPON', subtipo = 'ITEM_WEAPON_AXE_BATTLE', material = 'INORGANIC:MITHRIL'},
    gondor = {tipo = 'WEAPON', subtipo = 'ITEM_WEAPON_SWORD_LONG', material = 'INORGANIC:STEEL'},
    lothlorien = {tipo = 'WEAPON', subtipo = 'ITEM_WEAPON_SWORD_LONG', material = 'INORGANIC:SILVER'},
    mordor = {tipo = 'WEAPON', subtipo = 'ITEM_WEAPON_SCIMITAR', material = 'INORGANIC:STEEL'},
}
VALOR_ARTEFATO = 3000

local function n(x) return tonumber(x) or 0 end
local function contem(l, v) for _, x in ipairs(l or {}) do if x == v then return true end end return false end
local function intervalo(sorte, a, b) return a + math.floor(sorte() * (b - a + 1)) end

-------------------------------------------------------------------------------
-- Sorteio
-------------------------------------------------------------------------------

-- ctx = {reino, resumo = {populacao, recursos, abastecimento_dias}, bem = racas.avaliar(...), terreno_capital,
--        terrenos = {terreno = regiões}, conquistadas = {regiões tomadas de outros}, pop_max}
function pesos(ctx)
    local pop = (ctx.resumo or {}).populacao or {}
    local total = n(pop.total)
    local bem = ctx.bem or {}
    local moral = bem.moral or 50
    local t = ctx.terrenos or {}
    local p = {}
    for _, k in ipairs(TIPOS) do p[k] = PESO_BASE[k] end
    -- mina rara: terras altas e povos mineiros
    local altas = n(t.montanha) + n(t.colinas) + n(t.cinzas)
    p.mina_rara = p.mina_rara * (altas > 0 and 1.5 or 0.4) * ((ctx.reino == 'erebor' or ctx.reino == 'mordor') and 1.5 or 1)
    -- epidemia: reinos cheios e famintos; elfos quase não adoecem
    local comida = ((bem.necessidades or {}).comida) or 100
    p.epidemia = p.epidemia * (total > 40 and 2 or 1) * (comida < 30 and 1.5 or 1) * (ctx.resistencia or 1)
    -- disputa interna: moral baixa e hierarquia fraca (multiplicador de racas.avaliar)
    p.disputa_interna = p.disputa_interna * (bem.disputa or 1)
    -- migração: só com comida e espaço
    if n((ctx.resumo or {}).abastecimento_dias) < 30 or total >= (ctx.pop_max or 200) then p.migracao = 0 end
    -- revolta: só com o povo descontente
    if moral >= 30 then p.revolta = 0 end
    if total <= 0 then return {} end
    return p
end

-- sorteia o evento do mês para um reino (nil = nada acontece)
function sortear(ctx, sorte, frequencia)
    local chance = FREQUENCIA[frequencia] or 0
    if chance <= 0 or sorte() >= chance then return nil end
    local p = pesos(ctx)
    local soma = 0
    for _, k in ipairs(TIPOS) do soma = soma + n(p[k]) end
    if soma <= 0 then return nil end
    local x = sorte() * soma
    for _, k in ipairs(TIPOS) do
        x = x - n(p[k])
        if x < 0 then return k end
    end
    return TIPOS[#TIPOS]
end

-------------------------------------------------------------------------------
-- Efeitos (dados; quem aplica é a partida)
-------------------------------------------------------------------------------

-- evento = {tipo, variante, reino, temporario = {felicidade, moral, produtividade, saude, dias},
--           itens = {cat = quantidade de itens do catálogo}, extras = {itens serializados}, tesouro,
--           perda = {cat, frac}, mortos, migrantes, doenca (fração), humor = HUMOR.x,
--           invasao = {criatura, n, forca}, regiao_livre, msg = {k, p}}
local GERAR = {}

function GERAR.mina_rara(ctx, sorte)
    local ev = {itens = {minerio = intervalo(sorte, 10, 20), gemas = intervalo(sorte, 2, 5)},
                temporario = {moral = 5, felicidade = 5, dias = 56}}
    if ctx.reino == 'erebor' then ev.itens.mithril = intervalo(sorte, 1, 3) ev.variante = 'mithril' end
    return ev
end

function GERAR.epidemia(ctx, sorte)
    local r = ctx.resistencia or 1
    return {doenca = 0.3 * r, temporario = {saude = -math.floor(40 * r), produtividade = -0.15 * r,
                                             felicidade = -math.floor(10 * r), dias = 56}}
end

function GERAR.invasao(ctx, sorte)
    local cr = CRIATURA_DO_TERRENO[ctx.terreno_capital] or 'orcs'
    local d = CRIATURAS[cr]
    local alvo = (ctx.poder or d.forca * d.n[1]) * (FORCA_BANDO[1] + sorte() * (FORCA_BANDO[2] - FORCA_BANDO[1]))
    local n = math.max(1, math.min(d.n[2], math.floor(alvo / d.forca + 0.5)))
    return {variante = cr, invasao = {criatura = cr, n = n, forca = d.forca}}
end

function GERAR.disputa_interna(ctx, sorte)
    return {humor = HUMOR.disputa, temporario = {moral = -15, produtividade = -0.1, dias = 84}}
end

function GERAR.migracao(ctx, sorte)
    return {migrantes = intervalo(sorte, 3, 6), temporario = {felicidade = 3, dias = 28}}
end

function GERAR.desastre(ctx, sorte)
    local nomes = {'incendio', 'desabamento', 'inundacao', 'praga'}
    local v = nomes[intervalo(sorte, 1, #nomes)]
    local d = DESASTRES[v]
    return {variante = v, perda = {cat = d.cat, frac = d.frac}, mortos = d.mortos,
            humor = d.mortos and HUMOR.luto or nil, temporario = {felicidade = -8, dias = 56}}
end

function GERAR.descoberta(ctx, sorte)
    return {itens = {ouro = intervalo(sorte, 2, 4), gemas = intervalo(sorte, 2, 4)}, humor = HUMOR.alegria,
            temporario = {felicidade = 10, dias = 56}}
end

function GERAR.revolta(ctx, sorte)
    local l = ctx.conquistadas or {}
    if #l > 0 then
        local reg = l[intervalo(sorte, 1, #l)]
        return {variante = 'regiao', regiao_livre = reg, humor = HUMOR.revolta,
                temporario = {moral = -10, dias = 84}}
    end
    return {variante = 'capital', humor = HUMOR.revolta, perda = {cat = 'alimentos', frac = 0.1},
            temporario = {produtividade = -0.3, moral = -5, dias = 28}}
end

function GERAR.artefato(ctx, sorte)
    local a = ARTEFATOS[ctx.reino] or ARTEFATOS.gondor
    local it = {tipo = a.tipo, subtipo = a.subtipo, material = a.material, qualidade = 5, valor = VALOR_ARTEFATO,
                chave = a.tipo .. ':' .. a.subtipo .. ':' .. a.material}
    return {extras = {it}, tesouro = VALOR_ARTEFATO, humor = HUMOR.artefato,
            temporario = {moral = 10, felicidade = 15, dias = 168}}
end

-- gera o evento `tipo` para o reino do contexto
function gerar(tipo, ctx, sorte)
    local f = GERAR[tipo]
    if not f then return nil end
    local ev = f(ctx, sorte)
    ev.tipo, ev.reino = tipo, ctx.reino
    return ev
end

-- chave do texto do evento ('acontecimento.desastre.incendio', 'acontecimento.mina_rara'...)
function chave_msg(ev)
    if ev.historico then return 'historico.' .. ev.historico .. '.texto' end
    if ev.tipo == 'invasao' then return 'acontecimento.invasao' end   -- a criatura vai como parâmetro
    return 'acontecimento.' .. ev.tipo .. (ev.variante and ('.' .. ev.variante) or '')
end

-- efeito temporário pronto para a lista do reino (racas.somar_efeitos)
function efeito_temporario(ev, dia)
    local t = ev.temporario
    if not t then return nil end
    local nome = ev.historico and ('historico.' .. ev.historico .. '.nome') or ('evento_nome.' .. ev.tipo)
    return {fonte = chave_msg(ev), nome = nome, felicidade = t.felicidade, moral = t.moral, produtividade = t.produtividade,
            saude = t.saude, ate = (dia or 0) + (t.dias or 28)}
end

-------------------------------------------------------------------------------
-- Eventos históricos da Terceira Era (PRO-08): momento = fração da duração da partida.
-- Cada um aplica, nos reinos citados, os mesmos tipos de efeito dos eventos aleatórios.
-------------------------------------------------------------------------------

HISTORICOS = {
    {id = 'sombra_dol_guldur', momento = 0.06, efeitos = {
        lothlorien = {temporario = {felicidade = -10, moral = -5, dias = 112}},
        mordor = {temporario = {moral = 10, dias = 112}}}},
    {id = 'concilio_branco', momento = 0.18, efeitos = {
        lothlorien = {temporario = {moral = 15, felicidade = 10, dias = 112}, humor = HUMOR.alegria},
        mordor = {migrantes = 5}}},
    {id = 'retorno_a_mordor', momento = 0.32, efeitos = {
        mordor = {migrantes = 6, itens = {armas = 4}},
        gondor = {temporario = {moral = -10, dias = 84}}}},
    {id = 'monte_da_perdicao', momento = 0.46, efeitos = {
        mordor = {temporario = {produtividade = 0.1, dias = 168}},
        gondor = {invasao = {criatura = 'orcs', n = 6, forca = 15}}}},
    {id = 'mensageiro_em_erebor', momento = 0.6, efeitos = {
        erebor = {temporario = {moral = 12, felicidade = -5, dias = 168}}}},
    {id = 'conselho_de_elrond', momento = 0.72, efeitos = {
        erebor = {temporario = {moral = 8, dias = 112}},
        gondor = {temporario = {moral = 8, dias = 112}},
        lothlorien = {temporario = {moral = 8, dias = 112}}}},
    {id = 'cerco_de_gondor', momento = 0.85, efeitos = {
        gondor = {invasao = {criatura = 'orcs', n = 10, forca = 15}, humor = HUMOR.medo},
        mordor = {temporario = {moral = 10, felicidade = 5, dias = 84}}}},
}

-- históricos que vencem hoje: dia atual, duração total (dias), feitos = {id = true}, participantes, derrotado(r)
-- devolve lista de eventos prontos ({tipo = 'historico', historico = id, reino, ...})
function historicos_do_dia(dia, total_dias, feitos, participantes, derrotado)
    local lista = {}
    for _, h in ipairs(HISTORICOS) do
        if not feitos[h.id] and dia >= math.floor(h.momento * total_dias) then
            feitos[h.id] = true
            -- registro geral primeiro (todos ficam sabendo, mesmo quem não é afetado)
            lista[#lista + 1] = {tipo = 'historico', historico = h.id, noticia = true}
            for _, r in ipairs(participantes or {}) do
                local e = h.efeitos[r]
                if e and not (derrotado and derrotado(r)) then
                    local ev = {tipo = 'historico', historico = h.id, reino = r}
                    for k, v in pairs(e) do ev[k] = v end
                    lista[#lista + 1] = ev
                end
            end
        end
    end
    return lista
end

function frequencia_valida(f)
    return contem(ORDEM_FREQUENCIA, f)
end
