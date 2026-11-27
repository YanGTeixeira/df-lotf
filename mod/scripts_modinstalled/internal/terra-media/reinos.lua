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
        modificadores = {mineracao = 1.30, metalurgia = 1.30, equipamento = 1.20, agricultura = 0.90,
                         militar = 1.00, comercio = 1.10, recrutamento = 0.90},
    },
    gondor = {
        id = 'gondor',
        nome = 'Gondor',
        racas = {'HUMAN'},
        modificadores = {mineracao = 1.00, metalurgia = 1.05, equipamento = 1.05, agricultura = 1.15,
                         militar = 1.25, comercio = 1.15, recrutamento = 1.10},
    },
    lothlorien = {
        id = 'lothlorien',
        nome = 'Lothlórien',
        racas = {'ELF'},
        modificadores = {mineracao = 0.70, metalurgia = 0.90, equipamento = 1.10, agricultura = 1.30,
                         militar = 1.05, comercio = 1.05, recrutamento = 0.80, floresta = 1.40},
    },
    mordor = {
        id = 'mordor',
        nome = 'Mordor',
        racas = {'GOBLIN', 'ORC'},
        modificadores = {mineracao = 1.10, metalurgia = 1.10, equipamento = 1.10, agricultura = 0.70,
                         militar = 1.20, comercio = 0.70, recrutamento = 1.40},
    },
}

ORDEM = {'erebor', 'gondor', 'lothlorien', 'mordor'}

local LOCALIZADOS = {titulo = true, povo = true, descricao = true}
for id, r in pairs(REINOS) do
    setmetatable(r, {__index = function(_, k)
        if LOCALIZADOS[k] then return idioma.L('reino.' .. id .. '.' .. k) end
    end})
end

function obter(id)
    return REINOS[id]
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
