--@ module = true
-- Definição dos reinos jogáveis. Só dados: o balanceamento mora aqui.
-- Modificadores multiplicam os índices estratégicos (1.0 = neutro).
-- Título, povo e descrição vêm da localização (chaves reino.<id>.titulo/.povo/.descricao): r.titulo etc.
-- continuam funcionando, já no idioma atual.

local idioma = reqscript('internal/terra-media/idioma')

REINOS = {
    erebor = {
        id = 'erebor',
        nome = 'Erebor',
        racas = {'DWARF'},
        entidade = 'TM_EREBOR',
        bioma = 'montanha',
        tecnologias = {'mineracao_profunda', 'forja_ana'},
        unidades = {'guarda_de_ferro', 'besteiros'},
        estruturas = {'grande_salao', 'forja'},
        -- complemento da expedição do DF (o "Jogar agora" já traz o básico da entidade)
        expedicao = {
            {tipo = 'BAR', material = 'INORGANIC:IRON', pilha = 10},
            {tipo = 'BAR', material = 'COAL:COKE', pilha = 10},
        },
        modificadores = {mineracao = 1.30, metalurgia = 1.30, equipamento = 1.20, agricultura = 0.90,
                         militar = 1.00, comercio = 1.10, recrutamento = 0.90},
    },
    gondor = {
        id = 'gondor',
        nome = 'Gondor',
        racas = {'HUMAN'},
        entidade = 'TM_GONDOR',
        bioma = 'planicie',
        tecnologias = {'agricultura_de_rio', 'cantaria'},
        unidades = {'guarda_da_cidadela', 'cavaleiros'},
        estruturas = {'muralha', 'torre_de_vigia'},
        expedicao = {
            {tipo = 'WEAPON', subtipo = 'ITEM_WEAPON_SPEAR', material = 'INORGANIC:IRON', n = 2},
            {tipo = 'SHIELD', subtipo = 'ITEM_SHIELD_SHIELD', material = 'INORGANIC:IRON', n = 2},
            {tipo = 'WOOD', material = 'PLANT:OAK:WOOD', n = 10},
        },
        modificadores = {mineracao = 1.00, metalurgia = 1.05, equipamento = 1.05, agricultura = 1.15,
                         militar = 1.10, comercio = 1.15, recrutamento = 1.10},   -- v0.17: militar era 1.25
    },
    lothlorien = {
        id = 'lothlorien',
        nome = 'Lothlórien',
        racas = {'ELF'},
        entidade = 'TM_LOTHLORIEN',
        bioma = 'floresta',
        tecnologias = {'arcos_elficos', 'cordas_de_lorien'},
        unidades = {'arqueiros_de_lorien', 'guardioes_da_floresta'},
        estruturas = {'talan', 'jardim'},
        expedicao = {
            {tipo = 'WEAPON', subtipo = 'ITEM_WEAPON_BOW', material = 'PLANT:OAK:WOOD', n = 2},
            {tipo = 'AMMO', subtipo = 'ITEM_AMMO_ARROWS', material = 'PLANT:OAK:WOOD', pilha = 25, n = 2},
            {tipo = 'WEAPON', subtipo = 'ITEM_WEAPON_AXE_BATTLE', material = 'INORGANIC:IRON', n = 1},
        },
        -- v0.17: comércio 1.05 -> 1.15 (Lórien ficava em último em 4 de 5 cenários do balanceamento)
        modificadores = {mineracao = 0.70, metalurgia = 0.90, equipamento = 1.10, agricultura = 1.30,
                         militar = 1.05, comercio = 1.15, recrutamento = 0.80, floresta = 1.40},
    },
    mordor = {
        id = 'mordor',
        nome = 'Mordor',
        racas = {'GOBLIN', 'ORC'},
        entidade = 'TM_MORDOR',
        bioma = 'terra_maldita',
        nao_come = true,          -- goblins do DF não comem nem bebem (NO_EAT/NO_DRINK): exército sem suprimentos
        tecnologias = {'forja_negra', 'tuneis'},
        unidades = {'uruks', 'lobos_de_guerra'},
        estruturas = {'torre_negra', 'fosso'},
        expedicao = {
            {tipo = 'WEAPON', subtipo = 'ITEM_WEAPON_SCIMITAR', material = 'INORGANIC:IRON', n = 3},
        },
        modificadores = {mineracao = 1.10, metalurgia = 1.10, equipamento = 1.10, agricultura = 0.70,
                         militar = 1.20, comercio = 0.70, recrutamento = 1.40},
    },
}

ORDEM = {'erebor', 'gondor', 'lothlorien', 'mordor'}

-- o DF dá à expedição centenas de fios (P-03); o excesso é retirado ao começar a fortaleza
LIMITES_EXPEDICAO = {THREAD = 30}

local LOCALIZADOS = {titulo = true, povo = true, descricao = true, vantagens = true, desvantagens = true}
for id, r in pairs(REINOS) do
    setmetatable(r, {__index = function(_, k)
        if LOCALIZADOS[k] then return idioma.L('reino.' .. id .. '.' .. k) end
    end})
end

-- itens do complemento da expedição no formato de df_adaptador.criar_itens
function itens_expedicao(id)
    local r, lista = REINOS[id], {}
    for _, e in ipairs(r and r.expedicao or {}) do
        for _ = 1, e.n or 1 do
            lista[#lista + 1] = {tipo = e.tipo, subtipo = e.subtipo, material = e.material, pilha = e.pilha,
                                 chave = e.tipo .. ':' .. tostring(e.subtipo)}
        end
    end
    return lista
end

-- Essenciais: a expedição padrão do DF varia por povo (a élfica vem sem bebida, sementes e picareta). Ao começar
-- a fortaleza, o mod completa até o mínimo. conta = o que df_adaptador.contar_essenciais devolve.
ESSENCIAIS = {
    {conta = 'DRINK', minimo = 60, por_item = 10, sem = {mordor = true},
     item = {tipo = 'BARREL', material = 'PLANT:OAK:WOOD',
             conteudo = {{tipo = 'DRINK', material = 'PLANT:MUSHROOM_HELMET_PLUMP:DRINK', pilha = 10}}}},
    {conta = 'SEEDS', minimo = 20, por_item = 10, sem = {mordor = true},
     item = {tipo = 'SEEDS', material = 'PLANT:MUSHROOM_HELMET_PLUMP:SEED', pilha = 10}},
    {conta = 'PICK', minimo = 2, por_item = 1, sem = {},
     item = {tipo = 'WEAPON', subtipo = 'ITEM_WEAPON_PICK', material = 'INORGANIC:IRON'}},
}

-- itens que faltam para os essenciais, dada a contagem atual da fortaleza
function itens_faltando(id, contagem)
    local lista = {}
    for _, e in ipairs(ESSENCIAIS) do
        if not e.sem[id] then
            local falta = e.minimo - (contagem[e.conta] or 0)
            while falta > 0 do
                local it = {}
                for k, v in pairs(e.item) do it[k] = v end
                it.chave = 'essencial:' .. e.conta
                lista[#lista + 1] = it
                falta = falta - e.por_item
            end
        end
    end
    return lista
end

-- reino de uma entidade do mod (ex.: 'TM_GONDOR' -> 'gondor')
function por_entidade(codigo)
    for _, id in ipairs(ORDEM) do
        if REINOS[id].entidade == codigo then return id end
    end
end

function obter(id)
    return REINOS[id]
end

-- povo que não come nem bebe (goblins do DF): sem consumo de comida/bebida no modelo, nas necessidades e no
-- abastecimento (v0.17: antes a IA de Mordor passava fome e não recebia migrantes). Aceita o id ou a tabela.
function nao_come(reino)
    if type(reino) == 'string' then reino = REINOS[reino] end
    return reino ~= nil and reino.nao_come == true
end

function modificador(reino, chave)
    if not reino then return 1.0 end
    return reino.modificadores[chave] or 1.0
end

-- sugere o reino a partir da raça da civilização do jogador (ex.: 'DWARF' -> erebor)
function sugerir_por_raca(raca)
    for _, id in ipairs(ORDEM) do
        for _, r in ipairs(REINOS[id].racas) do
            if r == raca then return id end
        end
    end
    return nil
end
