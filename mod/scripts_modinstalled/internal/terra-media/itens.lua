--@ module = true
-- Itens, materiais e artefatos da Terra-média (ITE-01..07, LOC-09, v0.13). PURO: só dados e contas.
--
-- Materiais e equipamentos existem de verdade no DF (RAWs do mod: inorganic_/item_/plant_/reaction_terra_media.txt)
-- e valem na camada estratégica:
--   * força na batalha: a arma e a armadura de cada soldado pesam pelo MATERIAL e pelo TIPO (fator_kit);
--   * valor e riqueza: o DF já dá o valor dos materiais (MATERIAL_VALUE); o modelo da IA usa simulacao.VALOR;
--   * renda regional: certas regiões rendem materiais raros (mithril só em Moria e Erebor, e só com mineração
--     profunda) — o mesmo para humano e IA (ITE-07).
-- Artefatos (ITE-03) são ÚNICOS na partida: o registro (quem tem, onde está) vive no estado da partida
-- (partida.lua) e cada um tem efeitos, história e condição de obtenção. O humano que tem um artefato recebe uma
-- peça obra-prima de verdade na fortaleza (a representação no DF); o efeito vale pela camada estratégica.
-- Nomes: os RAWs ficam em inglês (padrão do DF); as telas do mod usam os catálogos (item.*) — LOC-09.

local function n(x) return tonumber(x) or 0 end

-------------------------------------------------------------------------------
-- Materiais (ITE-01)
-------------------------------------------------------------------------------

-- token = material do DF; categoria = categoria do censo; forca = multiplicador de arma/armadura deste material
-- (ferro = 1); raro = conta para a pontuação de riqueza do reino como tesouro
MATERIAIS = {
    {id = 'mithril', token = 'INORGANIC:MITHRIL', categoria = 'mithril', forca = 1.6, mod = true},
    {id = 'ferro_negro', token = 'INORGANIC:TM_FERRO_NEGRO', categoria = 'ferro', forca = 1.25, mod = true},
    {id = 'prata_fina', token = 'INORGANIC:TM_PRATA_FINA', categoria = 'outros_metais', forca = 0.8, mod = true},
    {id = 'mithril_nativo', token = 'INORGANIC:TM_MITHRIL_NATIVO', categoria = 'minerio', mod = true},
    {id = 'aco', token = 'INORGANIC:STEEL', categoria = 'ferro', forca = 1.3},
    {id = 'ferro', token = 'INORGANIC:IRON', categoria = 'ferro', forca = 1.0},
    {id = 'bronze', token = 'INORGANIC:BRONZE', categoria = 'outros_metais', forca = 0.85},
    {id = 'cobre', token = 'INORGANIC:COPPER', categoria = 'outros_metais', forca = 0.7},
    {id = 'prata', token = 'INORGANIC:SILVER', categoria = 'outros_metais', forca = 0.7},
    {id = 'ouro', token = 'INORGANIC:GOLD', categoria = 'ouro', forca = 0.6},
}
FORCA_PADRAO = 0.75          -- madeira, couro, osso e materiais desconhecidos

MATERIAL, POR_TOKEN = {}, {}
for _, m in ipairs(MATERIAIS) do MATERIAL[m.id] = m POR_TOKEN[m.token] = m end

function material_do_token(token) return POR_TOKEN[token] end

-------------------------------------------------------------------------------
-- Equipamentos (ITE-02)
-------------------------------------------------------------------------------

-- tipo/sub = item do DF; raca = único povo que fabrica; reserva = item vanilla usado em mundos sem os RAWs do mod;
-- bonus = força extra do soldado que usa (soma ao fator do material)
EQUIPAMENTOS = {
    {id = 'espada_elfica', tipo = 'WEAPON', sub = 'ITEM_WEAPON_TM_ESPADA_ELFICA', reserva = 'ITEM_WEAPON_SWORD_LONG',
     raca = 'lothlorien', bonus = 0.10},
    {id = 'arco_elfico', tipo = 'WEAPON', sub = 'ITEM_WEAPON_TM_ARCO_ELFICO', reserva = 'ITEM_WEAPON_BOW',
     raca = 'lothlorien', bonus = 0.15},
    {id = 'machado_anao', tipo = 'WEAPON', sub = 'ITEM_WEAPON_TM_MACHADO_ANAO', reserva = 'ITEM_WEAPON_AXE_BATTLE',
     raca = 'erebor', bonus = 0.12},
    {id = 'couraca_gondor', tipo = 'ARMOR', sub = 'ITEM_ARMOR_TM_COURACA_GONDOR', reserva = 'ITEM_ARMOR_BREASTPLATE',
     raca = 'gondor', bonus = 0.08},
    {id = 'elmo_rohan', tipo = 'HELM', sub = 'ITEM_HELM_TM_ELMO_ROHAN', reserva = 'ITEM_HELM_HELM',
     raca = 'gondor', bonus = 0.05},
    {id = 'cimitarra_orc', tipo = 'WEAPON', sub = 'ITEM_WEAPON_TM_CIMITARRA_ORC', reserva = 'ITEM_WEAPON_SCIMITAR',
     raca = 'mordor', bonus = 0.08},
}
EQUIPAMENTO, POR_SUB = {}, {}
for _, e in ipairs(EQUIPAMENTOS) do EQUIPAMENTO[e.id] = e POR_SUB[e.sub] = e end

function equipamento_do_sub(sub) return POR_SUB[sub] end

function equipamentos_de(reino)
    local l = {}
    for _, e in ipairs(EQUIPAMENTOS) do if e.raca == reino then l[#l + 1] = e end end
    return l
end

-- multiplicador de força de um kit (lista {tipo, sub, mat, modo}): média dos fatores de material das peças de
-- arma (pesa 2) e de veste (pesa 1), mais os bônus dos equipamentos do mod. Kit vazio = 1
function fator_kit(kit)
    if type(kit) ~= 'table' or #kit == 0 then return 1 end
    local soma, peso, extra = 0, 0, 0
    for _, p in ipairs(kit) do
        if type(p) == 'table' and (p.modo == 'arma' or p.modo == 'veste') then
            local m = POR_TOKEN[p.mat]
            local f = m and m.forca or FORCA_PADRAO
            local w = p.modo == 'arma' and 2 or 1
            soma, peso = soma + f * w, peso + w
            local e = POR_SUB[p.sub]
            if e then extra = extra + e.bonus end
        end
    end
    if peso == 0 then return 1 end
    -- ferro (1,0) não muda nada; mithril dá até +60% e madeira/couro tira até 25%
    local f = soma / peso
    return math.floor((1 + (f - 1) * 0.5 + math.min(0.3, extra)) * 100 + 0.5) / 100
end

-------------------------------------------------------------------------------
-- Receitas (ITE-04, ITE-05): categoria, povo e tecnologia
-------------------------------------------------------------------------------

CATEGORIAS = {'forja', 'alquimia', 'agricultura', 'culinaria', 'mineracao', 'construcao'}

-- reacao = token da reação no DF (nil: o que já existe no DF trata — minério fundido, bebida fermentada, obras);
-- tecnologia = libera a receita (tecnologias.lua junta estas reações em RECEITA_TEC); povos = quem tem
RECEITAS = {
    {id = 'ferro_negro', categoria = 'forja', reacao = 'TM_FERRO_NEGRO', tecnologia = 'forja_negra', povos = {'mordor'}},
    {id = 'prata_fina', categoria = 'forja', reacao = 'TM_PRATA_FINA', tecnologia = 'ligas',
     povos = {'gondor', 'lothlorien'}},
    {id = 'forjar_mithril', categoria = 'forja', povos = {'erebor', 'gondor', 'lothlorien', 'mordor'}},
    {id = 'lembas', categoria = 'culinaria', reacao = 'TM_LEMBAS', tecnologia = 'culinaria_de_viagem',
     povos = {'lothlorien'}},
    {id = 'balsamo', categoria = 'alquimia', reacao = 'TM_BALSAMO_ATHELAS', tecnologia = 'alquimia',
     povos = {'erebor', 'gondor', 'lothlorien'}},
    {id = 'athelas', categoria = 'agricultura', povos = {'erebor', 'gondor', 'lothlorien', 'mordor'}},
    {id = 'miruvor', categoria = 'culinaria', povos = {'erebor', 'gondor', 'lothlorien', 'mordor'}},
    {id = 'mithril_nativo', categoria = 'mineracao', tecnologia = 'mineracao_profunda',
     povos = {'erebor', 'gondor', 'lothlorien', 'mordor'}},
    {id = 'reconstrucao', categoria = 'construcao', povos = {'erebor', 'gondor', 'lothlorien', 'mordor'}},
}

-- reações do mod que uma tecnologia libera: {tec = {reacao...}}
function reacoes_por_tecnologia()
    local t = {}
    for _, r in ipairs(RECEITAS) do
        if r.reacao and r.tecnologia then
            t[r.tecnologia] = t[r.tecnologia] or {}
            table.insert(t[r.tecnologia], r.reacao)
        end
    end
    return t
end

function receitas_de(reino)
    local l = {}
    for _, r in ipairs(RECEITAS) do
        for _, p in ipairs(r.povos) do if p == reino then l[#l + 1] = r break end end
    end
    return l
end

-------------------------------------------------------------------------------
-- Distribuição regional (ITE-07)
-------------------------------------------------------------------------------

-- renda diária extra de regiões especiais (soma à renda do terreno). `requer` = tecnologia sem a qual a renda
-- daquele recurso não vem (minas profundas)
RENDA_REGIAO = {
    moria = {{cat = 'mithril', q = 0.03, requer = {'mineracao_profunda', 'tuneis'}}, {cat = 'ferro', q = 0.10}},
    erebor = {{cat = 'mithril', q = 0.01, requer = {'mineracao_profunda', 'tuneis'}}, {cat = 'ouro', q = 0.04},
              {cat = 'gemas', q = 0.03}},
    colinas_ferro = {{cat = 'ferro', q = 0.15}, {cat = 'minerio', q = 0.3}},
    montanhas_sombrias = {{cat = 'gemas', q = 0.02}, {cat = 'outros_metais', q = 0.05}},
    gorgoroth = {{cat = 'ferro', q = 0.08}},
    harad = {{cat = 'ouro', q = 0.03}, {cat = 'gemas', q = 0.02}},
    rhun = {{cat = 'outros_metais', q = 0.08}},
    dol_amroth = {{cat = 'tecido', q = 0.1}},
    lothlorien = {{cat = 'tecido', q = 0.08}},
    fangorn = {{cat = 'madeira', q = 0.5}},
}

local function feita(feitas, lista)
    if not lista then return true end
    for _, id in ipairs(lista) do if (feitas or {})[id] then return true end end
    return false
end

-- renda regional de um conjunto de regiões ({regiao = true} ou lista) para quem pesquisou `feitas`
function renda_regional(regioes, feitas)
    local r = {}
    local function somar(id)
        for _, l in ipairs(RENDA_REGIAO[id] or {}) do
            if feita(feitas, l.requer) then r[l.cat] = (r[l.cat] or 0) + l.q end
        end
    end
    if regioes[1] then for _, id in ipairs(regioes) do somar(id) end
    else for id in pairs(regioes) do somar(id) end end
    return r
end

-- recursos raros de uma região (para a tela do mapa): lista {cat, requer}
function recursos_da_regiao(id)
    return RENDA_REGIAO[id] or {}
end

-------------------------------------------------------------------------------
-- Artefatos únicos (ITE-03)
-------------------------------------------------------------------------------

-- efeitos: as mesmas chaves dos bônus de tecnologia (forca, defesa, moral, felicidade, pesquisa, renda, saude...)
-- especial: corrupcao (Um Anel: felicidade cai a cada mês), visao (Palantír: revela tesouros escondidos e
--   os exércitos inimigos desde a partida), contra = {reino = força extra contra aquele povo}
-- origem: como se obtém — {estrutura = id da estrutura histórica} | {tecnologia = id, reino = povo}
-- reforjar: precisa desta tecnologia para virar artefato (até lá são fragmentos)
-- df: a peça obra-prima criada na fortaleza do humano que o tiver
ARTEFATOS = {
    {id = 'um_anel', efeitos = {forca = 0.10, moral = 6}, especial = {corrupcao = 1, corrupcao_max = 15},
     origem = {estrutura = 'campos_de_lis'}, valor = 60000,
     df = {tipo = 'RING', mat = 'INORGANIC:GOLD'}},
    {id = 'palantir', efeitos = {pesquisa = 0.15, defesa = 0.05}, especial = {visao = true},
     origem = {estrutura = 'amon_sul'}, valor = 40000,
     df = {tipo = 'SMALLGEM', mat = 'INORGANIC:OBSIDIAN'}},
    {id = 'silmaril', efeitos = {felicidade = 8, renda = 0.10}, origem = {estrutura = 'tesouro_oculto'},
     valor = 100000, df = {tipo = 'SMALLGEM', mat = 'INORGANIC:DIAMOND_CLEAR'}},
    {id = 'frasco_galadriel', efeitos = {moral = 8, defesa = 0.05, saude = 10},
     origem = {tecnologia = 'cancoes_de_lorien', reino = 'lothlorien'}, valor = 30000,
     df = {tipo = 'FLASK', mat = 'GLASS_CRYSTAL'}},
    {id = 'anduril', efeitos = {forca = 0.12, moral = 5}, origem = {estrutura = 'fragmentos_narsil'},
     reforjar = 'metalurgia_avancada', valor = 50000,
     df = {tipo = 'WEAPON', sub = 'ITEM_WEAPON_SWORD_LONG', mat = 'INORGANIC:STEEL'}},
    {id = 'glamdring', efeitos = {forca = 0.08}, especial = {contra = {mordor = 0.10}},
     origem = {estrutura = 'covil_trolls'}, valor = 45000,
     df = {tipo = 'WEAPON', sub = 'ITEM_WEAPON_SWORD_LONG', mat = 'INORGANIC:STEEL'}},
}
ARTEFATO = {}
for i, a in ipairs(ARTEFATOS) do a.ordem = i ARTEFATO[a.id] = a end

function artefato(id) return ARTEFATO[id] end

-- artefato guardado numa estrutura histórica
function artefato_da_estrutura(est_id)
    for _, a in ipairs(ARTEFATOS) do if a.origem.estrutura == est_id then return a end end
end

-- artefato concedido por uma tecnologia a um povo
function artefato_da_tecnologia(tec, reino)
    for _, a in ipairs(ARTEFATOS) do
        if a.origem.tecnologia == tec and (not a.origem.reino or a.origem.reino == reino) then return a end
    end
end

-- Registro dos artefatos na partida: {id = {dono, desde (dia), fragmentos = true, onde = estrutura}}
function novo_registro()
    local r = {}
    for _, a in ipairs(ARTEFATOS) do r[a.id] = {onde = a.origem.estrutura} end
    return r
end

function normalizar_registro(r)
    r = type(r) == 'table' and r or novo_registro()
    for _, a in ipairs(ARTEFATOS) do
        if type(r[a.id]) ~= 'table' then r[a.id] = {onde = a.origem.estrutura} end
    end
    return r
end

-- artefatos (ids) que um reino possui (fragmentos não contam como artefato completo)
function do_reino(reg, reino)
    local l = {}
    for _, a in ipairs(ARTEFATOS) do
        local e = (reg or {})[a.id]
        if e and e.dono == reino then l[#l + 1] = a.id end
    end
    return l
end

-- efeitos somados dos artefatos de um reino (dia = hoje, para a corrupção)
function bonus(reg, reino, dia)
    local b = {}
    for _, id in ipairs(do_reino(reg, reino)) do
        local a, e = ARTEFATO[id], reg[id]
        if not e.fragmentos then
            for k, v in pairs(a.efeitos) do b[k] = (b[k] or 0) + v end
            local esp = a.especial or {}
            if esp.corrupcao then
                local meses = math.floor(math.max(0, n(dia) - n(e.desde)) / 28)
                b.felicidade = (b.felicidade or 0) - math.min(esp.corrupcao_max or 99, meses * esp.corrupcao)
            end
            if esp.visao then b.visao = 1 end
        end
    end
    return b
end

-- força extra contra um povo (Glamdring contra os orcs)
function bonus_contra(reg, reino, inimigo)
    local f = 0
    for _, id in ipairs(do_reino(reg, reino)) do
        local esp = ARTEFATO[id].especial or {}
        if esp.contra and not reg[id].fragmentos then f = f + n(esp.contra[inimigo]) end
    end
    return f
end

-- entrega um artefato a um reino. Fragmentos: o reino precisa da tecnologia de reforja (feitas) para completar
function conceder(reg, id, reino, dia, feitas)
    local a, e = ARTEFATO[id], reg[id]
    if not (a and e) or e.dono == reino then return false end
    e.dono, e.desde, e.onde = reino, dia or 0, nil
    e.fragmentos = (a.reforjar and not (feitas or {})[a.reforjar]) and true or nil
    return true
end

-- fragmentos viram artefato quando o dono conclui a tecnologia de reforja. Retorna lista de ids reforjados
function reforjar(reg, reino, feitas)
    local l = {}
    for _, a in ipairs(ARTEFATOS) do
        local e = reg[a.id]
        if e and e.dono == reino and e.fragmentos and a.reforjar and (feitas or {})[a.reforjar] then
            e.fragmentos = nil
            l[#l + 1] = a.id
        end
    end
    return l
end

-- o mais valioso que o reino tem (o que um saqueador leva)
function mais_valioso(reg, reino)
    local melhor
    for _, id in ipairs(do_reino(reg, reino)) do
        if not melhor or ARTEFATO[id].valor > ARTEFATO[melhor].valor then melhor = id end
    end
    return melhor
end

-- pontos para a categoria "artefatos" da pontuação: cada artefato completo vale 3, fragmentos 1
function pontos(reg, reino)
    local p = 0
    for _, id in ipairs(do_reino(reg, reino)) do p = p + (reg[id].fragmentos and 1 or 3) end
    return p
end

-- valor (riqueza) dos artefatos do reino
function valor(reg, reino)
    local v = 0
    for _, id in ipairs(do_reino(reg, reino)) do v = v + (reg[id].fragmentos and ARTEFATO[id].valor / 10 or ARTEFATO[id].valor) end
    return v
end

-- visão pública: {id = {dono, fragmentos, onde (se conhecido)}}; `revelar` mostra onde estão os escondidos
function publico(reg)
    local p = {}
    for _, a in ipairs(ARTEFATOS) do
        local e = (reg or {})[a.id] or {}
        p[a.id] = {dono = e.dono, fragmentos = e.fragmentos, desde = e.desde, onde = e.onde}
    end
    return p
end

-- item obra-prima que representa o artefato no DF (mesmo formato de simulacao.item_de)
function item_df(id)
    local a = ARTEFATO[id]
    if not a then return nil end
    local d = a.df
    return {tipo = d.tipo, subtipo = d.sub, material = d.mat, qualidade = 5, pilha = 1, artefato = id,
            chave = d.tipo .. ':' .. (d.sub or '') .. ':' .. d.mat, valor = a.valor,
            nome = {k = 'artefato.' .. id .. '.nome'}}
end

-------------------------------------------------------------------------------
-- Nomes dos itens do mod nas telas (LOC-09)
-------------------------------------------------------------------------------

COMIDAS = {ITEM_FOOD_TM_LEMBAS = 'lembas'}
FORMAS = {BAR = 'barra', BOULDER = 'pedra'}

-- mensagem com o nome traduzido de um item do mod ({tipo, subtipo, material}); nil = usar o nome do DF.
-- Equipamento do mod: "Espada élfica (mithril)"; barra/pedra de material do mod: "Barra de mithril"
function nome_item(it)
    if type(it) ~= 'table' then return nil end
    if it.artefato and ARTEFATO[it.artefato] then return {k = 'artefato.' .. it.artefato .. '.nome'} end
    local e = it.subtipo and POR_SUB[it.subtipo]
    local m = POR_TOKEN[it.material]
    if e then
        if m then return {k = 'item.nome_equip_mat', p = {equip = '@item.equip.' .. e.id, material = '@item.material.' .. m.id}} end
        return {k = 'item.equip.' .. e.id}
    end
    if it.subtipo and COMIDAS[it.subtipo] then return {k = 'item.comida.' .. COMIDAS[it.subtipo]} end
    if m and m.mod and FORMAS[it.tipo] then
        return {k = 'item.forma.' .. FORMAS[it.tipo], p = {material = '@item.material.' .. m.id}}
    end
end
