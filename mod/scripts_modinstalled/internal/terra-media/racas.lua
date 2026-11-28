--@ module = true
-- Regras próprias de cada povo (RAC-03..06) e necessidades por raça (RAC-07) -> bem-estar do reino, que mexe
-- na produtividade e na moral (ECO-07). PURO: recebe um contexto com números e devolve números.
--
-- O MESMO cálculo vale para humanos e IA (paridade): o contexto de um humano vem do censo da fortaleza (camas,
-- árvores cortadas, estoques); o da IA vem do modelo da simulação. Efeitos:
--   * produtividade: multiplica a produção do modelo da IA e a renda de território de todos;
--   * moral: multiplica a força dos soldados na batalha (ataque e defesa);
--   * felicidade: no DF, vira estresse/alívio diário dos cidadãos (df_adaptador.afetar_humor).
-- Eventos (eventos.lua) e a guerra deixam efeitos temporários que entram aqui.

NECESSIDADES = {'comida', 'bebida', 'moradia', 'saude', 'organizacao'}
DIAS_PLENOS = 60                 -- estoque de comida/bebida que satisfaz por completo
CONSUMO = {comida = 1 / 10, bebida = 1 / 5}   -- por pessoa por dia (o mesmo de censo.CONSUMO_DIARIO)

-- prazos (dias) das memórias de guerra e comércio
DIAS_RANCOR = 168
DIAS_VITORIA = 84
DIAS_COMERCIO = 84
DIAS_PAZ_ORC = 168
ARVORES_TOLERADAS = 1            -- árvores cortadas por mês a cada 10 elfos sem ofender ninguém
ARVORES_POR_TORA = 1 / 3         -- no modelo: uma árvore rende ~3 toras
ESTRESSE_CORTE = 6000            -- no DF: estresse de cada elfo quando uma árvore é derrubada
HUMOR_CORTE = {emocao = 'SADNESS', pensamento = 'ArtDefacement'}   -- pensamento visível (se o DF tiver o token)

-- v0.17 (D-53): fronteiras — todo povo administra bem até LIMITE_REGIOES regiões (capital incluída) mais o extra
-- do povo (`limite_regioes`) e das tecnologias (efeito `regioes`). Cada região além disso pesa no bem-estar.
LIMITE_REGIOES = 5
FRONTEIRA_POR_REGIAO = {felicidade = -6, moral = -4, produtividade = -0.04}
FRONTEIRA_MAX = {felicidade = -30, moral = -20, produtividade = -0.2}
REGRAS_COMUNS = {'fronteiras'}
PRODUTIVIDADE = {base = 0.75, humor = 0.4}   -- produtividade = base + humor × felicidade/100 (+ regras e efeitos)

-- pesos das necessidades (0 = o povo não precisa) e regras próprias de cada reino
POVOS = {
    erebor = {pesos = {comida = 1, bebida = 2, moradia = 1, saude = 1, organizacao = 0.5}, natalidade = 1.0,
              regras = {'bebida_essencial', 'amor_ao_ouro', 'rancor'}},
    lothlorien = {pesos = {comida = 1, bebida = 0.5, moradia = 0, saude = 0.5, organizacao = 0.5}, natalidade = 0.4,
                  colheita_gentil = 0.15, resistencia_doenca = 0.3,
                  regras = {'desmatamento', 'beleza', 'vida_longa', 'talans'}},
    gondor = {pesos = {comida = 1.2, bebida = 0.8, moradia = 1.2, saude = 1, organizacao = 1}, natalidade = 1.25,
              renda = 1.15, limite_regioes = 1, regras = {'adaptaveis', 'comercio', 'expansao'}},
    -- orcs/goblins do DF não comem nem bebem (reinos.nao_come): comida e bebida não pesam (v0.17)
    mordor = {pesos = {comida = 0, bebida = 0, moradia = 0.5, saude = 0.5, organizacao = 2}, natalidade = 1.5, nao_come = true,
              -- v0.17: sob o chicote — a produtividade depende menos do humor (base 0,82 + 0,33 × felicidade)
              produtividade = {base = 0.82, humor = 0.33},
              regras = {'hierarquia', 'sede_de_conquista', 'forca_e_armas'}},
}
local NEUTRO = {pesos = {comida = 1, bebida = 1, moradia = 1, saude = 1, organizacao = 1}, natalidade = 1, regras = {}}

function povo(reino) return POVOS[reino] or NEUTRO end
-- quantas regiões o reino administra sem sobre-extensão. extra = bônus das tecnologias (efeito `regioes`)
function limite_regioes(reino, extra)
    return LIMITE_REGIOES + (povo(reino).limite_regioes or 0) + math.floor(tonumber(extra) or 0)
end
function natalidade(reino) return povo(reino).natalidade or 1 end
function multiplicador_renda(reino) return povo(reino).renda or 1 end
-- fração da madeira do modelo que vem de árvores derrubadas (elfos recolhem madeira caída)
function fracao_corte(reino) return povo(reino).colheita_gentil or 1 end
-- quanto uma epidemia pesa sobre o povo (elfos quase não adoecem)
function resistencia_doenca(reino) return povo(reino).resistencia_doenca or 1 end

local function lim(x, a, b) return math.max(a, math.min(b, x)) end
local function n(x) return tonumber(x) or 0 end

-------------------------------------------------------------------------------
-- Regras próprias: cada uma devolve {ativa, felicidade, moral, produtividade, valor} (valor = para exibir)
-------------------------------------------------------------------------------

local REGRAS = {}

-- Anões: sem bebida não há humor nem moral (RAC-03)
function REGRAS.bebida_essencial(c)
    if c.dias_bebida < 10 then
        return {ativa = true, felicidade = -20, moral = -15, produtividade = -0.15, estresse = 2500,
                valor = math.floor(c.dias_bebida)}
    end
    return {ativa = false, valor = math.floor(c.dias_bebida)}
end
-- Anões: ouro, gemas e mithril guardados alegram o povo
function REGRAS.amor_ao_ouro(c)
    local tesouro = (n(c.rec.ouro) + n(c.rec.gemas) + n(c.rec.mithril) * 5) / math.max(1, c.pop.total)
    local b = math.floor(math.min(15, tesouro * 3))
    return {ativa = b > 0, felicidade = b, valor = b}
end
-- Anões: quem os ataca ganha um inimigo para sempre — a moral sobe, a alegria cai
function REGRAS.rancor(c)
    local d = c.guerra.dias_atacado
    if d and d < DIAS_RANCOR then return {ativa = true, moral = 15, felicidade = -5, valor = DIAS_RANCOR - d} end
    return {ativa = false}
end

-- Elfos: derrubar árvores fere o povo (RAC-04). índice = árvores no mês por 10 elfos
function REGRAS.desmatamento(c)
    local indice = n(c.arvores) * 10 / math.max(1, c.pop.total)
    local excesso = indice - ARVORES_TOLERADAS
    if excesso > 0 then
        return {ativa = true, felicidade = -math.floor(math.min(40, excesso * 8)),
                produtividade = -math.min(0.15, excesso * 0.03), valor = math.floor(n(c.arvores))}
    end
    return {ativa = false, valor = math.floor(n(c.arvores))}
end
-- Elfos: beleza, música e artesanato (artesãos e tecidos, roupas e gemas guardados)
function REGRAS.beleza(c)
    local adultos = math.max(1, c.pop.total - n(c.pop.criancas))
    local belos = (n(c.rec.roupas) + n(c.rec.tecido) + n(c.rec.gemas)) / math.max(1, c.pop.total)
    local b = math.floor(math.min(20, n(c.pop.artesaos) / adultos * 60 + belos * 2))
    return {ativa = b > 0, felicidade = b, valor = b}
end
-- Elfos: vida longa — nascem poucos e quase não adoecem (efeito na simulação e nos eventos)
function REGRAS.vida_longa(c)
    return {ativa = true, valor = math.floor(natalidade(c.reino) * 100)}
end
-- Elfos: vivem nos talans, nas árvores — moradia não pesa
function REGRAS.talans(c)
    return {ativa = true}
end

-- Homens: adaptáveis — qualquer terreno rende mais (efeito na renda de território)
function REGRAS.adaptaveis(c)
    return {ativa = true, valor = math.floor((multiplicador_renda(c.reino) - 1) * 100 + 0.5)}
end
-- Homens: comércio e diplomacia — caravanas recentes animam o reino
function REGRAS.comercio(c)
    local d = c.dias_comercio
    if d and d < DIAS_COMERCIO then return {ativa = true, moral = 10, felicidade = 10, valor = DIAS_COMERCIO - d} end
    return {ativa = false}
end
-- Homens: expansão — cada região além da capital é motivo de orgulho
function REGRAS.expansao(c)
    local extra = math.max(0, n(c.regioes) - 1)
    local b = math.min(15, extra * 3)
    return {ativa = b > 0, moral = b, felicidade = math.floor(b / 3), valor = extra}
end

-- Todos: fronteiras — regiões além do limite são difíceis de governar (D-53). valor = regiões, limite = limite
function REGRAS.fronteiras(c)
    local excesso = n(c.regioes) - c.limite
    if excesso > 0 then
        local F, X = FRONTEIRA_POR_REGIAO, FRONTEIRA_MAX
        return {ativa = true, felicidade = math.max(X.felicidade, F.felicidade * excesso),
                moral = math.max(X.moral, F.moral * excesso),
                produtividade = math.max(X.produtividade, F.produtividade * excesso),
                valor = math.floor(n(c.regioes)), limite = c.limite}
    end
    return {ativa = false, valor = math.floor(n(c.regioes)), limite = c.limite}
end

-- Orcs: hierarquia — sem chefes e guerreiros suficientes (20% dos adultos) eles brigam entre si (RAC-06)
function REGRAS.hierarquia(c)
    local s = c.necessidades.organizacao / 100
    if s < 1 then
        return {ativa = true, moral = -math.floor((1 - s) * 20), produtividade = -(1 - s) * 0.1, valor = math.floor(s * 100),
                disputa = 3}
    end
    return {ativa = false, valor = 100}
end
-- Orcs: vitórias e saque animam; paz longa os deixa inquietos
function REGRAS.sede_de_conquista(c)
    local g = c.guerra
    if g.dias_vitoria and g.dias_vitoria < DIAS_VITORIA then
        return {ativa = true, moral = 20, felicidade = 10, valor = 1}
    end
    if (g.dias_paz or 0) > DIAS_PAZ_ORC then
        return {ativa = true, moral = -15, felicidade = -10, estresse = 1500, valor = -1}
    end
    return {ativa = false, valor = 0}
end
-- Orcs: força e armas — meio arsenal por adulto, ou a moral cai
function REGRAS.forca_e_armas(c)
    local adultos = math.max(1, c.pop.total - n(c.pop.criancas))
    local r = n(c.rec.armas) / adultos
    if r >= 0.5 then return {ativa = true, moral = 10, valor = math.floor(r * 100)} end
    return {ativa = true, moral = -5, valor = math.floor(r * 100)}
end

-------------------------------------------------------------------------------
-- Necessidades
-------------------------------------------------------------------------------

local function satisfacao(c, reino)
    local pop = c.pop
    local total = math.max(1, pop.total)
    local s = {}
    s.comida = c.nao_come and 1 or lim((c.dias_comida or 0) / DIAS_PLENOS, 0, 1)
    s.bebida = c.nao_come and 1 or lim((c.dias_bebida or 0) / DIAS_PLENOS, 0, 1)
    s.moradia = lim(n(c.moradia) / total, 0, 1)
    local saude = 1 + (c.efeitos_soma.saude or 0) / 100
    if (c.fome or 0) > 0 and not c.nao_come then saude = saude - 0.5 end
    s.saude = lim(saude, 0, 1)
    local adultos = math.max(1, total - n(pop.criancas))
    if reino == 'mordor' then
        -- hierarquia: chefes e guerreiros sobre os adultos
        s.organizacao = lim((n(pop.soldados) + n(pop.nobres)) / adultos / 0.2, 0, 1)
    else
        s.organizacao = lim(0.6 + 0.4 * n(pop.nobres) / math.max(1, total / 20), 0, 1)
    end
    return s
end

-- soma dos efeitos temporários ainda ativos (eventos, guerra)
function somar_efeitos(efeitos, dia)
    local s = {felicidade = 0, moral = 0, produtividade = 0, saude = 0}
    for _, e in ipairs(efeitos or {}) do
        if not e.ate or e.ate > (dia or 0) then
            for k in pairs(s) do s[k] = s[k] + n(e[k]) end
        end
    end
    return s
end

-- remove efeitos vencidos (devolve a lista nova)
function limpar_efeitos(efeitos, dia)
    local l = {}
    for _, e in ipairs(efeitos or {}) do
        if not e.ate or e.ate > (dia or 0) then l[#l + 1] = e end
    end
    return l
end

-------------------------------------------------------------------------------
-- Avaliação
-------------------------------------------------------------------------------

-- contexto: {reino, pop, rec, moradia, arvores (no último mês), regioes, dias_comercio, fome, dia,
--            guerra = {dias_atacado, dias_vitoria, dias_paz}, efeitos = {...}}
-- devolve {necessidades = {nome = 0..100}, felicidade, moral (0..100), produtividade, natalidade,
--          regras = {{id, ativa, valor}}, disputa (multiplicador da chance de disputa interna), estresse}
function avaliar(ctx)
    ctx = ctx or {}
    local reino = ctx.reino
    local P = povo(reino)
    local pop = ctx.pop or {}
    local total = math.max(0, n(pop.total))
    local rec = ctx.rec or {}
    local c = {
        reino = reino, pop = {total = total, criancas = n(pop.criancas), soldados = n(pop.soldados),
                              nobres = n(pop.nobres), artesaos = n(pop.artesaos)},
        rec = rec, moradia = ctx.moradia, arvores = ctx.arvores, regioes = ctx.regioes,
        dias_comercio = ctx.dias_comercio, fome = ctx.fome, guerra = ctx.guerra or {},
        efeitos_soma = somar_efeitos(ctx.efeitos, ctx.dia), nao_come = P.nao_come,
        limite = limite_regioes(reino, ctx.limite_extra),
    }
    c.dias_comida = total > 0 and n(rec.alimentos) / (total * CONSUMO.comida) or DIAS_PLENOS
    c.dias_bebida = total > 0 and n(rec.bebida) / (total * CONSUMO.bebida) or DIAS_PLENOS
    local s = satisfacao(c, reino)
    local soma, pesos = 0, 0
    local necessidades = {}
    for _, k in ipairs(NECESSIDADES) do
        necessidades[k] = math.floor(s[k] * 100 + 0.5)
        local p = P.pesos[k] or 0
        soma, pesos = soma + p * s[k], pesos + p
    end
    c.necessidades = necessidades
    local felicidade = 20 + 60 * (pesos > 0 and soma / pesos or 1)
    local moral_extra, prod_extra, disputa, estresse = 0, 0, 1, 0
    local regras = {}
    local ids = {}
    for _, id in ipairs(P.regras) do ids[#ids + 1] = id end
    for _, id in ipairs(REGRAS_COMUNS) do ids[#ids + 1] = id end
    for _, id in ipairs(ids) do
        local r = REGRAS[id](c)
        felicidade = felicidade + n(r.felicidade)
        moral_extra = moral_extra + n(r.moral)
        prod_extra = prod_extra + n(r.produtividade)
        if r.disputa then disputa = disputa * r.disputa end
        estresse = estresse + n(r.estresse)
        regras[#regras + 1] = {id = id, ativa = r.ativa and true or false, valor = r.valor, limite = r.limite}
    end
    local ef = c.efeitos_soma
    felicidade = lim(felicidade + ef.felicidade, 0, 100)
    local moral = lim(0.6 * felicidade + 20 + moral_extra + ef.moral, 0, 100)
    local pp = P.produtividade or PRODUTIVIDADE
    local produtividade = lim(pp.base + pp.humor * felicidade / 100 + prod_extra + ef.produtividade, 0.5, 1.25)
    if moral < 40 then disputa = disputa * 2 end
    return {necessidades = necessidades, felicidade = math.floor(felicidade + 0.5), moral = math.floor(moral + 0.5),
            produtividade = math.floor(produtividade * 100 + 0.5) / 100, natalidade = natalidade(reino),
            regras = regras, disputa = disputa, estresse = estresse}
end

-- estresse diário para os cidadãos no DF (positivo = piora o humor). Infeliz sofre, feliz alivia; regras como
-- "sem bebida" (anões) e "paz longa" (orcs) somam o seu próprio estresse.
function estresse_diario(bem)
    if not bem then return 0 end
    local f = n(bem.felicidade)
    local d = 0
    if f < 35 then d = (35 - f) * 150 elseif f > 70 then d = -(f - 70) * 100 end
    return math.floor(d + n(bem.estresse))
end

-- fator da moral na força dos soldados (moral 50 = neutro): 0,8 .. 1,2
function fator_moral(moral)
    if moral == nil then return 1 end
    return 0.8 + 0.4 * lim(n(moral), 0, 100) / 100
end

-- versão compacta para viajar na rede / exibir
function publico(bem)
    if not bem then return nil end
    return {necessidades = bem.necessidades, felicidade = bem.felicidade, moral = bem.moral,
            produtividade = bem.produtividade, regras = bem.regras}
end
