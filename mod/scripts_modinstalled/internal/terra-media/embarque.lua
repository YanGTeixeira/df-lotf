--@ module = true
-- Sugestão de locais de embarque de cada reino num mundo do DF. PURO.
-- O mundo não tem a geografia da Terra-média; escolhemos, para cada reino, o quadrado de região cujo
-- terreno mais combina com ele, perto da posição relativa da capital no mapa estratégico.

local mapa = reqscript('internal/terra-media/mapa')

-- tipos de região do DF (df.world_region_type) que não servem para embarque. Montanha pura também não: o DF
-- recusa "embarcar inteiramente em água ou montanhas" (P-03). Erebor fica na borda das montanhas.
PROIBIDOS = {Ocean = true, Lake = true, Glacier = true, Mountains = true}

-- afinidade de terreno (0..~100) de cada reino com uma célula
AFINIDADE = {
    erebor = function(c)
        return (c.montanhas_vizinhas or 0) * 12 + (c.tipo == 'Hills' and 25 or 0) + c.elevacao * 0.4
    end,
    gondor = function(c)
        local temperado = 40 - math.min(40, math.abs(c.temperatura - 60))
        return ((c.tipo == 'Grassland' or c.tipo == 'Hills') and 40 or 0) + temperado + (100 - c.maldade) * 0.2
    end,
    lothlorien = function(c)
        return (c.tipo == 'Forest' and 50 or 0) + c.vegetacao * 0.3 + (100 - c.maldade) * 0.3
    end,
    mordor = function(c)
        return c.maldade * 0.5 + c.vulcanismo * 0.3 + (100 - c.vegetacao) * 0.2
            + ((c.tipo == 'Desert' or c.tipo == 'Mountains') and 15 or 0)
    end,
}

PESO_DISTANCIA = 0.8   -- pontos perdidos por unidade de distância (no quadro 0..100) até o alvo

local function alvo(reino)
    local r = mapa.regiao(mapa.capital(reino))
    return r.x, r.y
end

-- mundo = {largura, altura, celulas = {{x,y,elevacao,chuva,vegetacao,temperatura,maldade,vulcanismo,selvageria,tipo}}}
-- retorna {reino = {x, y, tipo, nota}} com células distintas
-- conta, para cada célula, quantas das 8 vizinhas são montanha
local function marcar_vizinhas(mundo)
    local tipo = {}
    for _, c in ipairs(mundo.celulas) do tipo[c.x .. ',' .. c.y] = c.tipo end
    for _, c in ipairs(mundo.celulas) do
        local n = 0
        for dx = -1, 1 do for dy = -1, 1 do
            if (dx ~= 0 or dy ~= 0) and tipo[(c.x + dx) .. ',' .. (c.y + dy)] == 'Mountains' then n = n + 1 end
        end end
        c.montanhas_vizinhas = n
    end
end

CANDIDATOS = 12        -- melhores quadrados de cada reino considerados na escolha conjunta
SEPARACAO_MINIMA = 20  -- distância mínima entre dois reinos, no quadro 0..100 do mapa estratégico

local function candidatos(mundo, reino, usados)
    local ax, ay = alvo(reino)
    local lx, ly = math.max(1, mundo.largura - 1), math.max(1, mundo.altura - 1)
    local lista = {}
    for _, c in ipairs(mundo.celulas) do
        local chave = c.x .. ',' .. c.y
        -- a borda do mundo costuma dar só meio quadrado jogável
        local borda = c.x == 0 or c.y == 0 or c.x == mundo.largura - 1 or c.y == mundo.altura - 1
        if not PROIBIDOS[c.tipo] and not usados[chave] and not borda then
            local dx, dy = c.x / lx * 100 - ax, c.y / ly * 100 - ay
            lista[#lista + 1] = {c = c, nota = AFINIDADE[reino](c) - PESO_DISTANCIA * math.sqrt(dx * dx + dy * dy),
                                 px = c.x / lx * 100, py = c.y / ly * 100}
        end
    end
    table.sort(lista, function(a, b) return a.nota > b.nota end)
    return lista
end

local function resultado(cand)
    return {x = cand.c.x, y = cand.c.y, tipo = cand.c.tipo, nota = math.floor(cand.nota + 0.5)}
end

-- escolha gulosa (reserva): cada reino, na ordem, pega o melhor quadrado ainda livre
local function gulosa(mundo, ordem, usados)
    local res = {}
    for _, reino in ipairs(ordem) do
        local melhor = candidatos(mundo, reino, usados)[1]
        if melhor then
            usados[melhor.c.x .. ',' .. melhor.c.y] = true
            res[reino] = resultado(melhor)
        end
    end
    return res
end

-- mundo = {largura, altura, celulas = {{x,y,elevacao,chuva,vegetacao,temperatura,maldade,vulcanismo,selvageria,tipo}},
--          ocupados = {'x,y', ...}}
-- Escolha CONJUNTA dos assentamentos: entre os melhores candidatos de cada reino, a combinação de maior nota
-- total em que os reinos ficam a pelo menos SEPARACAO_MINIMA uns dos outros (e em quadrados distintos).
-- retorna {reino = {x, y, tipo, nota}}
function sugerir(mundo, ordem)
    marcar_vizinhas(mundo)
    local usados = {}
    for _, chave in ipairs(mundo.ocupados or {}) do usados[chave] = true end
    local listas = {}
    for i, reino in ipairs(ordem) do
        local l = candidatos(mundo, reino, usados)
        while #l > CANDIDATOS do table.remove(l) end
        listas[i] = l
    end
    local melhor, nota_melhor = nil, nil
    local escolha = {}
    local function longe(cand, n)
        for j = 1, n do
            local o = escolha[j]
            if o.c == cand.c then return false end
            if (o.px - cand.px) ^ 2 + (o.py - cand.py) ^ 2 < SEPARACAO_MINIMA ^ 2 then return false end
        end
        return true
    end
    local function buscar(i, soma)
        if i > #ordem then
            if not nota_melhor or soma > nota_melhor then
                nota_melhor = soma
                melhor = {}
                for j = 1, #ordem do melhor[j] = escolha[j] end
            end
            return
        end
        for _, cand in ipairs(listas[i]) do
            if longe(cand, i - 1) then
                escolha[i] = cand
                buscar(i + 1, soma + cand.nota)
            end
        end
        escolha[i] = nil
    end
    buscar(1, 0)
    if not melhor then return gulosa(mundo, ordem, usados) end
    local res = {}
    for i, reino in ipairs(ordem) do res[reino] = resultado(melhor[i]) end
    return res
end

-- nome do tipo de região do DF no idioma atual (chaves tipo_regiao.<Tipo>); desconhecido = o próprio token
NOMES_TIPO = setmetatable({}, {__index = function(_, k)
    local idioma = reqscript('internal/terra-media/idioma')
    if idioma.bruto('tipo_regiao.' .. tostring(k), idioma.PADRAO) then return idioma.L('tipo_regiao.' .. k) end
    return k
end})

-- Ligação mapa estratégico <-> mundo do DF (MUN-06) -------------------------------------------
-- O quadro do mapa estratégico (0..100) é esticado sobre o mundo do DF: cada região estratégica corresponde a
-- um quadrado de região do DF, e cada quadrado do DF à região estratégica mais próxima.

function quadrado_da_regiao(id, largura, altura)
    local r = mapa.regiao(id)
    if not r then return nil end
    local lx, ly = math.max(1, largura - 1), math.max(1, altura - 1)
    return math.floor(r.x / 100 * lx + 0.5), math.floor(r.y / 100 * ly + 0.5)
end

function regiao_do_quadrado(x, y, largura, altura)
    local lx, ly = math.max(1, largura - 1), math.max(1, altura - 1)
    local px, py = x / lx * 100, y / ly * 100
    local melhor, d_melhor
    for _, r in ipairs(mapa.REGIOES) do
        local d = (r.x - px) ^ 2 + (r.y - py) ^ 2
        if not d_melhor or d < d_melhor then melhor, d_melhor = r.id, d end
    end
    return melhor
end
