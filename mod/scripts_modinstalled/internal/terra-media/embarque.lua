--@ module = true
-- Sugestão de locais de embarque de cada reino num mundo do DF. PURO.
-- O mundo não tem a geografia da Terra-média; escolhemos, para cada reino, o quadrado de região cujo
-- terreno mais combina com ele, perto da posição relativa da capital no mapa estratégico.

local mapa = reqscript('internal/terra-media/mapa')

-- tipos de região do DF (df.world_region_type) que não servem para embarque
local PROIBIDOS = {Ocean = true, Lake = true, Glacier = true}

-- afinidade de terreno (0..~100) de cada reino com uma célula
AFINIDADE = {
    erebor = function(c)
        return (c.tipo == 'Mountains' and 60 or c.tipo == 'Hills' and 30 or 0) + c.elevacao * 0.4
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
function sugerir(mundo, ordem)
    local usados, res = {}, {}
    local lx, ly = math.max(1, mundo.largura - 1), math.max(1, mundo.altura - 1)
    for _, reino in ipairs(ordem) do
        local ax, ay = alvo(reino)
        local melhor, nota_melhor
        for _, c in ipairs(mundo.celulas) do
            local chave = c.x .. ',' .. c.y
            if not PROIBIDOS[c.tipo] and not usados[chave] then
                local dx, dy = c.x / lx * 100 - ax, c.y / ly * 100 - ay
                local nota = AFINIDADE[reino](c) - PESO_DISTANCIA * math.sqrt(dx * dx + dy * dy)
                if not nota_melhor or nota > nota_melhor then melhor, nota_melhor = c, nota end
            end
        end
        if melhor then
            usados[melhor.x .. ',' .. melhor.y] = true
            res[reino] = {x = melhor.x, y = melhor.y, tipo = melhor.tipo, nota = math.floor(nota_melhor + 0.5)}
        end
    end
    return res
end

-- nome do tipo de região do DF no idioma atual (chaves tipo_regiao.<Tipo>); desconhecido = o próprio token
NOMES_TIPO = setmetatable({}, {__index = function(_, k)
    local idioma = reqscript('internal/terra-media/idioma')
    if idioma.bruto('tipo_regiao.' .. tostring(k), idioma.PADRAO) then return idioma.L('tipo_regiao.' .. k) end
    return k
end})
