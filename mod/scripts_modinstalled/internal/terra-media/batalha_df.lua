--@ module = true
-- Guerra II (v0.12): batalha DENTRO do DF do defensor humano (GUE-07, GUE-08). PURO.
--
-- Quando um exército chega à CAPITAL de um reino humano conectado (a capital é a fortaleza dele), a sala não
-- resolve a batalha: manda ao defensor uma INVASÃO — a lista de soldados do atacante, cada um com raça, tipo de
-- tropa (RAC-10), habilidade e equipamento. O cliente do defensor cria essas unidades na borda do mapa como
-- invasores e o DF faz a batalha. A cada dia o cliente mede o andamento (avaliar) e, ao terminar, devolve o
-- resultado: quais soldados do atacante morreram (pela chave `k` de cada um) e quantos defensores caíram.
-- As baixas do defensor já aconteceram de verdade no DF; as do atacante são aplicadas nas unidades reais dele.
--
-- Cerco (objetivo "sitiar"): os invasores ficam no mapa pelo tempo do cerco; se resistirem até o fim, a
-- capital cai. Nos outros objetivos a batalha dura no máximo LIMITE_DIAS dias.
-- Se o resultado não chegar (defensor saiu, DF fechado), a sala espera até espera_max() e resolve como
-- batalha estratégica (plano B, como na v0.9).

LIMITE_DIAS = 7                  -- duração máxima de um ataque (dias do defensor)
DIAS_CERCO_DF = 28               -- cerco dentro do DF (igual ao cerco estratégico)
FOLGA_ESPERA = 10                -- dias estratégicos além do limite antes do plano B
MAX_INVASORES = 60               -- teto de unidades criadas no DF (desempenho); o resto fica no acampamento
QUEBRA_DEFENSOR = 0.7            -- igual à batalha estratégica

function limite(objetivo)
    return objetivo == 'sitiar' and DIAS_CERCO_DF or LIMITE_DIAS
end

function espera_max(objetivo)
    return limite(objetivo) + FOLGA_ESPERA
end

-- chave estável de cada soldado do exército (os índices mudam quando alguém morre na marcha)
function numerar(tropas)
    local maior = 0
    for _, s in ipairs(tropas or {}) do maior = math.max(maior, tonumber(s.k) or 0) end
    for _, s in ipairs(tropas or {}) do
        if not tonumber(s.k) then maior = maior + 1; s.k = maior end
    end
end

-- monta a invasão que viaja ao defensor. tropas_mod = reqscript tropas (injetado para o módulo ficar puro)
function montar(ex, tropas_mod)
    numerar(ex.tropas)
    local lista = {}
    for i, s in ipairs(ex.tropas) do
        if i > MAX_INVASORES then break end
        local t = tropas_mod.obter(ex.reino, s.tipo) or tropas_mod.linha(ex.reino)
        lista[#lista + 1] = {k = s.k, nome = s.nome, tipo = t and t.id, elite = t and t.elite or nil,
                             habilidade = tropas_mod.habilidade(ex.reino, s), kit = tropas_mod.kit(ex.reino, s)}
    end
    return {exercito = ex.id, reino = ex.reino, alvo = ex.alvo, objetivo = ex.objetivo, recuo = ex.recuo,
            limite = limite(ex.objetivo), racas = tropas_mod.RACAS[ex.reino] or {'HUMAN'}, tropas = lista,
            acampamento = math.max(0, #ex.tropas - #lista)}
end

-- andamento medido no DF do defensor:
--   e = {n (invasores criados), vivos, mortos, dias, defensores (no início), defensores_mortos, recuo, limite}
-- retorna nil (continua) ou {vitoria (do atacante), motivo}
function avaliar(e)
    local n = math.max(0, tonumber(e.n) or 0)
    if n == 0 then return {vitoria = false, motivo = 'sem_invasores'} end
    local vivos = math.max(0, tonumber(e.vivos) or 0)
    local perdidos = n - vivos
    if vivos == 0 then return {vitoria = false, motivo = 'aniquilados'} end
    if perdidos / n >= (tonumber(e.recuo) or 0.5) then return {vitoria = false, motivo = 'recuo'} end
    local d0 = math.max(0, tonumber(e.defensores) or 0)
    local dm = math.max(0, tonumber(e.defensores_mortos) or 0)
    if d0 == 0 or dm / math.max(1, d0) >= QUEBRA_DEFENSOR then return {vitoria = true, motivo = 'defesa_quebrada'} end
    if (tonumber(e.dias) or 0) >= (tonumber(e.limite) or LIMITE_DIAS) then
        -- o atacante segurou o campo até o fim: o defensor não rompeu o cerco
        return {vitoria = true, motivo = 'tempo'}
    end
end

-- valida o resultado que o cliente do defensor manda. Retorna {vitoria, motivo, mortos = {k...}, perdas_d, n}
-- ou nil se não serve
MOTIVOS = {sem_invasores = true, aniquilados = true, recuo = true, defesa_quebrada = true, tempo = true}
function validar_resultado(ex, d)
    if type(d) ~= 'table' or not MOTIVOS[d.motivo] then return nil end
    local chaves = {}
    for _, s in ipairs(ex.tropas or {}) do if s.k then chaves[s.k] = true end end
    local mortos, visto = {}, {}
    for _, k in ipairs(type(d.mortos) == 'table' and d.mortos or {}) do
        k = tonumber(k)
        if k and chaves[k] and not visto[k] then visto[k] = true; mortos[#mortos + 1] = k end
    end
    table.sort(mortos)
    return {vitoria = d.vitoria == true, motivo = d.motivo, mortos = mortos,
            perdas_d = math.max(0, math.min(500, math.floor(tonumber(d.perdas_d) or 0))),
            n = math.max(0, math.floor(tonumber(d.n) or 0)),
            defensores = math.max(0, math.min(1000, math.floor(tonumber(d.defensores) or 0))), dias = math.max(0, math.floor(tonumber(d.dias) or 0))}
end
