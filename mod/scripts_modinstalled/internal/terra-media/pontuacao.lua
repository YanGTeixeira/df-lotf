--@ module = true
-- Pontuação e classificação (VIT-03 parcial, VIT-06 básica). PURO.
-- Cada categoria é normalizada pelo maior valor entre os reinos (0–100) e somada com os pesos das regras;
-- o total fica em 0–100. Empate = mesma posição (1, 1, 3).

local regras = reqscript('internal/terra-media/regras')

-- valores brutos de um reino a partir do resumo (formato censo.resumir / simulacao.resumo)
-- dados = {resumo, territorios = n}
function brutos(dados)
    local r = dados.resumo or {}
    local pop = (r.populacao or {}).total or 0
    local ind = r.indices or {}
    return {
        populacao = pop,
        riqueza = tonumber(r.riqueza) or 0,
        territorio = dados.territorios or 0,
        militar = tonumber(ind.militar) or 0,
        economia = tonumber(ind.economia) or 0,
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
