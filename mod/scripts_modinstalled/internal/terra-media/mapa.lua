--@ module = true
-- Mapa estratégico da Terra-média (Terceira Era). PURO: só dados e cálculos.
-- Coordenadas num quadro de referência 0..100 (x: oeste->leste, y: norte->sul),
-- preservando a posição relativa das regiões. Não depende do mapa interno do DF.

-- custo de marcha por terreno (multiplica o tempo)
CUSTO_TERRENO = {
    planicie = 1.0, colinas = 1.3, floresta = 1.5, montanha = 2.0, pantano = 1.8, deserto = 1.4,
    cinzas = 1.6,
}
DIAS_POR_UNIDADE = 0.35   -- 1 unidade do quadro de referência ~ 0,35 dia de marcha em planície

NOMES_TERRENO = {
    planicie = 'Planície', colinas = 'Colinas', floresta = 'Floresta', montanha = 'Montanha',
    pantano = 'Pântano', deserto = 'Deserto', cinzas = 'Terra de cinzas',
}

REGIOES = {
    {id = 'condado', nome = 'Condado', x = 14, y = 34, terreno = 'planicie'},
    {id = 'bri', nome = 'Bri', x = 24, y = 35, terreno = 'planicie'},
    {id = 'valfenda', nome = 'Valfenda', x = 37, y = 33, terreno = 'colinas'},
    {id = 'montanhas_sombrias', nome = 'Montanhas Sombrias', x = 44, y = 38, terreno = 'montanha'},
    {id = 'moria', nome = 'Moria', x = 43, y = 49, terreno = 'montanha'},
    {id = 'isengard', nome = 'Isengard', x = 40, y = 61, terreno = 'colinas'},
    {id = 'lothlorien', nome = 'Lothlórien', x = 50, y = 51, terreno = 'floresta'},
    {id = 'fangorn', nome = 'Fangorn', x = 46, y = 59, terreno = 'floresta'},
    {id = 'rohan', nome = 'Rohan', x = 48, y = 67, terreno = 'planicie'},
    {id = 'vales_anduin', nome = 'Vales do Anduin', x = 54, y = 40, terreno = 'planicie'},
    {id = 'floresta_trevas', nome = 'Floresta das Trevas', x = 62, y = 34, terreno = 'floresta'},
    {id = 'dol_guldur', nome = 'Dol Guldur', x = 58, y = 47, terreno = 'floresta'},
    {id = 'valle', nome = 'Valle', x = 69, y = 27, terreno = 'planicie'},
    {id = 'erebor', nome = 'Erebor', x = 72, y = 23, terreno = 'montanha'},
    {id = 'colinas_ferro', nome = 'Colinas de Ferro', x = 84, y = 23, terreno = 'montanha'},
    {id = 'emyn_muil', nome = 'Emyn Muil', x = 60, y = 61, terreno = 'colinas'},
    {id = 'pantanos_mortos', nome = 'Pântanos Mortos', x = 65, y = 64, terreno = 'pantano'},
    {id = 'minas_tirith', nome = 'Minas Tirith', x = 57, y = 78, terreno = 'planicie'},
    {id = 'osgiliath', nome = 'Osgiliath', x = 61, y = 77, terreno = 'planicie'},
    {id = 'ithilien', nome = 'Ithilien', x = 64, y = 73, terreno = 'floresta'},
    {id = 'dol_amroth', nome = 'Dol Amroth', x = 45, y = 85, terreno = 'planicie'},
    {id = 'minas_morgul', nome = 'Minas Morgul', x = 67, y = 78, terreno = 'montanha'},
    {id = 'morannon', nome = 'Morannon', x = 70, y = 66, terreno = 'montanha'},
    {id = 'gorgoroth', nome = 'Gorgoroth', x = 77, y = 75, terreno = 'cinzas'},
    {id = 'harad', nome = 'Harad', x = 70, y = 94, terreno = 'deserto'},
    {id = 'rhun', nome = 'Rhûn', x = 90, y = 50, terreno = 'planicie'},
}

-- fronteiras (pares de regiões vizinhas)
FRONTEIRAS = {
    {'condado', 'bri'}, {'bri', 'valfenda'}, {'valfenda', 'montanhas_sombrias'},
    {'montanhas_sombrias', 'vales_anduin'}, {'montanhas_sombrias', 'moria'}, {'valfenda', 'moria'},
    {'moria', 'lothlorien'}, {'moria', 'isengard'}, {'isengard', 'fangorn'}, {'isengard', 'rohan'},
    {'lothlorien', 'fangorn'}, {'lothlorien', 'vales_anduin'}, {'lothlorien', 'dol_guldur'},
    {'fangorn', 'rohan'}, {'rohan', 'emyn_muil'}, {'rohan', 'minas_tirith'}, {'rohan', 'dol_amroth'},
    {'vales_anduin', 'floresta_trevas'}, {'vales_anduin', 'dol_guldur'}, {'floresta_trevas', 'dol_guldur'},
    {'floresta_trevas', 'valle'}, {'valle', 'erebor'}, {'erebor', 'colinas_ferro'}, {'valle', 'colinas_ferro'},
    {'floresta_trevas', 'rhun'}, {'colinas_ferro', 'rhun'}, {'dol_guldur', 'emyn_muil'},
    {'emyn_muil', 'pantanos_mortos'}, {'pantanos_mortos', 'morannon'}, {'pantanos_mortos', 'ithilien'},
    {'rhun', 'morannon'}, {'minas_tirith', 'osgiliath'}, {'minas_tirith', 'dol_amroth'},
    {'osgiliath', 'ithilien'}, {'ithilien', 'minas_morgul'}, {'ithilien', 'morannon'},
    {'minas_morgul', 'gorgoroth'}, {'morannon', 'gorgoroth'}, {'gorgoroth', 'harad'},
    {'minas_tirith', 'harad'}, {'rhun', 'gorgoroth'},
}

-- territórios iniciais de cada reino (a capital é a primeira)
TERRITORIOS_INICIAIS = {
    erebor = {'erebor', 'valle'},
    gondor = {'minas_tirith', 'osgiliath', 'ithilien', 'dol_amroth'},
    lothlorien = {'lothlorien'},
    mordor = {'gorgoroth', 'morannon', 'minas_morgul'},
}

-- índices auxiliares ----------------------------------------------------------
POR_ID = {}
for _, r in ipairs(REGIOES) do POR_ID[r.id] = r end
VIZINHOS = {}
for _, r in ipairs(REGIOES) do VIZINHOS[r.id] = {} end
for _, f in ipairs(FRONTEIRAS) do
    table.insert(VIZINHOS[f[1]], f[2])
    table.insert(VIZINHOS[f[2]], f[1])
end

function regiao(id) return POR_ID[id] end

function capital(reino_id)
    local t = TERRITORIOS_INICIAIS[reino_id]
    return t and t[1] or nil
end

-- dias de marcha entre duas regiões vizinhas
function custo_aresta(a, b)
    local ra, rb = POR_ID[a], POR_ID[b]
    local dist = math.sqrt((ra.x - rb.x) ^ 2 + (ra.y - rb.y) ^ 2)
    local mult = (CUSTO_TERRENO[ra.terreno] + CUSTO_TERRENO[rb.terreno]) / 2
    return dist * DIAS_POR_UNIDADE * mult
end

-- menor tempo de marcha (dias) e caminho, por Dijkstra.
-- proibidas (opcional): {regiao_id = true} que a rota não pode atravessar (origem e destino sempre valem)
function rota(origem, destino, proibidas)
    if not POR_ID[origem] or not POR_ID[destino] then return nil end
    proibidas = proibidas or {}
    local dist, anterior, visitado = {[origem] = 0}, {}, {}
    while true do
        local atual, melhor
        for id, d in pairs(dist) do
            if not visitado[id] and (not melhor or d < melhor) then atual, melhor = id, d end
        end
        if not atual then return nil end
        if atual == destino then break end
        visitado[atual] = true
        for _, v in ipairs(VIZINHOS[atual]) do
            if proibidas[v] and v ~= destino then goto continue end
            local nd = melhor + custo_aresta(atual, v)
            if not dist[v] or nd < dist[v] then dist[v], anterior[v] = nd, atual end
            ::continue::
        end
    end
    local caminho = {destino}
    while caminho[1] ~= origem do table.insert(caminho, 1, anterior[caminho[1]]) end
    return math.floor(dist[destino] * 10 + 0.5) / 10, caminho
end

function dias_marcha(origem, destino)
    return (rota(origem, destino))
end

-- tempo de marcha entre as capitais de dois reinos
function dias_entre_reinos(reino_a, reino_b)
    local ca, cb = capital(reino_a), capital(reino_b)
    if not ca or not cb then return nil end
    return dias_marcha(ca, cb)
end

-- janela de sincronia para um par em guerra: o tempo de marcha (arredondado para baixo, mínimo 1 dia),
-- limitado à janela de paz
function janela_guerra(reino_a, reino_b, janela_paz)
    local d = dias_entre_reinos(reino_a, reino_b)
    if not d then return janela_paz end
    return math.max(1, math.min(janela_paz, math.floor(d)))
end

-- territórios: {regiao_id = reino_id}
function territorios_iniciais()
    local t = {}
    for reino, lista in pairs(TERRITORIOS_INICIAIS) do
        for _, id in ipairs(lista) do t[id] = reino end
    end
    return t
end

-- regiões de um reino que fazem fronteira com regiões de outro dono (ou neutras)
function fronteira_do_reino(territorios, reino)
    local lista = {}
    for id, dono in pairs(territorios) do
        if dono == reino then
            for _, v in ipairs(VIZINHOS[id]) do
                if territorios[v] ~= reino then lista[#lista + 1] = {de = id, para = v, dono = territorios[v]} end
            end
        end
    end
    return lista
end
