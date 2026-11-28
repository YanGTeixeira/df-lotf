--@ module = true
-- Validação no servidor da sala (MP-09, ECO-06; v0.16). PURO.
-- A sala não enxerga a fortaleza dos outros: tudo o que um cliente manda é declarado por ele. O que dá para
-- garantir no servidor (L-21):
--   * formato e limites de cada item (tipo, material, pilha, qualidade, valor, conteúdo; nada de artefato);
--   * coerência: ninguém manda mais do que declarou ter (estoque do mercado para mercadorias, censo para
--     pagamentos em categorias, população para soldados), e o que sai é descontado até a próxima declaração;
--   * força de cada soldado compatível com o equipamento declarado;
--   * ações que mudam a partida levam um número crescente por jogador: repetida = recusada (sem efeito);
--   * limite de mensagens por segundo por conexão.
-- O modo estrito (partida pela internet) exige tudo isso; na rede local e offline só o formato e o limite de
-- mensagens (na LAN os jogadores se conhecem — D-49).

MAX_PILHA = 1000
MAX_CONTEUDO = 60
MAX_VALOR_ITEM = 1000000
MAX_TEXTO = 160
-- limite de mensagens: balde de fichas por conexão
TAXA_CAPACIDADE = 240
TAXA_POR_SEGUNDO = 60
-- ações que mudam a partida (número crescente obrigatório no modo estrito)
ACOES_UNICAS = {propor = true, responder_proposta = true, cancelar_proposta = true, enviar_caravana = true,
                declarar_guerra = true, romper_tratado = true, cancelar_acordo = true, formar_exercito = true,
                pesquisar = true, especializar = true, ocupar = true, recuar_exercito = true, reconstruir = true,
                saque_entregue = true, acordo_falhou = true}

function estrito(S)
    return S and S.regras and S.regras.modo == 'internet' or false
end

local function texto_ok(s, max)
    return type(s) == 'string' and #s > 0 and #s <= (max or MAX_TEXTO) and not s:find('[%c]')
end

local function inteiro(v, min, max)
    v = tonumber(v)
    if not v or v ~= v then return nil end
    v = math.floor(v)
    if v < min or v > max then return nil end
    return v
end

-- um item serializado (df_adaptador.serializar) vindo da rede: devolve a cópia limpa ou nil, motivo
function limpar_item(s, dentro)
    if type(s) ~= 'table' then return nil, 'formato' end
    if not (texto_ok(s.tipo, 40) and s.tipo:match('^[A-Z_]+$')) then return nil, 'tipo' end
    if not texto_ok(s.material, 80) then return nil, 'material' end
    -- pagamento em categorias é conferido pela categoria; mercadoria precisa da chave (estoque declarado)
    if not texto_ok(s.chave) and not (s.chave == nil and s.cat_pagamento ~= nil) then return nil, 'chave' end
    if s.subtipo ~= nil and not texto_ok(s.subtipo, 60) then return nil, 'subtipo' end
    if s.artefato ~= nil then return nil, 'artefato' end      -- artefatos não saem por comércio (v0.13)
    local pilha = s.pilha == nil and 1 or inteiro(s.pilha, 1, MAX_PILHA)
    local qualidade = s.qualidade == nil and 0 or inteiro(s.qualidade, 0, 5)
    local valor = s.valor == nil and 0 or inteiro(s.valor, 0, MAX_VALOR_ITEM)
    if not pilha then return nil, 'pilha' end
    if not qualidade then return nil, 'qualidade' end
    if not valor then return nil, 'valor' end
    local c = {chave = s.chave, tipo = s.tipo, subtipo = s.subtipo, material = s.material, pilha = pilha,
               qualidade = qualidade, valor = valor}
    if type(s.nome) == 'string' then c.nome = s.nome:sub(1, 80):gsub('[%c]', '') end
    if s.cat_pagamento ~= nil then
        if not (texto_ok(s.cat_pagamento, 30) and s.cat_pagamento:match('^[%w_]+$')) then return nil, 'categoria' end
        c.cat_pagamento = s.cat_pagamento
    end
    if s.conteudo ~= nil then
        if dentro or type(s.conteudo) ~= 'table' or #s.conteudo > MAX_CONTEUDO then return nil, 'conteudo' end
        c.conteudo = {}
        for _, x in ipairs(s.conteudo) do
            local cx, err = limpar_item(x, true)
            if not cx then return nil, err end
            c.conteudo[#c.conteudo + 1] = cx
        end
    end
    return c
end

-- lista de itens: devolve a lista limpa ou nil, motivo. vazia_ok: lista vazia é aceita
function limpar_itens(itens, max, vazia_ok)
    if itens == nil and vazia_ok then return {} end
    if type(itens) ~= 'table' then return nil, 'formato' end
    if #itens == 0 and not vazia_ok then return nil, 'vazia' end
    if #itens > (max or 500) then return nil, 'muitos' end
    local l = {}
    for _, s in ipairs(itens) do
        local c, err = limpar_item(s)
        if not c then return nil, err end
        l[#l + 1] = c
    end
    return l
end

-------------------------------------------------------------------------------
-- Estoque declarado (mercadorias) e saldo do censo (categorias)
-------------------------------------------------------------------------------

-- grupos do mercado {{chave, quantidade, valor, pilhas}} -> estoque {[chave] = {q, valor, pilhas}}.
-- substituir: o resumo periódico troca tudo; a declaração antes de uma ação (estoque) só atualiza as chaves dela
function declarar_estoque(j, grupos, substituir)
    if substituir or type(j.estoque) ~= 'table' then j.estoque = {} end
    for _, g in ipairs(type(grupos) == 'table' and grupos or {}) do
        if type(g) == 'table' and texto_ok(g.chave) then
            local q = inteiro(g.quantidade, 0, 1000000) or 0
            local v = inteiro(g.valor, 0, 1000000000) or 0
            local p = inteiro(g.pilhas, 0, 100000000) or q * MAX_PILHA
            j.estoque[g.chave] = {q = q, valor = v, pilhas = math.max(q, p)}
        end
    end
end

-- confere itens contra o estoque declarado e desconta; retorna true ou nil, motivo (nada é descontado se falhar)
function conferir_estoque(j, itens)
    local est = j.estoque
    if type(est) ~= 'table' then return nil, 'sem_estoque' end
    local uso = {}
    for _, s in ipairs(itens) do
        local u = uso[s.chave] or {q = 0, valor = 0, pilhas = 0}
        u.q, u.valor, u.pilhas = u.q + 1, u.valor + (s.valor or 0), u.pilhas + (s.pilha or 1)
        uso[s.chave] = u
    end
    for chave, u in pairs(uso) do
        local e = est[chave]
        if not e then return nil, 'nao_declarado' end
        if u.q > e.q then return nil, 'quantidade' end
        if u.pilhas > e.pilhas then return nil, 'pilha' end
        if u.valor > e.valor + u.q then return nil, 'valor' end   -- +1 por item: arredondamento do DF
    end
    for chave, u in pairs(uso) do
        local e = est[chave]
        e.q, e.valor, e.pilhas = e.q - u.q, math.max(0, e.valor - u.valor), e.pilhas - u.pilhas
    end
    return true
end

-- censo recebido: o saldo das categorias recomeça dele
function declarar_saldo(j, recursos)
    j.saldo = {}
    for k, v in pairs(type(recursos) == 'table' and recursos or {}) do
        if type(k) == 'string' and type(v) == 'number' and v == v then j.saldo[k] = math.max(0, v) end
    end
end

-- pagamento em categorias (pesquisa, colonos, obras): soma das pilhas de cada categoria <= saldo do censo
function conferir_pagamento(j, itens)
    if type(j.saldo) ~= 'table' then return nil, 'sem_censo' end
    local uso = {}
    for _, s in ipairs(itens) do
        if not s.cat_pagamento then return nil, 'categoria' end
        uso[s.cat_pagamento] = (uso[s.cat_pagamento] or 0) + (s.pilha or 1)
    end
    for cat, q in pairs(uso) do
        if q > (j.saldo[cat] or 0) then return nil, 'saldo' end
    end
    for cat, q in pairs(uso) do j.saldo[cat] = j.saldo[cat] - q end
    return true
end

-------------------------------------------------------------------------------
-- Exército
-------------------------------------------------------------------------------

-- forca_max(kit) = maior força possível com esse equipamento (guerra.forca_soldado com treino e armadura máximos)
function conferir_tropas(tropas, censo, forca_max)
    if type(tropas) ~= 'table' or #tropas == 0 then return nil, 'sem_tropas' end
    local pop = censo and censo.populacao or {}
    local total = tonumber(pop.total)
    if not total then return nil, 'sem_censo' end
    -- pelo menos um adulto fica na fortaleza (L-14)
    if #tropas >= math.max(1, total - (tonumber(pop.criancas) or 0)) then return nil, 'tropas' end
    local vistos = {}
    for _, s in ipairs(tropas) do
        if type(s) ~= 'table' then return nil, 'formato' end
        local uid = tonumber(s.uid)
        if not uid or vistos[uid] then return nil, 'uid' end
        vistos[uid] = true
        local f = tonumber(s.forca)
        if not f or f <= 0 or f > forca_max(s.kit) + 0.05 then return nil, 'forca' end
    end
    return true
end

function conferir_suprimentos(sup, censo)
    if sup == nil then return true end
    if type(sup) ~= 'table' then return nil, 'formato' end
    local rec = censo and censo.recursos or {}
    for _, k in ipairs({'alimentos', 'bebida'}) do
        local v = tonumber(sup[k] or 0)
        if not v or v < 0 or v > (tonumber(rec[k]) or 0) + 1 then return nil, 'suprimentos' end
    end
    return true
end

-------------------------------------------------------------------------------
-- Ações repetidas e limite de mensagens
-------------------------------------------------------------------------------

-- n: número da ação (crescente por jogador). Retorna true (nova) | nil, 'repetida' | nil, 'sem_numero'
function registrar_acao(j, n, exigir)
    n = tonumber(n)
    if not n then
        if exigir then return nil, 'sem_numero' end
        return true
    end
    if n <= (j.ultima_acao or 0) then return nil, 'repetida' end
    j.ultima_acao = math.floor(n)
    return true
end

-- balde de fichas por conexão: retorna true se a mensagem pode ser processada
function dentro_da_taxa(controle, agora)
    local t = controle.taxa
    if not t then
        t = {fichas = TAXA_CAPACIDADE, quando = agora}
        controle.taxa = t
    end
    t.fichas = math.min(TAXA_CAPACIDADE, t.fichas + math.max(0, agora - t.quando) * TAXA_POR_SEGUNDO)
    t.quando = agora
    if t.fichas < 1 then
        t.recusadas = (t.recusadas or 0) + 1
        return false
    end
    t.fichas = t.fichas - 1
    return true
end
