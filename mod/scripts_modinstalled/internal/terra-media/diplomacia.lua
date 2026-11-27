--@ module = true
-- Diplomacia, comércio e eventos com data entre reinos. PURO (sem rede e sem df.*); o estado vive na sala do host.
--
-- Relação entre dois reinos: paz (padrão) ou guerra; em paz podem ter tratados de aliança e de passagem.
-- Interações físicas (caravanas, devoluções) viram EVENTOS COM DATA: saem na data do remetente e chegam quando o
-- relógio do destino alcança partida + tempo de marcha; se o destino já passou dessa data, chegam "agora".
--
-- Item (serializado pelo adaptador do remetente):
--   {chave, tipo, subtipo, material, pilha, qualidade, nome (UTF-8), valor}

local mapa = reqscript('internal/terra-media/mapa')
local idioma = reqscript('internal/terra-media/idioma')

-- erros e notícias são MENSAGENS (chave + parâmetros, ver idioma.lua): cada jogador lê no próprio idioma
local M = idioma.M
local function R(id) return '@reino.' .. tostring(id) end

TICKS_POR_DIA = 1200
REPUTACAO_INICIAL = 50
REPUTACAO_MIN, REPUTACAO_MAX = 0, 100
MAX_ITENS = 500                -- por caravana
MAX_PEDIDO = 30                -- linhas no pedido de uma troca

-- efeito na reputação de quem age
REP = {
    guerra_aliado = -25, guerra_passagem = -10, guerra = -5,
    romper_alianca = -10, romper_passagem = -3,
    troca_concluida = 2, presente = 1, paz = 2,
    acordo_quebrado = -5, acordo_cumprido = 1,
    guerra_ultimato = 0,           -- guerra depois de um ultimato recusado: estava anunciada (DIP-05)
    recusar_chamado = -8,          -- aliado que não atende ao chamado à guerra (DIP-07)
    vassalo_rebelde = -10,         -- vassalo que para de pagar ou ataca o suserano (DIP-06)
}

-- decisões da IA (reinos sem jogador) por reputação de quem propõe
IA_MIN_REPUTACAO = {paz = 0, passagem = 40, alianca = 70}

TIPOS_PROPOSTA = {paz = true, alianca = true, passagem = true, troca = true, acordo = true,
                  ultimato = true, tributo = true, vassalagem = true, cessao = true, chamado = true}
-- tratados que também valem como paz: podem ser propostos em guerra e, aceitos, encerram a guerra (DIP-06)
TRATADOS_DE_PAZ = {paz = true, tributo = true, vassalagem = true, cessao = true}
-- o que um ultimato pode exigir (DIP-05) e quantos dias o destinatário tem para responder
EXIGENCIAS = {tributo = true, regiao = true}
PRAZO_ULTIMATO = 7
MESES_ACORDO = {3, 6, 12}      -- duração possível de um acordo comercial recorrente (DIP-04)

local function chave_par(a, b)
    a, b = tostring(a), tostring(b)
    if a > b then a, b = b, a end
    return a .. '|' .. b
end

function nova()
    return {relacoes = {}, reputacao = {}, propostas = {}, eventos = {}, acordos = {}, proximo_id = 1, noticias = {},
            ultimo_comercio = {}}
end

-- garante campos (estado vindo de um save antigo)
function normalizar(D)
    D = type(D) == 'table' and D or {}
    D.relacoes = D.relacoes or {}
    D.reputacao = D.reputacao or {}
    -- o JSON do save transforma chaves numéricas em texto (ou em lista): reconstrói pelo id
    local function por_id(t)
        local m = {}
        for _, v in pairs(t or {}) do if type(v) == 'table' and v.id then m[v.id] = v end end
        return m
    end
    D.propostas = por_id(D.propostas)
    D.eventos = por_id(D.eventos)
    D.acordos = por_id(D.acordos)
    D.noticias = D.noticias or {}
    D.ultimo_comercio = type(D.ultimo_comercio) == 'table' and D.ultimo_comercio or {}
    D.proximo_id = D.proximo_id or 1
    return D
end

local function novo_id(D)
    local id = D.proximo_id
    D.proximo_id = id + 1
    return id
end

function relacao(D, a, b)
    return D.relacoes[chave_par(a, b)] or {estado = 'paz'}
end

local function definir_relacao(D, a, b, r)
    D.relacoes[chave_par(a, b)] = r
end

function em_guerra(D, a, b) return relacao(D, a, b).estado == 'guerra' end
function aliados(D, a, b) return relacao(D, a, b).alianca == true end
function tem_passagem(D, a, b) local r = relacao(D, a, b) return r.passagem == true or r.alianca == true end

-- suserano de `reino` (DIP-06), ou nil
function suserano_de(D, reino)
    for k, r in pairs(D.relacoes) do
        if r.vassalo == reino then
            local a, b = k:match('^(.-)|(.*)$')
            return a == reino and b or a
        end
    end
end

function reputacao(D, reino) return D.reputacao[reino] or REPUTACAO_INICIAL end

local function mudar_reputacao(D, reino, delta)
    local v = reputacao(D, reino) + delta
    D.reputacao[reino] = math.max(REPUTACAO_MIN, math.min(REPUTACAO_MAX, v))
end

-- usado pela guerra (destruição, capital tomada) e pelas consequências políticas
function ajustar_reputacao(D, reino, delta) mudar_reputacao(D, reino, delta) end

local function noticia(D, msg)
    table.insert(D.noticias, msg)
    while #D.noticias > 30 do table.remove(D.noticias, 1) end
    return msg
end

-------------------------------------------------------------------------------
-- Ações diretas
-------------------------------------------------------------------------------

-- retorna a notícia (mensagem), ou nil, erro (mensagem)
-- custo = reputação perdida por `a` (nil: pelo tratado que havia entre os dois)
local function entrar_em_guerra(D, a, b, custo)
    local r = relacao(D, a, b)
    if custo then mudar_reputacao(D, a, custo)
    elseif r.alianca or r.vassalo then mudar_reputacao(D, a, REP.guerra_aliado)
    elseif r.passagem then mudar_reputacao(D, a, REP.guerra_passagem)
    else mudar_reputacao(D, a, REP.guerra) end
    definir_relacao(D, a, b, {estado = 'guerra'})
    -- propostas pendentes entre os dois caem
    for id, p in pairs(D.propostas) do
        if (p.de == a and p.para == b) or (p.de == b and p.para == a) then D.propostas[id] = nil end
    end
    -- e os acordos comerciais entre eles também
    for id, ac in pairs(D.acordos) do
        if (ac.de == a and ac.para == b) or (ac.de == b and ac.para == a) then D.acordos[id] = nil end
    end
end

function declarar_guerra(D, a, b)
    if a == b then return nil, M('erro.guerra_si_mesmo') end
    if relacao(D, a, b).estado == 'guerra' then return nil, M('erro.ja_em_guerra') end
    entrar_em_guerra(D, a, b)
    return noticia(D, M('noticia.guerra', {a = R(a), b = R(b)}))
end

function romper(D, a, b, tratado)
    local r = relacao(D, a, b)
    if tratado == 'alianca' and r.alianca then
        r.alianca = nil
        mudar_reputacao(D, a, REP.romper_alianca)
    elseif tratado == 'passagem' and r.passagem then
        r.passagem = nil
        mudar_reputacao(D, a, REP.romper_passagem)
    else
        return nil, M('erro.sem_tratado')
    end
    definir_relacao(D, a, b, r)
    return noticia(D, M('noticia.romper', {a = R(a), tratado = '@tratado.' .. tratado, b = R(b)}))
end

-- aliado abandona quem tem má fama (DIP-10): sem custo de reputação para quem sai
function abandonar_alianca(D, a, b)
    local r = relacao(D, a, b)
    r.alianca = nil
    definir_relacao(D, a, b, r)
end

-------------------------------------------------------------------------------
-- Eventos com data
-------------------------------------------------------------------------------

-- ev = {tipo, de, para, partida_tick, dias, itens, ...}; chegada_tick = 0 significa "assim que possível"
function novo_evento(D, ev)
    ev.id = novo_id(D)
    if ev.chegada_tick == nil then
        ev.chegada_tick = (ev.partida_tick or 0) + math.ceil((ev.dias or 0) * TICKS_POR_DIA)
    end
    D.eventos[ev.id] = ev
    return ev
end

-- eventos do reino que já chegaram no relógio `tick`
function eventos_para(D, reino, tick)
    local lista = {}
    for _, ev in pairs(D.eventos) do
        if ev.para == reino and (ev.chegada_tick <= (tick or -1) or ev.chegada_tick == 0) then
            lista[#lista + 1] = ev
        end
    end
    table.sort(lista, function(x, y) return x.id < y.id end)
    return lista
end

function confirmar_evento(D, id)
    local ev = D.eventos[id]
    D.eventos[id] = nil
    return ev
end

-- há caravana em trânsito entre os dois reinos (em qualquer sentido)?
function em_transito(D, a, b)
    for _, ev in pairs(D.eventos) do
        if ev.tipo == 'caravana' and ((ev.de == a and ev.para == b) or (ev.de == b and ev.para == a)) then
            return true
        end
    end
    return false
end

-- rota de uma caravana entre as capitais, sem atravessar terras de quem está em guerra com o remetente
function rota_caravana(D, territorios, de, para)
    local proibidas = {}
    for regiao, dono in pairs(territorios or {}) do
        if dono ~= de and dono ~= para and em_guerra(D, de, dono) then proibidas[regiao] = true end
    end
    return mapa.rota(mapa.capital(de), mapa.capital(para), proibidas)
end

local function itens_validos(itens)
    if type(itens) ~= 'table' or #itens == 0 or #itens > MAX_ITENS then return false end
    for _, it in ipairs(itens) do
        if type(it) ~= 'table' or type(it.tipo) ~= 'string' or type(it.material) ~= 'string'
                or type(it.chave) ~= 'string' then
            return false
        end
    end
    return true
end

function valor_total(itens)
    local v = 0
    for _, it in ipairs(itens or {}) do v = v + (tonumber(it.valor) or 0) end
    return v
end

-- resumo para exibir: {{nome, quantidade}} agrupado por chave
function resumo_itens(itens)
    local por, ordem = {}, {}
    for _, it in ipairs(itens or {}) do
        local r = por[it.chave]
        if not r then
            r = {chave = it.chave, nome = it.nome or it.chave, quantidade = 0}
            por[it.chave] = r
            ordem[#ordem + 1] = r
        end
        r.quantidade = r.quantidade + 1
    end
    return ordem
end

local function devolver(D, reino, itens, motivo)
    if not itens or #itens == 0 then return nil end
    return novo_evento(D, {tipo = 'devolucao', de = reino, para = reino, chegada_tick = 0, itens = itens,
                           motivo = motivo})
end

-- caravana de mão única (presente/pagamento). Os itens já saíram da fortaleza do remetente.
-- Retorna ev, nil  |  nil, erro, ev_devolucao
function enviar_caravana(D, territorios, de, para, itens, partida_tick, eh_troca)
    if not itens_validos(itens) then return nil, M('erro.carga_invalida') end
    if de == para then return nil, M('erro.destino_invalido'), devolver(D, de, itens, 'destino_invalido') end
    if em_guerra(D, de, para) then
        return nil, M('erro.caravana_guerra'), devolver(D, de, itens, 'guerra')
    end
    local dias, caminho = rota_caravana(D, territorios, de, para)
    if not dias then return nil, M('erro.sem_rota'), devolver(D, de, itens, 'sem_rota') end
    local ev = novo_evento(D, {tipo = 'caravana', de = de, para = para, partida_tick = partida_tick or 0,
                               dias = dias, caminho = caminho, itens = itens})
    if not eh_troca and valor_total(itens) > 0 then mudar_reputacao(D, de, REP.presente) end
    -- comércio recente anima os homens (racas.lua, regra "comercio")
    if valor_total(itens) > 0 then
        D.ultimo_comercio = D.ultimo_comercio or {}
        D.ultimo_comercio[de], D.ultimo_comercio[para] = partida_tick or 0, partida_tick or 0
    end
    return ev
end

-------------------------------------------------------------------------------
-- Propostas
-------------------------------------------------------------------------------

local function linhas_validas(l)
    if type(l) ~= 'table' or #l == 0 or #l > MAX_PEDIDO then return false end
    for _, x in ipairs(l) do
        if type(x) ~= 'table' or type(x.chave) ~= 'string' or type(x.quantidade) ~= 'number' or x.quantidade < 1 then
            return false
        end
    end
    return true
end

local function meses_validos(n)
    for _, m in ipairs(MESES_ACORDO) do if m == n then return true end end
    return false
end

-- dados: troca = {oferta = itens (já retirados), pedido = {{chave, nome, quantidade}}}
--        acordo = {entrega = {{chave, nome, quantidade}} (o que quem propõe manda por mês),
--                  recebe = {{...}} (o que recebe por mês), meses = 3|6|12} — nada sai da fortaleza agora
-- Retorna proposta | nil, erro, ev_devolucao
-- Guerra (DIP-05..07; territorios = dono de cada região, para validar cessões):
--   ultimato   = {exige = 'tributo'|'regiao', linhas, meses | regiao} — recusado (ou sem resposta no prazo) vira guerra
--   tributo    = {paga = de|para, linhas, meses}         — quem paga manda as linhas todo mês
--   vassalagem = {vassalo = de|para, linhas}             — paz + passagem; o vassalo paga todo mês, sem prazo
--   cessao     = {cedente = de|para, regiao}             — a região muda de dono (nunca a capital)
--   chamado    = {inimigo}                               — chama um aliado à guerra contra `inimigo`
local function validar_guerra(D, de, para, tipo, dados, territorios)
    local r = relacao(D, de, para)
    local function lado(x) return x == de or x == para end
    local function regiao_cedivel(regiao, dono)
        if type(regiao) ~= 'string' or not mapa.regiao(regiao) then return 'erro.regiao_invalida' end
        if (territorios or {})[regiao] ~= dono then return 'erro.regiao_nao_e_do_reino' end
        if regiao == mapa.capital(dono) then return 'erro.cessao_capital' end
    end
    if tipo == 'ultimato' then
        if r.estado == 'guerra' then return 'erro.faca_paz' end
        if r.alianca or r.vassalo then return 'erro.ultimato_aliado' end
        if not EXIGENCIAS[dados.exige] then return 'erro.pedido_invalido' end
        if dados.exige == 'tributo' then
            if not linhas_validas(dados.linhas) then return 'erro.pedido_invalido' end
            if not meses_validos(dados.meses) then return 'erro.acordo_meses' end
        else
            return regiao_cedivel(dados.regiao, para)
        end
    elseif tipo == 'tributo' then
        if not lado(dados.paga) then return 'erro.pedido_invalido' end
        if not linhas_validas(dados.linhas) then return 'erro.pedido_invalido' end
        if not meses_validos(dados.meses) then return 'erro.acordo_meses' end
    elseif tipo == 'vassalagem' then
        if not lado(dados.vassalo) then return 'erro.pedido_invalido' end
        if r.vassalo then return 'erro.ja_vassalo' end
        if suserano_de(D, dados.vassalo) then return 'erro.ja_vassalo' end
        if not linhas_validas(dados.linhas) then return 'erro.pedido_invalido' end
    elseif tipo == 'cessao' then
        if not lado(dados.cedente) then return 'erro.pedido_invalido' end
        return regiao_cedivel(dados.regiao, dados.cedente)
    elseif tipo == 'chamado' then
        local inimigo = dados.inimigo
        if type(inimigo) ~= 'string' or inimigo == de or inimigo == para then return 'erro.reino_invalido' end
        if not r.alianca then return 'erro.chamado_sem_alianca' end
        if not em_guerra(D, de, inimigo) then return 'erro.chamado_sem_guerra' end
        if em_guerra(D, para, inimigo) then return 'erro.ja_em_guerra' end
        if aliados(D, para, inimigo) then return 'erro.chamado_aliado_do_inimigo' end
    end
end

function propor(D, de, para, tipo, dados, tick, territorios)
    dados = dados or {}
    if not TIPOS_PROPOSTA[tipo] then return nil, M('erro.proposta_desconhecida') end
    if de == para then return nil, M('erro.destino_invalido') end
    local r = relacao(D, de, para)
    local oferta = tipo == 'troca' and dados.oferta or nil
    local function falha(chave) return nil, M(chave), devolver(D, de, oferta, 'proposta_recusada') end
    if tipo == 'paz' and r.estado ~= 'guerra' then return falha('erro.ja_em_paz') end
    if not TRATADOS_DE_PAZ[tipo] and tipo ~= 'chamado' and r.estado == 'guerra' then return falha('erro.faca_paz') end
    local erro_guerra = validar_guerra(D, de, para, tipo, dados, territorios)
    if erro_guerra then return falha(erro_guerra) end
    if tipo == 'alianca' and r.alianca then return falha('erro.ja_aliados') end
    if tipo == 'passagem' and (r.passagem or r.alianca) then return falha('erro.ja_passagem') end
    if tipo == 'troca' then
        if not itens_validos(oferta) then return nil, M('erro.oferta_invalida') end
        if type(dados.pedido) ~= 'table' or #dados.pedido == 0 or #dados.pedido > MAX_PEDIDO then
            return falha('erro.pedido_invalido')
        end
        for _, l in ipairs(dados.pedido) do
            if type(l.chave) ~= 'string' or type(l.quantidade) ~= 'number' or l.quantidade < 1 then
                return falha('erro.pedido_invalido')
            end
        end
    end
    if tipo == 'acordo' then
        if not (linhas_validas(dados.entrega) and linhas_validas(dados.recebe)) then return falha('erro.pedido_invalido') end
        if not meses_validos(dados.meses) then return falha('erro.acordo_meses') end
    end
    for _, p in pairs(D.propostas) do
        if p.de == de and p.para == para and p.tipo == tipo and tipo ~= 'troca' then
            return falha('erro.proposta_repetida')
        end
    end
    local p = {id = novo_id(D), de = de, para = para, tipo = tipo, tick = tick, oferta = oferta,
               pedido = tipo == 'troca' and dados.pedido or nil}
    if tipo == 'acordo' then p.entrega, p.recebe, p.meses = dados.entrega, dados.recebe, dados.meses end
    for _, k in ipairs({'exige', 'linhas', 'regiao', 'paga', 'vassalo', 'cedente', 'inimigo'}) do p[k] = p[k] or dados[k] end
    if tipo == 'ultimato' or tipo == 'tributo' then p.meses = dados.meses end
    D.propostas[p.id] = p
    return p
end

-- quantos itens de cada chave a lista tem
local function contar(itens)
    local c = {}
    for _, it in ipairs(itens or {}) do c[it.chave] = (c[it.chave] or 0) + 1 end
    return c
end

-- a carga entregue cobre o pedido?
function atende_pedido(pedido, itens)
    local c = contar(itens)
    for _, l in ipairs(pedido or {}) do
        if (c[l.chave] or 0) < l.quantidade then return false end
    end
    return true
end

-- tributo como acordo mensal de mão única (meses = 0: sem prazo, vassalagem)
local function novo_tributo(D, paga, recebe, linhas, meses, vassalagem)
    local ac = {id = novo_id(D), de = paga, para = recebe, entrega = linhas, recebe = {}, meses = meses,
                restantes = meses, tributo = true, vassalagem = vassalagem or nil}
    D.acordos[ac.id] = ac
    return ac
end

local function fazer_paz(D, a, b)
    local r = relacao(D, a, b)
    if r.estado == 'guerra' then
        definir_relacao(D, a, b, {estado = 'paz'})
        mudar_reputacao(D, a, REP.paz)
        mudar_reputacao(D, b, REP.paz)
    end
end

-- aceite de ultimato, tratados de guerra e chamado (preenche res.acordo / res.cessao / res.guerra).
-- Retorna a notícia, ou nil, erro.
function aceitar_guerra(D, p, territorios, res)
    if p.tipo == 'ultimato' or p.tipo == 'cessao' then
        local cedente = p.tipo == 'ultimato' and p.para or p.cedente
        if p.tipo == 'ultimato' and p.exige == 'tributo' then
            res.acordo = novo_tributo(D, p.para, p.de, p.linhas, p.meses)
            return noticia(D, M('noticia.ultimato_aceito', {a = R(p.para), b = R(p.de)}))
        end
        -- a região ainda é de quem cede e não virou capital?
        if (territorios or {})[p.regiao] ~= cedente or p.regiao == mapa.capital(cedente) then
            D.propostas[p.id] = nil
            return nil, M('erro.regiao_nao_e_do_reino')
        end
        local recebe = cedente == p.de and p.para or p.de
        res.cessao = {regiao = p.regiao, de = cedente, para = recebe}
        fazer_paz(D, p.de, p.para)
        if p.tipo == 'ultimato' then return noticia(D, M('noticia.ultimato_aceito', {a = R(p.para), b = R(p.de)})) end
        return noticia(D, M('noticia.cessao', {a = R(cedente), regiao = '@regiao.' .. p.regiao, b = R(recebe)}))
    elseif p.tipo == 'tributo' then
        local recebe = p.paga == p.de and p.para or p.de
        fazer_paz(D, p.de, p.para)
        res.acordo = novo_tributo(D, p.paga, recebe, p.linhas, p.meses)
        return noticia(D, M('noticia.tributo', {a = R(p.paga), b = R(recebe), n = p.meses}))
    elseif p.tipo == 'vassalagem' then
        local suserano = p.vassalo == p.de and p.para or p.de
        definir_relacao(D, p.de, p.para, {estado = 'paz', passagem = true, vassalo = p.vassalo})
        res.acordo = novo_tributo(D, p.vassalo, suserano, p.linhas, 0, true)
        return noticia(D, M('noticia.vassalagem', {a = R(p.vassalo), b = R(suserano)}))
    elseif p.tipo == 'chamado' then
        if em_guerra(D, p.para, p.inimigo) then return nil, M('erro.ja_em_guerra') end
        if not em_guerra(D, p.de, p.inimigo) then
            D.propostas[p.id] = nil
            return nil, M('erro.chamado_sem_guerra')
        end
        entrar_em_guerra(D, p.para, p.inimigo, 0)
        res.guerra = {a = p.para, b = p.inimigo}
        return noticia(D, M('noticia.chamado_aceito', {a = R(p.para), b = R(p.de), c = R(p.inimigo)}))
    end
end

-- resposta de `quem` (deve ser o destinatário). dados.itens = carga do destinatário numa troca aceita.
-- Retorna {noticia, eventos = {...}} | nil, erro, ev_devolucao_dos_itens_do_respondente
function responder(D, id, quem, aceitar, dados, territorios, ticks)
    local p = D.propostas[id]
    local itens_resp = dados and dados.itens
    if not p then return nil, M('erro.proposta_inexistente'), devolver(D, quem, itens_resp, 'proposta_expirada') end
    if p.para ~= quem then return nil, M('erro.proposta_alheia'), devolver(D, quem, itens_resp, 'proposta_alheia') end
    local res = {eventos = {}}
    if not aceitar then
        D.propostas[id] = nil
        local ev = devolver(D, p.de, p.oferta, 'proposta_recusada')
        if ev then res.eventos[#res.eventos + 1] = ev end
        if p.tipo == 'ultimato' then
            -- recusou o ultimato: a guerra anunciada começa, sem custo para quem exigiu (DIP-05)
            entrar_em_guerra(D, p.de, p.para, REP.guerra_ultimato)
            res.guerra = {a = p.de, b = p.para}
            res.noticia = noticia(D, M('noticia.ultimato_recusado', {a = R(p.para), b = R(p.de)}))
            return res
        end
        if p.tipo == 'chamado' then mudar_reputacao(D, quem, REP.recusar_chamado) end
        res.noticia = noticia(D, M('noticia.recusou', {quem = R(quem), tipo = '@proposta.' .. p.tipo, de = R(p.de)}))
        return res
    end
    if TRATADOS_DE_PAZ[p.tipo] and p.tipo ~= 'paz' or p.tipo == 'ultimato' or p.tipo == 'chamado' then
        local txt, err = aceitar_guerra(D, p, territorios, res)
        if not txt then return nil, err end
        D.propostas[id] = nil
        res.noticia = txt
        return res
    end
    if p.tipo == 'troca' then
        if not itens_validos(itens_resp) or not atende_pedido(p.pedido, itens_resp) then
            return nil, M('erro.carga_nao_atende'), devolver(D, quem, itens_resp, 'carga_insuficiente')
        end
        local ida, erro_ida = enviar_caravana(D, territorios, p.de, p.para, p.oferta, (ticks or {})[p.de], true)
        if not ida then
            D.propostas[id] = nil
            return nil, erro_ida, devolver(D, quem, itens_resp, 'sem_rota')
        end
        local volta = enviar_caravana(D, territorios, p.para, p.de, itens_resp, (ticks or {})[p.para], true)
        res.eventos = {ida, volta}
        mudar_reputacao(D, p.de, REP.troca_concluida)
        mudar_reputacao(D, p.para, REP.troca_concluida)
        res.noticia = noticia(D, M('noticia.troca', {a = R(p.de), b = R(p.para)}))
    elseif p.tipo == 'acordo' then
        local ac = {id = novo_id(D), de = p.de, para = p.para, entrega = p.entrega, recebe = p.recebe,
                    meses = p.meses, restantes = p.meses}
        D.acordos[ac.id] = ac
        res.acordo = ac
        res.noticia = noticia(D, M('noticia.acordo', {a = R(p.de), b = R(p.para), n = p.meses}))
    else
        local r = relacao(D, p.de, p.para)
        if p.tipo == 'paz' then
            r = {estado = 'paz'}
            mudar_reputacao(D, p.de, REP.paz)
            mudar_reputacao(D, p.para, REP.paz)
        elseif p.tipo == 'alianca' then
            r.alianca, r.passagem = true, true
        elseif p.tipo == 'passagem' then
            r.passagem = true
        end
        definir_relacao(D, p.de, p.para, r)
        res.noticia = noticia(D, M('noticia.aceitou', {quem = R(quem), tipo = '@proposta.' .. p.tipo, de = R(p.de)}))
    end
    D.propostas[id] = nil
    return res
end

-- quem propôs desiste; a oferta volta
function cancelar(D, id, quem)
    local p = D.propostas[id]
    if not p or p.de ~= quem then return nil, M('erro.proposta_nao_encontrada') end
    D.propostas[id] = nil
    return {eventos = {devolver(D, p.de, p.oferta, 'proposta_cancelada')}}
end

-------------------------------------------------------------------------------
-- Acordos comerciais recorrentes (DIP-04)
-------------------------------------------------------------------------------
-- Uma vez por mês cada lado manda a sua parte (por caravana). Quem não consegue mandar quebra o acordo
-- e perde reputação; ao fim dos meses o acordo termina e os dois ganham um pouco de reputação.

-- o que `reino` deve mandar neste mês e para quem
function parte_de(ac, reino)
    if ac.de == reino then return ac.entrega, ac.para end
    if ac.para == reino then return ac.recebe, ac.de end
end

-- uma parcela mensal foi cumprida pelos dois lados (ou o mês passou): conta o mês.
-- Retorna a notícia quando o acordo termina.
function mes_cumprido(D, id)
    local ac = D.acordos[id]
    if not ac then return nil end
    if ac.meses == 0 then return nil end          -- vassalagem: paga enquanto durar
    ac.restantes = ac.restantes - 1
    if ac.restantes > 0 then return nil end
    D.acordos[id] = nil
    mudar_reputacao(D, ac.de, REP.acordo_cumprido)
    mudar_reputacao(D, ac.para, REP.acordo_cumprido)
    return noticia(D, M('noticia.acordo_fim', {a = R(ac.de), b = R(ac.para)}))
end

-- `culpado` não mandou a sua parte: acordo desfeito, reputação cai
function quebrar_acordo(D, id, culpado)
    local ac = D.acordos[id]
    if not ac then return nil end
    D.acordos[id] = nil
    local outro = culpado == ac.de and ac.para or ac.de
    if ac.vassalagem then
        -- o vassalo parou de pagar (ou o suserano o libertou): a vassalagem acaba
        local r = relacao(D, ac.de, ac.para)
        r.vassalo = nil
        definir_relacao(D, ac.de, ac.para, r)
        if culpado == ac.de then mudar_reputacao(D, culpado, REP.vassalo_rebelde) end
        return noticia(D, M('noticia.vassalagem_fim', {a = R(ac.de), b = R(ac.para)}))
    end
    if culpado then mudar_reputacao(D, culpado, REP.acordo_quebrado) end
    return noticia(D, M('noticia.acordo_quebrado', {a = R(culpado or ac.de), b = R(outro)}))
end

-- um dos lados desiste (com o mesmo custo de não cumprir)
function cancelar_acordo(D, id, quem)
    local ac = D.acordos[id]
    if not ac or (ac.de ~= quem and ac.para ~= quem) then return nil, M('erro.acordo_inexistente') end
    return quebrar_acordo(D, id, quem)
end

-------------------------------------------------------------------------------
-- Visão pública (para o snapshot da sala; sem as listas completas de itens)
-------------------------------------------------------------------------------

function publico(D)
    local relacoes = {}
    for k, r in pairs(D.relacoes) do relacoes[k] = r end
    local propostas = {}
    for _, p in pairs(D.propostas) do
        propostas[#propostas + 1] = {id = p.id, de = p.de, para = p.para, tipo = p.tipo,
                                     oferta = p.oferta and resumo_itens(p.oferta), valor_oferta = valor_total(p.oferta),
                                     pedido = p.pedido, entrega = p.entrega, recebe = p.recebe, meses = p.meses,
                                     exige = p.exige, linhas = p.linhas, regiao = p.regiao, paga = p.paga,
                                     vassalo = p.vassalo, cedente = p.cedente, inimigo = p.inimigo, dia = p.dia}
    end
    table.sort(propostas, function(a, b) return a.id < b.id end)
    local caravanas = {}
    for _, ev in pairs(D.eventos) do
        if ev.tipo == 'caravana' then
            caravanas[#caravanas + 1] = {id = ev.id, de = ev.de, para = ev.para, chegada_tick = ev.chegada_tick,
                                         partida_tick = ev.partida_tick, caminho = ev.caminho,
                                         dias = ev.dias, itens = #ev.itens, valor = valor_total(ev.itens)}
        end
    end
    table.sort(caravanas, function(a, b) return a.id < b.id end)
    local acordos = {}
    for _, ac in pairs(D.acordos) do acordos[#acordos + 1] = ac end
    table.sort(acordos, function(a, b) return a.id < b.id end)
    return {relacoes = relacoes, reputacao = D.reputacao, propostas = propostas, caravanas = caravanas,
            acordos = acordos, noticias = D.noticias}
end

-- relação vista de fora (para a interface), a partir da visão pública
function relacao_publica(pub, a, b)
    return (pub and pub.relacoes and pub.relacoes[chave_par(a, b)]) or {estado = 'paz'}
end

-- cópia para o save (propostas e eventos como listas)
function para_salvar(D)
    local propostas, eventos = {}, {}
    for _, p in pairs(D.propostas) do propostas[#propostas + 1] = p end
    for _, ev in pairs(D.eventos) do eventos[#eventos + 1] = ev end
    local acordos = {}
    for _, ac in pairs(D.acordos) do acordos[#acordos + 1] = ac end
    return {relacoes = D.relacoes, reputacao = D.reputacao, propostas = propostas, eventos = eventos,
            acordos = acordos, proximo_id = D.proximo_id, noticias = D.noticias, ultimo_comercio = D.ultimo_comercio}
end
