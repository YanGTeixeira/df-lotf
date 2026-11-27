--@ module = true
-- Estado do reino guardado no save. Lógica pura sobre a tabela `estado`;
-- a gravação em si é feita pelo adaptador.

VERSAO = 1
CHAVE = 'terra-media/estado'
MAX_HISTORICO = 24         -- meses guardados
TICKS_POR_MES = 33600      -- 28 dias * 1200

function padrao()
    return {
        versao = VERSAO,
        ativo = true,
        reino = nil,            -- id em reinos.REINOS
        ultimo_censo = nil,     -- resumo mais recente (censo.resumir)
        historico = {},         -- um resumo por mês: {tick=..., data=..., populacao=..., recursos=..., indices=...}
        ultimo_registro_tick = nil,
    }
end

-- mescla o que veio do save com os padrões (para saves de versões antigas do mod)
function normalizar(salvo)
    local e = padrao()
    if type(salvo) == 'table' then
        for k, v in pairs(salvo) do e[k] = v end
    end
    e.historico = e.historico or {}
    e.versao = VERSAO
    return e
end

function escolher_reino(e, id_reino)
    e.reino = id_reino
end

-- registra um censo; entra no histórico se passou um mês desde o último registro
-- retorna true se gravou no histórico
function registrar_censo(e, resumo, tick)
    e.ultimo_censo = resumo
    if e.ultimo_registro_tick and tick - e.ultimo_registro_tick < TICKS_POR_MES then
        return false
    end
    table.insert(e.historico, {
        tick = tick, data = resumo.data, populacao = resumo.populacao,
        recursos = resumo.recursos, indices = resumo.indices,
    })
    while #e.historico > MAX_HISTORICO do table.remove(e.historico, 1) end
    e.ultimo_registro_tick = tick
    return true
end

-- variação de um campo entre o penúltimo e o último registro do histórico
function variacao(e, grupo, campo)
    local n = #e.historico
    if n < 2 then return nil end
    local a, b = e.historico[n - 1][grupo], e.historico[n][grupo]
    if not a or not b or a[campo] == nil or b[campo] == nil then return nil end
    return b[campo] - a[campo]
end
