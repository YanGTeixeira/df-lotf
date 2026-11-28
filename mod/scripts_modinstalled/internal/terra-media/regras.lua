--@ module = true
-- Regras da partida (VIT-01, MP-01). PURO: só dados e validação.
-- Definidas ao criar a partida (offline ou rede local) e visíveis no lobby; o host pode alterá-las enquanto a
-- partida não começa. Tudo o que vem de fora (rede, save) passa por normalizar().

TICKS_POR_ANO = 403200

MODOS = {'offline', 'lan', 'internet'}           -- internet: v0.16 (convite, validação estrita no servidor)
DURACOES = {1, 2, 3, 5, 7, 10}                   -- anos
DIFICULDADES = {'facil', 'normal', 'dificil'}
AGRESSIVIDADES = {'pacifica', 'normal', 'agressiva'}
EVENTOS = {'nenhum', 'raros', 'normais', 'frequentes'}   -- eventos aleatórios (PRO-06, v0.10)
-- pontuação (VIT-03): as 10 categorias da especificação
CATEGORIAS = {'populacao', 'riqueza', 'territorio', 'militar', 'economia', 'tecnologia', 'estruturas', 'conquistas',
              'artefatos', 'estabilidade'}
-- perfis de pesos (VIT-04): o padrão é equilibrado — nenhuma estratégia sozinha garante a vitória (soma 100)
PERFIS = {'equilibrado', 'conquista', 'prosperidade', 'saber'}
PESOS_PERFIL = {
    equilibrado = {populacao = 12, riqueza = 12, territorio = 12, militar = 10, economia = 12, tecnologia = 12,
                   estruturas = 8, conquistas = 8, artefatos = 6, estabilidade = 8},
    conquista = {populacao = 8, riqueza = 8, territorio = 20, militar = 20, economia = 8, tecnologia = 6,
                 estruturas = 4, conquistas = 18, artefatos = 4, estabilidade = 4},
    prosperidade = {populacao = 14, riqueza = 20, territorio = 8, militar = 4, economia = 20, tecnologia = 6,
                    estruturas = 12, conquistas = 2, artefatos = 4, estabilidade = 10},
    saber = {populacao = 8, riqueza = 8, territorio = 6, militar = 4, economia = 10, tecnologia = 25, estruturas = 15,
             conquistas = 2, artefatos = 10, estabilidade = 12},
}
PESOS_PADRAO = PESOS_PERFIL.equilibrado
-- condições de fim (VIT-02, VIT-05): tempo (pontuação geral), conquista total, dominação militar,
-- superioridade econômica, desenvolvimento tecnológico (legado do povo)
CONDICOES = {'tempo', 'conquista', 'dominacao', 'economica', 'tecnologica'}
REINOS_PADRAO = {'erebor', 'gondor', 'lothlorien', 'mordor'}
MAX_JOGADORES = 4

-- Dificuldade NÃO dá recursos (05-ia): muda o aproveitamento da produção (até o limite do humano médio),
-- a exigência nas trocas e o ritmo de reavaliação.
-- IA-08: inteligência (1..3: ruído na avaliação, quantos dias antes percebe um exército chegando, se reforça
-- aliados e recua), eficiência (aproveitamento), velocidade (dias entre reavaliações).
DIFICULDADE = {
    facil   = {eficiencia = 0.80, margem_troca = 0.90, dias_reavaliar = 45, inteligencia = 1, ruido = 0.35, antecipa = 3},
    normal  = {eficiencia = 0.95, margem_troca = 1.00, dias_reavaliar = 28, inteligencia = 2, ruido = 0.15, antecipa = 10},
    dificil = {eficiencia = 1.00, margem_troca = 1.10, dias_reavaliar = 14, inteligencia = 3, ruido = 0.0, antecipa = 20},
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
    local condicoes = {}
    for _, c in ipairs(CONDICOES) do condicoes[c] = true end
    local reinos = {}
    for i, r in ipairs(REINOS_PADRAO) do reinos[i] = r end
    return {
        modo = modo,
        anos = 5,
        dificuldade = 'normal',
        agressividade = 'normal',
        reinos = reinos,                                   -- reinos que participam (os livres viram IA)
        max_jogadores = modo == 'offline' and 1 or MAX_JOGADORES,
        condicoes = condicoes,                             -- VIT-02, VIT-05 (todas ligadas por padrão)
        eventos = 'normais',                               -- frequência dos eventos aleatórios (v0.10)
        historicos = true,                                 -- eventos históricos da Terceira Era (PRO-08)
        tecnologias = true,                                -- árvore de tecnologias (v0.11); desligada: nada bloqueado
        batalha_df = true,                                 -- v0.12: ataque à capital de humano vira batalha no DF dele
        perfil = 'equilibrado',                            -- perfil dos pesos (VIT-04); 'personalizado' = pesos próprios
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
    if type(r.tecnologias) == 'boolean' then n.tecnologias = r.tecnologias end
    if type(r.batalha_df) == 'boolean' then n.batalha_df = r.batalha_df end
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
        for _, c in ipairs(CONDICOES) do
            if type(r.condicoes[c]) == 'boolean' then n.condicoes[c] = r.condicoes[c] end
        end
        if not (n.condicoes.tempo or n.condicoes.conquista) then n.condicoes.tempo = true end   -- a partida precisa acabar
    end
    local maxj = tonumber(r.max_jogadores)
    if n.modo ~= 'offline' and maxj then n.max_jogadores = math.max(2, math.min(MAX_JOGADORES, math.floor(maxj))) end
    n.max_jogadores = math.min(n.max_jogadores, #n.reinos)
    if PESOS_PERFIL[r.perfil] then
        n.perfil = r.perfil
        for k, v in pairs(PESOS_PERFIL[r.perfil]) do n.pesos[k] = v end
    elseif r.perfil == 'personalizado' and type(r.pesos) == 'table' then
        n.perfil = 'personalizado'
        local soma = 0
        for _, c in ipairs(CATEGORIAS) do
            local v = tonumber(r.pesos[c])
            if v and v >= 0 and v <= 100 then n.pesos[c] = math.floor(v) end
            soma = soma + n.pesos[c]
        end
        if soma <= 0 then n.pesos, n.perfil = padrao().pesos, 'equilibrado' end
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
            or {k = r.modo == 'internet' and 'regras.linha_internet' or 'regras.linha_modo',
                p = {n = r.max_jogadores, reinos = #r.reinos}},
        {k = 'regras.linha_duracao', p = {n = r.anos}},
        {k = 'regras.linha_ia', p = {dificuldade = '@regras.dificuldade.' .. r.dificuldade,
                                     agressividade = '@regras.agressividade.' .. r.agressividade}},
        {k = 'regras.linha_eventos', p = {eventos = '@regras.eventos.' .. r.eventos,
                                          historicos = r.historicos and '@regras.historicos_sim' or '@regras.historicos_nao'}},
        {k = 'regras.linha_batalha', p = {batalha = r.batalha_df == false and '@regras.batalha_estrategica'
                                                                      or '@regras.batalha_no_df'}},
        {k = 'regras.linha_vitoria', p = {lista = lista_condicoes(r), perfil = '@regras.perfil.' .. r.perfil}},
    }
end

-- condições ligadas, como lista de chaves (o idioma junta: "tempo, conquista total")
function lista_condicoes(r)
    local l = {}
    for _, c in ipairs(CONDICOES) do
        if r.condicoes[c] then l[#l + 1] = '@regras.cond.' .. c end
    end
    return l
end

-- condição ligada? (regras antigas sem o campo: ligada)
function condicao(r, c)
    local cs = (r or {}).condicoes
    if type(cs) ~= 'table' or cs[c] == nil then return true end
    return cs[c] == true
end
