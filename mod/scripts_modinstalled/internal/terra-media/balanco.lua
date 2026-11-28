--@ module = true
-- Balanceamento (v0.17). PURO: roda partidas só com IAs (os 4 reinos pela mesma IA e pelas mesmas regras) com
-- sementes diferentes e resume quem vence, por quê, e como cada povo termina. Usado por
-- `ferramentas/balanceamento.sh` (fora do DF, muitas partidas) e por `terra-media/balanceamento` (dentro do DF)
-- e pelo teste de equilíbrio em `terra-media/testes`.

local sala = reqscript('internal/terra-media/sala')
local partida = reqscript('internal/terra-media/partida')
local regras = reqscript('internal/terra-media/regras')
local simulacao = reqscript('internal/terra-media/simulacao')
local tecnologias = reqscript('internal/terra-media/tecnologias')

REINOS = {'erebor', 'gondor', 'lothlorien', 'mordor'}
SO_TEMPO = {tempo = true, conquista = false, dominacao = false, economica = false, tecnologica = false}

-- uma partida só com IAs até o fim; devolve a sala encerrada
-- ao_passo(S): chamado a cada 28 dias (trajetória)
function partida_ia(opcoes, indice, ao_passo)
    opcoes = opcoes or {}
    local r = {modo = 'lan', anos = opcoes.anos or 10, agressividade = opcoes.agressividade,
               dificuldade = opcoes.dificuldade, eventos = opcoes.eventos, perfil = opcoes.perfil}
    if opcoes.condicoes == 'tempo' then r.condicoes = SO_TEMPO end
    local S = sala.nova{mundo_id = 'B' .. tostring(indice), versao_mod = 'b', reinos_validos = REINOS,
                        gerar_token = function() return 'tk' end, regras = regras.normalizar(r)}
    S.fase = 'jogo'
    S.territorios = partida.territorios_iniciais(S)
    local exec = sala.executor(S, 0, {})
    -- sementes diferentes por partida (o início também muda a semente das estruturas)
    S.est = partida.novo()
    local k = tonumber(indice) or 1
    S.est.semente = (k * 7919 + 13) % 2147483648
    S.est.semente_ev = (k * 104729 + 7) % 2147483648
    local tick = k * 1200
    partida.avancar(S, exec, tick)
    local dias = (S.regras.anos or 10) * simulacao.DIAS_POR_ANO + 5
    tick = tick + dias * partida.TICKS_POR_DIA
    local n = 0
    while S.fase == 'jogo' and n < dias do
        local passo = ao_passo and 28 or 50
        partida.avancar(S, exec, tick, passo)
        n = n + passo
        if ao_passo then ao_passo(S) end
    end
    return S
end

-- números do modelo finitos, não negativos, população inteira e dentro do teto
function modelo_valido(m)
    local function ok(v) return type(v) == 'number' and v == v and v >= 0 and v < 1e12 end
    for _, v in pairs(m.rec or {}) do if not ok(v) then return false end end
    for _, v in pairs(m.pop or {}) do if not ok(v) or v ~= math.floor(v) then return false end end
    return ok(m.tesouro) and (m.pop.total or 0) <= simulacao.POP_MAX
end

local function media(t, n) return n > 0 and t / n or 0 end

-- roda `partidas` partidas e acumula as estatísticas por reino
function rodar(opcoes)
    opcoes = opcoes or {}
    local n = opcoes.partidas or 20
    local inicio = opcoes.inicio or 1
    local res = {opcoes = opcoes, n = n, motivos = {}, dias_fim = 0, por = {}, invalidos = {}}
    for _, id in ipairs(REINOS) do
        res.por[id] = {vitorias = 0, pontos = 0, pop = 0, moral = 0, felicidade = 0, tec = 0, estruturas = 0,
                       regioes = 0, derrotas = 0, riqueza = 0, bat_v = 0, bat_d = 0, posicao = 0, cat = {}}
    end
    for i = inicio, inicio + n - 1 do
        local S = partida_ia(opcoes, i)
        local E = S.est
        local rs = E.resultado or {ranking = E.placar or {}, vencedores = {}, motivo = 'incompleta', dia = E.dia}
        res.motivos[rs.motivo] = (res.motivos[rs.motivo] or 0) + 1
        res.dias_fim = res.dias_fim + (rs.dia or E.dia)
        local nv = #rs.vencedores
        for _, v in ipairs(rs.vencedores) do
            if res.por[v] then res.por[v].vitorias = res.por[v].vitorias + 1 / nv end
        end
        for pos, l in ipairs(rs.ranking or {}) do
            local p = res.por[l.reino]
            if p then
                p.pontos = p.pontos + (l.total or 0)
                p.posicao = p.posicao + pos
                for c, v in pairs(l.categorias or {}) do p.cat[c] = (p.cat[c] or 0) + v end
            end
        end
        for _, id in ipairs(REINOS) do
            local p = res.por[id]
            if partida.derrotado(S, id) then
                p.derrotas = p.derrotas + 1
            else
                local m = E.modelos[id]
                if m then
                    if not modelo_valido(m) then res.invalidos[#res.invalidos + 1] = id .. '#' .. i end
                    local rm = simulacao.resumo(m)
                    p.pop = p.pop + ((rm.populacao or {}).total or 0)
                    p.riqueza = p.riqueza + (tonumber(rm.riqueza) or 0)
                    p.estruturas = p.estruturas + tecnologias.contar_estruturas(m.estruturas)
                end
                local b = E.bem[id] or {}
                p.moral = p.moral + (b.moral or 0)
                p.felicidade = p.felicidade + (b.felicidade or 0)
                p.tec = p.tec + tecnologias.quantas(E.tec[id])
                p.regioes = p.regioes + simulacao.regioes_do_reino(id, S.territorios)
            end
            local st = E.estat[id] or {}
            p.bat_v = p.bat_v + (st.batalhas_v or 0) + (st.defesas_v or 0)
            p.bat_d = p.bat_d + (st.batalhas_d or 0)
        end
    end
    -- médias (dos vivos, para o que só existe enquanto o reino existe)
    for _, id in ipairs(REINOS) do
        local p = res.por[id]
        local vivos = n - p.derrotas
        p.taxa = media(p.vitorias, n)
        p.pontos, p.posicao = media(p.pontos, n), media(p.posicao, n)
        p.bat_v, p.bat_d = media(p.bat_v, n), media(p.bat_d, n)
        for c, v in pairs(p.cat) do p.cat[c] = media(v, n) end
        for _, c in ipairs({'pop', 'moral', 'felicidade', 'tec', 'estruturas', 'regioes', 'riqueza'}) do
            p[c] = media(p[c], vivos)
        end
    end
    res.dias_fim = media(res.dias_fim, n)
    return res
end

-- maior e menor taxa de vitória (para o critério de equilíbrio)
function extremos(res)
    local maior, menor = 0, 1
    for _, id in ipairs(REINOS) do
        local t = res.por[id].taxa
        if t > maior then maior = t end
        if t < menor then menor = t end
    end
    return maior, menor
end

-- linhas de texto do resumo (ferramenta de desenvolvimento: não é texto do jogo)
function relatorio(res)
    local o = res.opcoes
    local l = {}
    l[#l + 1] = ('== %d partidas, %d anos, agressividade %s, condições %s, perfil %s'):format(res.n, o.anos or 10,
        o.agressividade or 'normal', o.condicoes or 'todas', o.perfil or 'equilibrado')
    local ms = {}
    for k, v in pairs(res.motivos) do ms[#ms + 1] = ('%s %d'):format(k, v) end
    table.sort(ms)
    l[#l + 1] = ('   fim: %s; dia médio %.0f'):format(table.concat(ms, ', '), res.dias_fim)
    l[#l + 1] = '   reino       vit%   pts   pos  derr   pop  moral  feliz  tec  estr  reg  riqueza   bat v/d'
    for _, id in ipairs(REINOS) do
        local p = res.por[id]
        l[#l + 1] = ('   %-10s %5.1f %5.1f %5.2f %5d %5.0f %6.0f %6.0f %4.1f %5.1f %4.1f %8.0f %5.1f/%-4.1f'):format(
            id, p.taxa * 100, p.pontos, p.posicao, p.derrotas, p.pop, p.moral, p.felicidade, p.tec, p.estruturas,
            p.regioes, p.riqueza, p.bat_v, p.bat_d)
    end
    local cats = regras.CATEGORIAS
    local cab = {}
    for _, c in ipairs(cats) do cab[#cab + 1] = ('%5s'):format(c:sub(1, 5)) end
    l[#l + 1] = '   pontos por categoria (0-100): ' .. table.concat(cab, ' ')
    for _, id in ipairs(REINOS) do
        local v = {}
        for _, c in ipairs(cats) do v[#v + 1] = ('%5.0f'):format(res.por[id].cat[c] or 0) end
        l[#l + 1] = ('   %-30s %s'):format(id, table.concat(v, ' '))
    end
    if #res.invalidos > 0 then l[#l + 1] = '   MODELOS INVÁLIDOS: ' .. table.concat(res.invalidos, ' ') end
    return l
end

-- linhas com a situação de cada reino a cada ano de uma partida (para entender o ritmo)
function trajetoria(opcoes, indice)
    local l = {}
    local ultimo = -1
    local S = partida_ia(opcoes, indice or 1, function(S)
        local ano = S.est.dia // simulacao.DIAS_POR_ANO
        if ano == ultimo and S.fase == 'jogo' then return end
        ultimo = ano
        local partes = {}
        for _, id in ipairs(REINOS) do
            local m = S.est.modelos[id]
            if partida.derrotado(S, id) or not m then
                partes[#partes + 1] = ('%s: derrotado'):format(id)
            else
                local b = S.est.bem[id] or {}
                partes[#partes + 1] = ('%s pop %d sold %d reg %d tec %d mor %.0f ali %.0f mad %.0f fer %.0f tes %.0f'):format(
                    id:sub(1, 4), m.pop.total, m.pop.soldados or 0, simulacao.regioes_do_reino(id, S.territorios),
                    tecnologias.quantas(S.est.tec[id]), b.moral or 0, m.rec.alimentos or 0, m.rec.madeira or 0,
                    m.rec.ferro or 0, m.tesouro or 0)
            end
        end
        l[#l + 1] = ('dia %4d | %s'):format(S.est.dia, table.concat(partes, ' | '))
    end)
    local rs = S.est.resultado or {}
    l[#l + 1] = ('fim: %s, vencedor %s'):format(tostring(rs.motivo), tostring((rs.vencedores or {})[1]))
    return l
end
