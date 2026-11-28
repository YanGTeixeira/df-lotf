--@ module = true
-- Tropas próprias de cada reino (RAC-10, v0.12). PURO: só dados e regras.
--
-- Cada reino tem uma tropa de linha (sempre disponível) e uma tropa de ELITE liberada por uma tecnologia do povo
-- (ex.: Guarda da Cidadela). A tropa diz como o soldado aparece na batalha dentro do DF (raça, arma, armadura,
-- habilidade) e dá um bônus de força à elite — o mesmo para humano e IA:
--   - IA: os soldados do modelo recebem o tipo (a elite é a fração ELITE_FRACAO mais forte) e o kit do tipo;
--   - humano: os soldados são as unidades de verdade, com o equipamento que levam; os melhores (mesma fração)
--     viram elite quando a tecnologia está feita. No DF do defensor eles aparecem com o kit REAL (ou o do tipo,
--     se não levam nada).
-- Kit: {tipo = item_type do DF, sub = subtipo (token), mat = material (token), modo = 'arma'|'veste'|'municao'}

ELITE_FRACAO = 0.3
BONUS_ELITE = 0.15                 -- força +15% (soma com o bônus de tecnologia da batalha)

local FERRO, BRONZE, COURO = 'INORGANIC:IRON', 'INORGANIC:BRONZE', 'CREATURE:COW:LEATHER'

-- v0.13: as tropas usam os equipamentos do mod (ITE-02); `reserva` = item do DF em mundos sem os RAWs do mod
local FERRO_NEGRO = 'INORGANIC:TM_FERRO_NEGRO'
local function arma(sub, mat, reserva) return {tipo = 'WEAPON', sub = sub, mat = mat or FERRO, modo = 'arma', reserva = reserva} end
local function veste(tipo, sub, mat, reserva) return {tipo = tipo, sub = sub, mat = mat or FERRO, modo = 'veste', reserva = reserva} end
local function escudo(mat) return {tipo = 'SHIELD', sub = 'ITEM_SHIELD_SHIELD', mat = mat or FERRO, modo = 'arma'} end

TIPOS = {
    erebor = {
        {id = 'guerreiro', habilidade = 'AXE', nivel = 6, kit = {
            arma('ITEM_WEAPON_TM_MACHADO_ANAO', nil, 'ITEM_WEAPON_AXE_BATTLE'), veste('ARMOR', 'ITEM_ARMOR_MAIL_SHIRT'), veste('HELM', 'ITEM_HELM_HELM'),
            escudo()}},
        {id = 'guarda_de_ferro', tecnologia = 'forja_ana', elite = true, habilidade = 'HAMMER', nivel = 10, kit = {
            arma('ITEM_WEAPON_HAMMER_WAR'), veste('ARMOR', 'ITEM_ARMOR_BREASTPLATE'), veste('HELM', 'ITEM_HELM_HELM'),
            veste('PANTS', 'ITEM_PANTS_GREAVES'), escudo()}},
    },
    gondor = {
        {id = 'soldado', habilidade = 'SPEAR', nivel = 6, kit = {
            arma('ITEM_WEAPON_SPEAR'), veste('ARMOR', 'ITEM_ARMOR_MAIL_SHIRT'), veste('HELM', 'ITEM_HELM_HELM'),
            escudo()}},
        {id = 'guarda_da_cidadela', tecnologia = 'guarda_da_cidadela', elite = true, habilidade = 'SWORD', nivel = 10,
         kit = {arma('ITEM_WEAPON_SWORD_LONG'), veste('ARMOR', 'ITEM_ARMOR_TM_COURACA_GONDOR', nil, 'ITEM_ARMOR_BREASTPLATE'),
                veste('HELM', 'ITEM_HELM_TM_ELMO_ROHAN', nil, 'ITEM_HELM_HELM'),
                veste('PANTS', 'ITEM_PANTS_GREAVES'), escudo()}},
    },
    lothlorien = {
        {id = 'sentinela', habilidade = 'SPEAR', nivel = 6, kit = {
            arma('ITEM_WEAPON_SPEAR', BRONZE), veste('ARMOR', 'ITEM_ARMOR_LEATHER', COURO),
            veste('HELM', 'ITEM_HELM_CAP', COURO)}},
        {id = 'arqueiro_de_lorien', tecnologia = 'arcos_elficos', elite = true, habilidade = 'BOW', nivel = 10, kit = {
            arma('ITEM_WEAPON_TM_ARCO_ELFICO', BRONZE, 'ITEM_WEAPON_BOW'), {tipo = 'AMMO', sub = 'ITEM_AMMO_ARROWS', mat = BRONZE, modo = 'municao',
                                               pilha = 25},
            veste('ARMOR', 'ITEM_ARMOR_MAIL_SHIRT', BRONZE), veste('HELM', 'ITEM_HELM_HELM', BRONZE)}},
    },
    mordor = {
        {id = 'orc', habilidade = 'SWORD', nivel = 5, kit = {
            arma('ITEM_WEAPON_TM_CIMITARRA_ORC', nil, 'ITEM_WEAPON_SCIMITAR'), veste('ARMOR', 'ITEM_ARMOR_LEATHER', COURO), veste('HELM', 'ITEM_HELM_CAP', COURO),
            {tipo = 'SHIELD', sub = 'ITEM_SHIELD_BUCKLER', mat = FERRO, modo = 'arma'}}},
        {id = 'uruk_hai', tecnologia = 'forja_negra', elite = true, habilidade = 'SWORD', nivel = 10, kit = {
            arma('ITEM_WEAPON_TM_CIMITARRA_ORC', FERRO_NEGRO, 'ITEM_WEAPON_SCIMITAR'), veste('ARMOR', 'ITEM_ARMOR_MAIL_SHIRT'), veste('HELM', 'ITEM_HELM_HELM'),
            veste('PANTS', 'ITEM_PANTS_GREAVES'), escudo()}},
    },
}

-- raça do DF de cada reino (a primeira que existir nos RAWs do mundo)
RACAS = {erebor = {'DWARF'}, gondor = {'HUMAN'}, lothlorien = {'ELF'}, mordor = {'ORC', 'GOBLIN'}}

function tipos(reino) return TIPOS[reino] or {} end

function obter(reino, id)
    for _, t in ipairs(tipos(reino)) do if t.id == id then return t end end
end

function linha(reino) return tipos(reino)[1] end

-- feitas: mapa {id_tecnologia = dia} (estado de tecnologias) ou lista de ids
local function feita(feitas, id)
    if type(feitas) ~= 'table' then return false end
    if feitas[id] then return true end
    for _, f in ipairs(feitas) do if f == id then return true end end
    return false
end

-- tropa de elite do reino, se a tecnologia dela foi feita
function elite_liberada(reino, feitas)
    for _, t in ipairs(tipos(reino)) do
        if t.elite and feita(feitas, t.tecnologia) then return t end
    end
end

-- lista para a tela: {{tipo, liberada}}
function situacao(reino, feitas)
    local el = elite_liberada(reino, feitas)
    local l = {}
    for _, t in ipairs(tipos(reino)) do l[#l + 1] = {tipo = t, liberada = (not t.elite) or el == t} end
    return l
end

-- classifica as tropas de um exército (lista {forca, ...}) e devolve uma CÓPIA com `tipo` e a força da elite já
-- ajustada. Os mais fortes viram elite (ELITE_FRACAO, arredondado para baixo) se a tecnologia estiver feita.
function classificar(reino, tropas, feitas)
    local lin, el = linha(reino), elite_liberada(reino, feitas)
    local ordem = {}
    for i, s in ipairs(tropas or {}) do ordem[i] = i end
    table.sort(ordem, function(a, b)
        local fa, fb = tonumber(tropas[a].forca) or 0, tonumber(tropas[b].forca) or 0
        if fa ~= fb then return fa > fb end
        return a < b
    end)
    local n_elite = el and math.floor(#ordem * ELITE_FRACAO) or 0
    local res = {}
    for pos, i in ipairs(ordem) do
        local s = {}
        for k, v in pairs(tropas[i]) do s[k] = v end
        if pos <= n_elite then
            s.tipo = el.id
            s.forca = math.floor((tonumber(s.forca) or 0) * (1 + BONUS_ELITE) * 10 + 0.5) / 10
        else
            s.tipo = s.tipo or (lin and lin.id)
        end
        res[i] = s
    end
    return res
end

-- kit do soldado no DF: o real, se ele leva arma ou armadura; senão o do tipo
function kit(reino, soldado)
    if type(soldado.kit) == 'table' and #soldado.kit > 0 then return soldado.kit end
    local t = obter(reino, soldado.tipo) or linha(reino)
    return t and t.kit or {}
end

-- habilidade do soldado no DF: {token, nivel}. Humano: a habilidade real lida do DF; IA: a do tipo, com o nível
-- puxado pela força (soldado da IA mais forte = mais treinado)
function habilidade(reino, soldado)
    if type(soldado.hab) == 'table' and soldado.hab.token then
        return {token = soldado.hab.token, nivel = math.max(0, math.min(20, tonumber(soldado.hab.nivel) or 0))}
    end
    local t = obter(reino, soldado.tipo) or linha(reino) or {habilidade = 'WRESTLING', nivel = 3}
    local extra = math.floor(((tonumber(soldado.forca) or 10) - 10) / 4)
    return {token = t.habilidade, nivel = math.max(1, math.min(20, (t.nivel or 3) + extra))}
end
