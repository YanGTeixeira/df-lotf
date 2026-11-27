--@ module = true
-- Regras da partida (VIT-01, MP-01). PURO: só dados e validação.
-- Definidas ao criar a partida (offline ou rede local) e visíveis no lobby; o host pode alterá-las enquanto a
-- partida não começa. Tudo o que vem de fora (rede, save) passa por normalizar().

TICKS_POR_ANO = 403200

MODOS = {'offline', 'lan'}                       -- 'online' (internet) chega na v0.16
DURACOES = {1, 2, 3, 5, 7, 10}                   -- anos
DIFICULDADES = {'facil', 'normal', 'dificil'}
AGRESSIVIDADES = {'pacifica', 'normal', 'agressiva'}
EVENTOS = {'nenhum', 'raros', 'normais', 'frequentes'}   -- eventos aleatórios (PRO-06, v0.10)
CATEGORIAS = {'populacao', 'riqueza', 'territorio', 'militar', 'economia'}   -- pontuação (VIT-03 parcial)
PESOS_PADRAO = {populacao = 20, riqueza = 25, territorio = 20, militar = 15, economia = 20}
REINOS_PADRAO = {'erebor', 'gondor', 'lothlorien', 'mordor'}
MAX_JOGADORES = 4

-- Dificuldade NÃO dá recursos (05-ia): muda o aproveitamento da produção (até o limite do humano médio),
-- a exigência nas trocas e o ritmo de reavaliação.
DIFICULDADE = {
    facil   = {eficiencia = 0.80, margem_troca = 0.90, dias_reavaliar = 45},
    normal  = {eficiencia = 0.95, margem_troca = 1.00, dias_reavaliar = 28},
    dificil = {eficiencia = 1.00, margem_troca = 1.10, dias_reavaliar = 14},
}
-- Agressividade: recrutamento, disposição para fazer as pazes e vantagem exigida para atacar (força própria /
-- defesa estimada).
AGRESSIVIDADE = {
    pacifica  = {soldados = 0.05, paz = 0.9, ataque = 2.5},
    normal    = {soldados = 0.10, paz = 0.6, ataque = 1.6},
    agressiva = {soldados = 0.18, paz = 0.3, ataque = 1.2},
}

local function contem(lista, v)
    for _, x in ipairs(lista) do if x == v then return true end end
    return false
end

function padrao(modo)
    modo = contem(MODOS, modo) and modo or 'offline'
    local pesos = {}
    for k, v in pairs(PESOS_PADRAO) do pesos[k] = v end
    local reinos = {}
    for i, r in ipairs(REINOS_PADRAO) do reinos[i] = r end
    return {
        modo = modo,
        anos = 5,
        dificuldade = 'normal',
        agressividade = 'normal',
        reinos = reinos,                                   -- reinos que participam (os livres viram IA)
        max_jogadores = modo == 'offline' and 1 or MAX_JOGADORES,
        condicoes = {tempo = true, conquista = true},      -- fim por tempo; conquista total (VIT-02, v0.9)
        eventos = 'normais',                               -- frequência dos eventos aleatórios (v0.10)
        historicos = true,                                 -- eventos históricos da Terceira Era (PRO-08)
        pesos = pesos,
    }
end

-- copia validando cada campo; o que estiver errado volta ao padrão. reinos_validos: ids conhecidos
function normalizar(r, reinos_validos)
    reinos_validos = reinos_validos or REINOS_PADRAO
    r = type(r) == 'table' and r or {}
    local n = padrao(r.modo)
    if contem(DURACOES, tonumber(r.anos)) then n.anos = tonumber(r.anos) end
    if contem(DIFICULDADES, r.dificuldade) then n.dificuldade = r.dificuldade end
    if contem(AGRESSIVIDADES, r.agressividade) then n.agressividade = r.agressividade end
    if contem(EVENTOS, r.eventos) then n.eventos = r.eventos end
    if type(r.historicos) == 'boolean' then n.historicos = r.historicos end
    if type(r.reinos) == 'table' then
        local lista, visto = {}, {}
        for _, id in ipairs(reinos_validos) do      -- mantém a ordem oficial
            for _, x in ipairs(r.reinos) do
                if x == id and not visto[id] then lista[#lista + 1] = id visto[id] = true end
            end
        end
        if #lista >= 2 then n.reinos = lista end   -- partida precisa de pelo menos 2 reinos
    end
    if type(r.condicoes) == 'table' then
        for _, c in ipairs({'tempo', 'conquista'}) do
            if type(r.condicoes[c]) == 'boolean' then n.condicoes[c] = r.condicoes[c] end
        end
        if not (n.condicoes.tempo or n.condicoes.conquista) then n.condicoes.tempo = true end   -- a partida precisa acabar
    end
    local maxj = tonumber(r.max_jogadores)
    if n.modo ~= 'offline' and maxj then n.max_jogadores = math.max(2, math.min(MAX_JOGADORES, math.floor(maxj))) end
    n.max_jogadores = math.min(n.max_jogadores, #n.reinos)
    if type(r.pesos) == 'table' then
        local soma = 0
        for _, c in ipairs(CATEGORIAS) do
            local v = tonumber(r.pesos[c])
            if v and v >= 0 and v <= 100 then n.pesos[c] = math.floor(v) end
            soma = soma + n.pesos[c]
        end
        if soma <= 0 then n.pesos = padrao().pesos end
    end
    return n
end

-- mínimo de humanos conectados para iniciar e para o tempo correr
function min_jogadores(r)
    return (r and r.modo == 'offline') and 1 or 2
end

-- regra de ausência ("só 1 conectado = pausa") vale só em partidas em rede (MP-03)
function pausa_por_ausencia(r)
    return not (r and r.modo == 'offline')
end

function duracao_ticks(r)
    return (r and r.anos or 5) * TICKS_POR_ANO
end

function participa(r, reino)
    return contem((r and r.reinos) or REINOS_PADRAO, reino)
end

function parametros_ia(r)
    r = r or padrao()
    return DIFICULDADE[r.dificuldade] or DIFICULDADE.normal, AGRESSIVIDADE[r.agressividade] or AGRESSIVIDADE.normal
end

-- próximo valor de uma lista (para botões que alternam)
function proximo(lista, atual)
    for i, v in ipairs(lista) do
        if v == atual then return lista[i % #lista + 1] end
    end
    return lista[1]
end

-- linhas para exibir no lobby: lista de mensagens {k, p} (cada cliente lê no próprio idioma)
function descricao(r)
    r = normalizar(r)
    return {
        r.modo == 'offline' and {k = 'regras.linha_offline', p = {n = #r.reinos - 1}}
            or {k = 'regras.linha_modo', p = {n = r.max_jogadores, reinos = #r.reinos}},
        {k = 'regras.linha_duracao', p = {n = r.anos}},
        {k = 'regras.linha_ia', p = {dificuldade = '@regras.dificuldade.' .. r.dificuldade,
                                     agressividade = '@regras.agressividade.' .. r.agressividade}},
        {k = 'regras.linha_eventos', p = {eventos = '@regras.eventos.' .. r.eventos,
                                          historicos = r.historicos and '@regras.historicos_sim' or '@regras.historicos_nao'}},
    }
end
