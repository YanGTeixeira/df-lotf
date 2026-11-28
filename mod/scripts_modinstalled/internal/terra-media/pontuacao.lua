--@ module = true
-- Pontuação e classificação (VIT-03, VIT-04, VIT-06). PURO.
-- Cada categoria é normalizada pelo maior valor entre os reinos (0–100) e somada com os pesos das regras;
-- o total fica em 0–100. Empate = mesma posição (1, 1, 3).

local regras = reqscript('internal/terra-media/regras')

-- valores brutos de um reino a partir do resumo (formato censo.resumir / simulacao.resumo)
-- dados = {resumo, territorios = n, tecnologia = pontos, estruturas = n, conquistas = n, artefatos = n,
--          estabilidade = 0..100}
function brutos(dados)
    local r = dados.resumo or {}
    local pop = (r.populacao or {}).total or 0
    local ind = r.indices or {}
    local function n(x) return math.max(0, tonumber(x) or 0) end
    return {
        populacao = pop,
        riqueza = n(r.riqueza),
        territorio = dados.territorios or 0,
        militar = n(ind.militar),
        economia = n(ind.economia),
        tecnologia = n(dados.tecnologia),
        estruturas = n(dados.estruturas),
        conquistas = n(dados.conquistas),
        artefatos = n(dados.artefatos),
        estabilidade = n(dados.estabilidade),
    }
end

-- por_reino = {[reino] = {resumo, territorios}}; pesos = regras.pesos
-- retorna lista ordenada: {{reino, posicao, total, categorias = {cat = 0..100}, brutos = {...}}}
function calcular(por_reino, pesos)
    pesos = pesos or regras.PESOS_PADRAO
    local soma_pesos = 0
    for _, c in ipairs(regras.CATEGORIAS) do soma_pesos = soma_pesos + (pesos[c] or 0) end
    if soma_pesos <= 0 then soma_pesos = 1 end
    local linhas, maximo = {}, {}
    for reino, dados in pairs(por_reino or {}) do
        local b = brutos(dados)
        linhas[#linhas + 1] = {reino = reino, brutos = b}
        for _, c in ipairs(regras.CATEGORIAS) do maximo[c] = math.max(maximo[c] or 0, b[c] or 0) end
    end
    for _, l in ipairs(linhas) do
        l.categorias, l.total = {}, 0
        for _, c in ipairs(regras.CATEGORIAS) do
            local v = maximo[c] > 0 and (l.brutos[c] / maximo[c]) * 100 or 0
            l.categorias[c] = math.floor(v + 0.5)
            l.total = l.total + v * (pesos[c] or 0) / soma_pesos
        end
        l.total = math.floor(l.total * 10 + 0.5) / 10
    end
    table.sort(linhas, function(a, b)
        if a.total ~= b.total then return a.total > b.total end
        return a.reino < b.reino          -- ordem estável na tela; a posição continua empatada
    end)
    for i, l in ipairs(linhas) do
        if i > 1 and l.total == linhas[i - 1].total then l.posicao = linhas[i - 1].posicao
        else l.posicao = i end
    end
    return linhas
end

-- vencedores (todos os empatados em 1º)
function vencedores(ranking)
    local v = {}
    for _, l in ipairs(ranking or {}) do if l.posicao == 1 then v[#v + 1] = l.reino end end
    return v
end

-- Feitos (VIT-06): marcos de cada reino, guardados com o dia em que foram alcançados. e = estatísticas do reino
-- (partida.estat): tecnologias, legado, regioes_conquistadas, batalhas_v, batalhas_d, defesas_v, ocupadas,
-- estruturas, riqueza_max, pico_pop, artefatos, expedicoes
FEITOS = {
    {id = 'primeira_tecnologia', ok = function(e) return (e.tecnologias or 0) >= 1 end},
    {id = 'sabios', ok = function(e) return (e.tecnologias or 0) >= 8 end},
    {id = 'legado', ok = function(e) return e.legado ~= nil end},
    {id = 'conquistador', ok = function(e) return (e.regioes_conquistadas or 0) >= 3 end},
    {id = 'invicto', ok = function(e) return (e.batalhas_v or 0) >= 3 and (e.batalhas_d or 0) == 0 end},
    {id = 'muralha_viva', ok = function(e) return (e.defesas_v or 0) >= 3 end},
    {id = 'colonizador', ok = function(e) return (e.ocupadas or 0) >= 3 end},
    {id = 'construtor', ok = function(e) return (e.estruturas or 0) >= 6 end},
    {id = 'prospero', ok = function(e) return (e.riqueza_max or 0) >= 100000 end},
    {id = 'populoso', ok = function(e) return (e.pico_pop or 0) >= 80 end},
    {id = 'lendario', ok = function(e) return (e.artefatos or 0) >= 1 end},
    {id = 'explorador', ok = function(e) return (e.expedicoes or 0) >= 3 end},   -- v0.13
}

-- feitos alcançados agora (que ainda não estão em `ja`)
function feitos_novos(e, ja)
    local l = {}
    for _, f in ipairs(FEITOS) do
        if not (ja or {})[f.id] and f.ok(e or {}) then l[#l + 1] = f.id end
    end
    return l
end
