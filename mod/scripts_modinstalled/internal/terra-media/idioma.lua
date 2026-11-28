--@ module = true
-- Localização do mod (português = padrão; inglês). PURO, exceto ler/gravar a preferência do jogador.
--
--   L('chave', {param = valor})  -> texto UTF-8 no idioma atual (chave ausente: cai para o PT; ausente
--                                   também no PT: devolve a própria chave, para o erro aparecer na tela)
--   M('chave', {param = valor})  -> mensagem como DADO {k, p}: é o que viaja pela rede e fica salvo
--   ler(msg)                     -> texto de uma mensagem (aceita texto antigo já pronto, por compatibilidade)
--
-- Parâmetros: '{nome}' no texto. Valor string iniciado por '@' é outra chave ('@reino.erebor');
-- valor tabela {k, p} é uma mensagem aninhada; número inteiro sai sem casas decimais.
-- Plural: a entrada do catálogo pode ser {um = '...', varios = '...'}; escolhe por p.n (1 = um).
-- Catálogos: internal/terra-media/idiomas/<id>.lua, tabela TEXTOS = {['chave'] = 'texto'}.

IDIOMAS = {'pt', 'en'}
PADRAO = 'pt'
NOMES = {pt = 'Português', en = 'English'}
ARQUIVO_PREFERENCIAS = 'preferencias.json'

-- o idioma escolhido vale para as duas cópias do mod (mods/ e data/installed_mods/)
local RT = package.loaded['terra-media/idioma'] or {}
package.loaded['terra-media/idioma'] = RT

local catalogos = {}

function catalogo(id)
    if not catalogos[id] then
        local ok, m = pcall(reqscript, 'internal/terra-media/idiomas/' .. id)
        catalogos[id] = ok and m.TEXTOS or {}
    end
    return catalogos[id]
end

function valido(id)
    for _, i in ipairs(IDIOMAS) do if i == id then return true end end
    return false
end

-- preferência gravada (fora do save: vale para todos os mundos)
local function adaptador() return reqscript('internal/terra-media/df_adaptador') end

local function carregar_preferencia()
    RT.carregado = true
    local ok, pref = pcall(function()
        return adaptador().ler_json(adaptador().pasta_estado() .. ARQUIVO_PREFERENCIAS)
    end)
    if ok and type(pref) == 'table' and valido(pref.idioma) then RT.atual = pref.idioma end
end

local function salvar_preferencia()
    pcall(function()
        local a = adaptador()
        local caminho = a.pasta_estado() .. ARQUIVO_PREFERENCIAS
        local pref = a.ler_json(caminho)
        if type(pref) ~= 'table' then pref = {} end
        pref.idioma = RT.atual
        a.gravar_json(caminho, pref)
    end)
end

function atual()
    if not RT.carregado then carregar_preferencia() end
    return RT.atual or PADRAO
end

-- muda o idioma; `sem_salvar` serve aos testes
function definir(id, sem_salvar)
    if not valido(id) then return false end
    RT.atual, RT.carregado = id, true
    if not sem_salvar then salvar_preferencia() end
    return true
end

-- próximo idioma da lista (para um botão que alterna)
function proximo()
    local a = atual()
    for i, id in ipairs(IDIOMAS) do
        if id == a then return IDIOMAS[i % #IDIOMAS + 1] end
    end
    return PADRAO
end

function existe(chave, id)
    return catalogo(id or atual())[chave] ~= nil
end

local formatar

local function valor_parametro(v)
    if type(v) == 'table' and v.k == nil and v[1] ~= nil then
        -- lista de valores (cada um pode ser '@chave' ou mensagem): "a, b, c"
        local l = {}
        for i, x in ipairs(v) do l[i] = valor_parametro(x) end
        return table.concat(l, ', ')
    end
    if type(v) == 'table' then return ler(v) end
    if type(v) == 'string' and v:sub(1, 1) == '@' then return L(v:sub(2)) end
    if type(v) == 'number' and v == math.floor(v) then return ('%d'):format(v) end
    return tostring(v)
end

formatar = function(s, p)
    if not p then return s end
    return (s:gsub('{([%w_]+)}', function(k)
        local v = p[k]
        if v == nil then return '{' .. k .. '}' end
        return valor_parametro(v)
    end))
end

-- texto de uma chave num idioma específico (nil se não existir nele)
function bruto(chave, id)
    return catalogo(id)[chave]
end

function L(chave, p)
    local s = catalogo(atual())[chave]
    if s == nil then s = catalogo(PADRAO)[chave] end
    if s == nil then return tostring(chave) end
    if type(s) == 'table' then s = (p and tonumber(p.n) == 1) and s.um or s.varios end
    return formatar(s, p)
end

function M(chave, p)
    return {k = chave, p = p}
end

function eh_mensagem(v)
    return type(v) == 'table' and type(v.k) == 'string'
end

function ler(msg)
    if eh_mensagem(msg) then return L(msg.k, msg.p) end
    if msg == nil then return '' end
    return tostring(msg)
end

-- parâmetros usados num texto ('{a} e {b}' -> {a=true, b=true}); para os testes de catálogo
function parametros(s)
    local ps = {}
    local function varrer(x) for k in x:gmatch('{([%w_]+)}') do ps[k] = true end end
    if type(s) == 'table' then
        for _, v in pairs(s) do varrer(v) end
    elseif type(s) == 'string' then
        varrer(s)
    end
    return ps
end
