--@ module = true
-- Estruturas do mapa estratégico (MUN-07, MUN-08, ART-05, v0.13). PURO: só dados e regras.
--
-- Cada partida tem as estruturas HISTÓRICAS (sempre no mesmo lugar, algumas guardam um artefato) e outras
-- PROCEDURAIS, sorteadas pela semente da partida (o mesmo resultado em todos os computadores): tipo pelo terreno,
-- variação (aparência, nome, força dos guardiões, saque) e região.
--
-- Uso estratégico (o mesmo para humano e IA):
--   * EXPLORAR: um exército com o objetivo "expedição" marcha até a estrutura (guerra.lua) e enfrenta os
--     guardiões; vencendo, leva o saque (itens de verdade) e o artefato que houver;
--   * CONQUISTAR: estruturas "conquistáveis" exploradas passam a ser do reino (e a região livre também);
--     dão efeitos enquanto o reino controla a região (renda, defesa da região, marcha, felicidade, pesquisa);
--   * RECONSTRUIR: o dono paga materiais e espera; a estrutura reconstruída dá efeitos maiores;
--   * PONTO ESTRATÉGICO: torres e fortalezas defendem a região; passagens aceleram a marcha; acampamentos orcs
--     intactos atrapalham a renda das regiões vizinhas até alguém limpá-los;
--   * EVENTOS: estruturas vazias podem ser reocupadas por bandos; a obra de reconstrução pode achar tesouros.

local mapa = reqscript('internal/terra-media/mapa')

local function M(k, p) return {k = k, p = p} end
local function n(x) return tonumber(x) or 0 end

ESTADOS = {'intacta', 'vazia', 'dominada', 'reconstruida'}

-- guardioes = {min, max} de inimigos; forca = força de cada um; saque = {cat = {min, max}} (unidades do catálogo);
-- conquistavel = vira do reino ao ser explorada; efeitos = enquanto dominada; reconstruir = {custo, dias, efeitos}
-- chaves especiais de efeito: defesa_regiao (só a região da estrutura), renda = {cat = q por dia}
TIPOS = {
    {id = 'ruina', terrenos = {'planicie', 'colinas', 'floresta', 'pantano'}, guardioes = {2, 5}, forca = 9,
     saque = {pedra = {0, 0}, ouro = {0, 2}, armas = {0, 2}, gemas = {0, 2}}, conquistavel = true,
     efeitos = {felicidade = 1},
     reconstruir = {custo = {pedra = 60, madeira = 20}, dias = 42, efeitos = {felicidade = 2, renda = {pedra = 1.0}}}},
    {id = 'fortaleza_abandonada', terrenos = {'montanha', 'colinas'}, guardioes = {5, 9}, forca = 11,
     saque = {ferro = {2, 6}, armas = {1, 4}, armaduras = {1, 3}}, conquistavel = true,
     efeitos = {defesa_regiao = 0.15},
     reconstruir = {custo = {pedra = 120, ferro = 10}, dias = 56, efeitos = {defesa_regiao = 0.35, defesa = 0.03}}},
    {id = 'mina', terrenos = {'montanha', 'colinas'}, guardioes = {2, 6}, forca = 10,
     saque = {minerio = {4, 10}, gemas = {0, 3}, ouro = {0, 1}}, conquistavel = true,
     efeitos = {renda = {minerio = 0.3}},
     reconstruir = {custo = {madeira = 40, ferro = 5}, dias = 42, efeitos = {renda = {minerio = 0.6, gemas = 0.03, ouro = 0.01}}}},
    {id = 'torre', terrenos = {'planicie', 'colinas', 'floresta', 'montanha', 'pantano', 'deserto', 'cinzas'},
     guardioes = {3, 6}, forca = 11, saque = {gemas = {0, 2}, tecido = {1, 4}, outros_metais = {0, 3}},
     conquistavel = true, efeitos = {defesa_regiao = 0.10},
     reconstruir = {custo = {pedra = 80}, dias = 42, efeitos = {defesa_regiao = 0.25, pesquisa = 0.05}}},
    {id = 'acampamento', terrenos = {'planicie', 'colinas', 'pantano', 'cinzas', 'deserto'}, guardioes = {6, 12},
     forca = 10, saque = {armas = {2, 6}, alimentos = {10, 30}, ferro = {0, 3}}, conquistavel = false,
     saqueadores = 0.2},
    {id = 'monumento', terrenos = {'planicie', 'colinas', 'deserto'}, guardioes = {0, 2}, forca = 8,
     saque = {ouro = {0, 2}}, conquistavel = true, efeitos = {felicidade = 3},
     reconstruir = {custo = {pedra = 50, ouro = 2}, dias = 28, efeitos = {felicidade = 6, moral = 3}}},
    {id = 'cidade_destruida', terrenos = {'planicie', 'floresta', 'colinas'}, guardioes = {4, 9}, forca = 10,
     saque = {outros_metais = {2, 6}, ouro = {0, 3}, armas = {0, 3}, tecido = {2, 6}}, conquistavel = true,
     efeitos = {renda = {pedra = 0.5}},
     reconstruir = {custo = {pedra = 150, madeira = 60}, dias = 84, efeitos = {renda = {alimentos = 1.0, tecido = 0.1}, felicidade = 2}}},
    {id = 'floresta_especial', terrenos = {'floresta'}, guardioes = {0, 3}, forca = 9, saque = {madeira = {0, 0}},
     conquistavel = true, efeitos = {renda = {madeira = 0.8}},
     reconstruir = {custo = {tecido = 10, madeira = 10}, dias = 28, efeitos = {felicidade = 4, saude = 5, renda = {madeira = 0.8}}}},
    {id = 'caverna', terrenos = {'montanha', 'colinas'}, guardioes = {3, 7}, forca = 13,
     saque = {gemas = {1, 4}, ouro = {0, 3}}, conquistavel = false},
    {id = 'passagem', terrenos = {'montanha', 'colinas', 'pantano'}, guardioes = {2, 6}, forca = 10,
     saque = {alimentos = {0, 10}}, conquistavel = true, efeitos = {marcha = 0.05},
     reconstruir = {custo = {pedra = 60, madeira = 30}, dias = 42, efeitos = {marcha = 0.12}}},
    {id = 'local_historico', terrenos = {'planicie', 'colinas', 'floresta', 'montanha', 'pantano'},
     guardioes = {2, 7}, forca = 10, saque = {ouro = {0, 2}, gemas = {0, 2}}, conquistavel = true,
     efeitos = {felicidade = 2, pesquisa = 0.03},
     reconstruir = {custo = {pedra = 40, tecido = 10}, dias = 28, efeitos = {pesquisa = 0.08, felicidade = 4}}},
}
TIPO = {}
for i, t in ipairs(TIPOS) do t.ordem = i TIPO[t.id] = t end

-- variações (aparência + números): mult = guardiões e força; saque = multiplicador do saque
VARIACOES = {
    {mult = 0.8, saque = 0.8},
    {mult = 1.0, saque = 1.0},
    {mult = 1.3, saque = 1.4},
}

-- Estruturas históricas: lugar, tipo e guardiões fixos; `artefato` = o que guardam (itens.ARTEFATOS)
HISTORICAS = {
    {id = 'campos_de_lis', tipo = 'local_historico', regiao = 'vales_anduin', var = 2, guardioes = 4, forca = 10,
     artefato = 'um_anel'},
    {id = 'amon_sul', tipo = 'torre', regiao = 'bri', var = 3, guardioes = 5, forca = 13, artefato = 'palantir'},
    {id = 'fragmentos_narsil', tipo = 'local_historico', regiao = 'valfenda', var = 1, guardioes = 0, forca = 0,
     artefato = 'anduril'},
    {id = 'covil_trolls', tipo = 'caverna', regiao = 'montanhas_sombrias', var = 3, guardioes = 4, forca = 20,
     artefato = 'glamdring'},
    {id = 'salas_de_moria', tipo = 'fortaleza_abandonada', regiao = 'moria', var = 3, guardioes = 14, forca = 14,
     saque = {mithril = {2, 5}, ferro = {2, 6}, gemas = {1, 3}}},
    {id = 'orthanc', tipo = 'torre', regiao = 'isengard', var = 3, guardioes = 8, forca = 12},
    {id = 'dol_guldur_ruinas', tipo = 'fortaleza_abandonada', regiao = 'dol_guldur', var = 2, guardioes = 10, forca = 12},
}
-- o tesouro escondido (Silmaril) cai numa caverna procedural sorteada
TESOURO_OCULTO = {id = 'tesouro_oculto', tipo = 'caverna', var = 3, guardioes = 6, forca = 24, artefato = 'silmaril',
                  oculto = true}
N_PROCEDURAIS = 9
CHANCE_REOCUPAR = 0.08        -- por mês, estrutura vazia ou dominada sem dono volta a ter guardiões
CHANCE_ACHADO_OBRA = 0.35     -- a obra de reconstrução acha um tesouro ao terminar
PESO_TIPO = {ruina = 3, fortaleza_abandonada = 2, mina = 3, torre = 2, acampamento = 3, monumento = 2,
             cidade_destruida = 1, floresta_especial = 2, caverna = 2, passagem = 2, local_historico = 1}

-------------------------------------------------------------------------------
-- Geração (determinística pela semente)
-------------------------------------------------------------------------------

local function lcg(s) return (s * 1103515245 + 12345) % 2147483648 end

local function nova(def, tipo, regiao, var, guardioes, forca)
    return {id = def.id, tipo = tipo, regiao = regiao, var = var, guardioes = guardioes, forca = forca,
            estado = (guardioes > 0 or def.artefato) and 'intacta' or 'vazia', artefato = def.artefato, oculto = def.oculto,
            historica = def.historica, saque_especial = def.saque, n0 = guardioes}
end

-- proibidas = {regiao = true} (capitais: lá não há estrutura). Retorna {id = estrutura}
function gerar(semente, proibidas)
    local s = math.floor(math.abs(n(semente))) % 2147483648
    local function rnd()
        s = lcg(s)
        return s / 2147483648
    end
    local L, ocupada = {}, {}
    for _, h in ipairs(HISTORICAS) do
        local d = {id = h.id, artefato = h.artefato, saque = h.saque, historica = true}
        L[h.id] = nova(d, h.tipo, h.regiao, h.var, h.guardioes, h.forca)
        ocupada[h.regiao] = true
    end
    -- regiões livres, em ordem fixa
    local livres = {}
    for _, r in ipairs(mapa.REGIOES) do
        if not ocupada[r.id] and not (proibidas or {})[r.id] then livres[#livres + 1] = r end
    end
    -- tesouro oculto: uma montanha/colina livre
    local cand = {}
    for _, r in ipairs(livres) do if r.terreno == 'montanha' or r.terreno == 'colinas' then cand[#cand + 1] = r end end
    if #cand > 0 then
        local r = cand[math.floor(rnd() * #cand) + 1]
        local t = TESOURO_OCULTO
        L[t.id] = nova(t, t.tipo, r.id, t.var, t.guardioes, t.forca)
        ocupada[r.id] = true
    end
    for k = 1, N_PROCEDURAIS do
        local regioes = {}
        for _, r in ipairs(livres) do if not ocupada[r.id] then regioes[#regioes + 1] = r end end
        if #regioes == 0 then break end
        local r = regioes[math.floor(rnd() * #regioes) + 1]
        local tipos, soma = {}, 0
        for _, t in ipairs(TIPOS) do
            for _, te in ipairs(t.terrenos) do
                if te == r.terreno then tipos[#tipos + 1] = t soma = soma + (PESO_TIPO[t.id] or 1) break end
            end
        end
        local x, t = rnd() * soma, tipos[#tipos]
        for _, tt in ipairs(tipos) do
            x = x - (PESO_TIPO[tt.id] or 1)
            if x <= 0 then t = tt break end
        end
        local var = math.floor(rnd() * #VARIACOES) + 1
        local v = VARIACOES[var]
        local g = t.guardioes[1] + math.floor(rnd() * (t.guardioes[2] - t.guardioes[1] + 1))
        g = math.floor(g * v.mult + 0.5)
        local id = 'e' .. k
        L[id] = nova({id = id}, t.id, r.id, var, g, math.floor(t.forca * v.mult * 10 + 0.5) / 10)
        ocupada[r.id] = true
    end
    return L
end

function normalizar(L)
    L = type(L) == 'table' and L or {}
    for id, e in pairs(L) do
        if type(e) ~= 'table' or not TIPO[e.tipo] or not mapa.regiao(e.regiao) then L[id] = nil
        else
            e.id = id
            e.guardioes = math.max(0, math.floor(n(e.guardioes)))
            e.forca = n(e.forca)
            e.var = math.max(1, math.min(#VARIACOES, math.floor(n(e.var))))
            local ok = false
            for _, s in ipairs(ESTADOS) do if s == e.estado then ok = true end end
            if not ok then e.estado = 'intacta' end
        end
    end
    return L
end

-- lista ordenada (históricas primeiro, depois por id)
function lista(L)
    local l = {}
    for _, e in pairs(L or {}) do l[#l + 1] = e end
    table.sort(l, function(a, b)
        if (a.historica or false) ~= (b.historica or false) then return a.historica == true end
        return a.id < b.id
    end)
    return l
end

function na_regiao(L, regiao)
    local l = {}
    for _, e in ipairs(lista(L)) do if e.regiao == regiao then l[#l + 1] = e end end
    return l
end

function tipo_de(e) return TIPO[e.tipo] end

-------------------------------------------------------------------------------
-- Expedição (explorar)
-------------------------------------------------------------------------------

-- pode mandar uma expedição? ctx = {territorios, em_guerra(a, b), aliados(a, b), expedicoes = {id = true}}
function pode_explorar(e, reino, ctx)
    if not e then return false, M('estrutura.motivo.desconhecida') end
    if e.estado ~= 'intacta' then return false, M('estrutura.motivo.nada_a_explorar') end
    if (ctx.expedicoes or {})[e.id] then return false, M('estrutura.motivo.expedicao_a_caminho') end
    local dono = (ctx.territorios or {})[e.regiao]
    if dono and dono ~= reino and not (ctx.em_guerra and ctx.em_guerra(reino, dono))
            and not (ctx.aliados and ctx.aliados(reino, dono)) then
        return false, M('estrutura.motivo.territorio_alheio', {reino = '@reino.' .. dono})
    end
    return true
end

-- os guardiões como defesa para guerra.batalha
function defesa(e)
    local g = e and e.estado == 'intacta' and e.guardioes or 0
    return {n = g, soldados = g, civis = 0, forca_media = g > 0 and e.forca or 0, mult = 1, estrutura = e and e.id}
end

-- saque sorteado {cat = q} (rnd() em [0,1))
function sortear_saque(e, rnd)
    local t = TIPO[e.tipo]
    local v = VARIACOES[e.var] or VARIACOES[2]
    local s = {}
    for cat, faixa in pairs(e.saque_especial or t.saque or {}) do
        local q = faixa[1] + math.floor(rnd() * (faixa[2] - faixa[1] + 1))
        q = math.floor(q * v.saque + 0.5)
        if q > 0 then s[cat] = q end
    end
    return s
end

-- a expedição venceu (ou não havia guardiões). Retorna {saque = {cat = q}, artefato = id?, conquistou = bool}
function explorada(e, reino, rnd)
    local t = TIPO[e.tipo]
    local res = {saque = sortear_saque(e, rnd), artefato = e.artefato}
    e.artefato = nil
    e.oculto = nil
    e.guardioes = 0
    e.explorada_por = reino
    if t.conquistavel then
        e.estado, e.dono = 'dominada', reino
        res.conquistou = true
    else
        e.estado, e.dono = 'vazia', nil
    end
    return res
end

-- a expedição perdeu: os guardiões que caíram não voltam
function guardioes_perdidos(e, k)
    e.guardioes = math.max(0, e.guardioes - math.max(0, math.floor(k or 0)))
    if e.guardioes == 0 and e.estado == 'intacta' then e.estado = 'vazia' end
end

-------------------------------------------------------------------------------
-- Domínio e reconstrução
-------------------------------------------------------------------------------

-- o dono de uma estrutura dominada é o dono da região: conquistada a região, a estrutura muda de mãos;
-- região sem dono = estrutura sem dono (abandonada, pode ser reocupada). Retorna lista {e, de, para}
function sincronizar(L, territorios)
    local mud = {}
    for _, e in ipairs(lista(L)) do
        if e.estado == 'dominada' or e.estado == 'reconstruida' then
            local d = (territorios or {})[e.regiao]
            if d ~= e.dono and (d or e.dono) then
                mud[#mud + 1] = {e = e, de = e.dono, para = d}
                e.dono = d
                e.obra = nil
            end
        end
    end
    return mud
end

function pode_reconstruir(e, reino, territorios)
    if not e then return false, M('estrutura.motivo.desconhecida') end
    local t = TIPO[e.tipo]
    if not t.reconstruir then return false, M('estrutura.motivo.nao_reconstroi') end
    if e.estado == 'reconstruida' then return false, M('estrutura.motivo.ja_reconstruida') end
    if e.estado ~= 'dominada' or e.dono ~= reino or (territorios or {})[e.regiao] ~= reino then
        return false, M('estrutura.motivo.nao_e_sua')
    end
    if e.obra then return false, M('estrutura.motivo.obra_em_andamento') end
    return true
end

function custo_reconstrucao(e)
    local t = e and TIPO[e.tipo]
    return t and t.reconstruir and t.reconstruir.custo or {}
end

function iniciar_obra(e, dia)
    e.obra = {fim = n(dia) + TIPO[e.tipo].reconstruir.dias, inicio = n(dia)}
end

-- obras que terminam hoje: lista de estruturas reconstruídas
function obras_do_dia(L, dia)
    local l = {}
    for _, e in ipairs(lista(L)) do
        if e.obra and n(dia) >= e.obra.fim then
            e.obra = nil
            e.estado = 'reconstruida'
            l[#l + 1] = e
        end
    end
    return l
end

-------------------------------------------------------------------------------
-- Efeitos
-------------------------------------------------------------------------------

local function efeitos_de(e)
    local t = TIPO[e.tipo]
    if e.estado == 'reconstruida' and t.reconstruir then return t.reconstruir.efeitos or {} end
    if e.estado == 'dominada' then return t.efeitos or {} end
    return {}
end

-- bônus gerais (mesmas chaves das tecnologias) das estruturas do reino que ele controla de fato
function bonus(L, reino, territorios)
    local b = {}
    for _, e in ipairs(lista(L)) do
        if e.dono == reino and (territorios or {})[e.regiao] == reino then
            for k, v in pairs(efeitos_de(e)) do
                if k ~= 'renda' and k ~= 'defesa_regiao' then b[k] = (b[k] or 0) + v end
            end
        end
    end
    return b
end

-- renda diária extra das estruturas do reino {cat = q}
function renda(L, reino, territorios)
    local r = {}
    for _, e in ipairs(lista(L)) do
        if e.dono == reino and (territorios or {})[e.regiao] == reino then
            for cat, q in pairs(efeitos_de(e).renda or {}) do r[cat] = (r[cat] or 0) + q end
        end
    end
    return r
end

-- defesa extra de uma região (torres, fortalezas) para o dono dela
function defesa_regiao(L, regiao, dono)
    local d = 0
    for _, e in ipairs(na_regiao(L, regiao)) do
        if e.dono == dono and dono then d = d + n(efeitos_de(e).defesa_regiao) end
    end
    return d
end

-- fração da renda de uma região perdida para acampamentos intactos vizinhos (ou na própria região)
function saqueadores(L, regiao)
    local perda = 0
    for _, e in pairs(L or {}) do
        local t = TIPO[e.tipo]
        if t.saqueadores and e.estado == 'intacta' then
            local perto = e.regiao == regiao
            for _, v in ipairs(mapa.VIZINHOS[e.regiao] or {}) do if v == regiao then perto = true end end
            if perto then perda = perda + t.saqueadores end
        end
    end
    return math.min(0.6, perda)
end

-- número de estruturas dominadas/reconstruídas do reino (pontuação "estruturas")
function contar(L, reino)
    local c = 0
    for _, e in pairs(L or {}) do
        if e.dono == reino and (e.estado == 'dominada' or e.estado == 'reconstruida') then
            c = c + (e.estado == 'reconstruida' and 2 or 1)
        end
    end
    return c
end

-------------------------------------------------------------------------------
-- Eventos do mês (MUN-08)
-------------------------------------------------------------------------------

-- estruturas vazias (ou dominadas sem dono) podem ser reocupadas por um bando. Retorna mensagens
function eventos_do_mes(L, rnd)
    local avisos = {}
    for _, e in ipairs(lista(L)) do
        local sem_dono = e.estado == 'vazia' or ((e.estado == 'dominada' or e.estado == 'reconstruida') and not e.dono)
        if sem_dono and rnd() < CHANCE_REOCUPAR then
            local t = TIPO[e.tipo]
            local v = VARIACOES[e.var] or VARIACOES[2]
            e.guardioes = math.max(1, math.floor((t.guardioes[1] + t.guardioes[2]) / 2 * v.mult + 0.5))
            e.forca = e.forca > 0 and e.forca or math.floor(t.forca * v.mult * 10 + 0.5) / 10
            e.estado, e.dono, e.obra = 'intacta', nil, nil
            avisos[#avisos + 1] = M('estrutura.noticia.reocupada', {estrutura = '@estrutura_mapa.tipo.' .. e.tipo,
                                                                   regiao = '@regiao.' .. e.regiao, n = e.guardioes})
        end
    end
    return avisos
end

-------------------------------------------------------------------------------
-- Visão pública
-------------------------------------------------------------------------------

-- revelar = true mostra o artefato escondido (Palantír); senão só os das históricas
function publico(L, revelar)
    local l = {}
    for _, e in ipairs(lista(L)) do
        l[#l + 1] = {id = e.id, tipo = e.tipo, var = e.var, regiao = e.regiao, estado = e.estado, dono = e.dono,
                     guardioes = e.guardioes, forca = e.forca, historica = e.historica,
                     artefato = (not e.oculto or revelar) and e.artefato or nil, oculto = e.oculto and not revelar or nil,
                     obra = e.obra and {fim = e.obra.fim, inicio = e.obra.inicio} or nil}
    end
    return l
end

-- nome da estrutura (chave do catálogo): históricas têm nome próprio; as outras, tipo + variação
function chave_nome(e)
    if e.historica or (e.id == TESOURO_OCULTO.id and not e.oculto) then return 'estrutura_mapa.' .. e.id end
    return 'estrutura_mapa.var.' .. e.tipo .. '.' .. (e.var or 2)
end
