--@ module = true
-- Dicionário complementar do dfint (INT-07, L-07). Puro: recebe e devolve textos; quem lê e grava os arquivos é
-- o df_adaptador.
--
-- O dfint traduz as telas do DF por um dicionário ("original","tradução" por linha, cp850). O mod não sobrescreve
-- esse arquivo sem o jogador pedir: a instalação (comando ou tela "Tradução do DF") faz uma cópia de segurança,
-- aplica as correções e grava, ao lado, o que mudou — remover devolve cada entrada ao valor de antes, sem perder
-- o que o jogador ou o dfint tenham mudado em outras entradas depois.
--
-- Correções:
--   1. entradas do complemento do mod (mod/dfint/complemento_pt.csv, UTF-8): traduções que faltam, erradas ou
--      longas demais, e os nomes dos itens do mod (RAW em inglês, L-08);
--   2. regras automáticas sobre o dicionário do jogador (não copiamos o texto dele para o repositório):
--      espaco    - espaço do começo/fim igual ao original (palavras grudadas ou espaço sobrando)
--      marcas    - marcas de cor [C:x:y:z] quebradas ("[C::7:0:0]", "[C:6;0:0]", "[C\:4\:0]", "[C: 3:0:1]")
--      dois_pontos - "Dono: " que virou "Dono " (o valor gruda no rótulo)

VERSAO = 1
CABECALHO = '# terra-media complemento dfint'

-------------------------------------------------------------------------------
-- CSV do dfint: campos entre aspas, "" = aspas, separador vírgula; campo pode ter quebra de linha
-------------------------------------------------------------------------------

-- devolve a lista de {orig, trad} na ordem do arquivo (linhas que não são entrada são ignoradas)
function ler_csv(dados)
    local out, i, n = {}, 1, #dados
    local function campo()
        if dados:sub(i, i) ~= '"' then return nil end
        local partes, j = {}, i + 1
        while true do
            local q = dados:find('"', j, true)
            if not q then return nil end
            partes[#partes + 1] = dados:sub(j, q - 1)
            if dados:sub(q + 1, q + 1) == '"' then
                partes[#partes + 1] = '"'
                j = q + 2
            else
                i = q + 1
                return table.concat(partes)
            end
        end
    end
    while i <= n do
        local c = dados:sub(i, i)
        if c == '"' then
            local o = campo()
            if not o then break end
            local t
            if dados:sub(i, i) == ',' then
                i = i + 1
                t = campo()
            end
            if t then
                -- terceiro campo opcional (registro do mod): número da ocorrência da chave
                local k = dados:match('^,(%d+)', i)
                out[#out + 1] = {o, t, k and tonumber(k) or nil}
            end
            local fim = dados:find('\n', i, true)
            i = fim and fim + 1 or n + 1
        else
            local fim = dados:find('\n', i, true)   -- comentário ou linha vazia
            i = fim and fim + 1 or n + 1
        end
    end
    return out
end

local function aspas(s) return '"' .. s:gsub('"', '""') .. '"' end

-- com_ocorrencia: grava o terceiro campo (só nos arquivos do mod, nunca no dicionário do dfint)
function escrever_csv(entradas, com_ocorrencia)
    local linhas = {}
    for _, e in ipairs(entradas) do
        local l = aspas(e[1]) .. ',' .. aspas(e[2])
        if com_ocorrencia and e[3] then l = l .. ',' .. e[3] end
        linhas[#linhas + 1] = l
    end
    return table.concat(linhas, '\r\n') .. '\r\n'
end

-------------------------------------------------------------------------------
-- Regras automáticas
-------------------------------------------------------------------------------

local function marcas(s)
    local l = {}
    for m in s:gmatch('%[%u:[^%]]*%]') do l[#l + 1] = m end
    return l
end

-- conserta marcas de cor quebradas; se ainda não baterem com o original e forem tantas quanto, usa as do original
function corrigir_marcas(orig, trad)
    local mo = marcas(orig)
    if #mo == 0 then return trad end
    local t = trad:gsub('\\:', ':')
    t = t:gsub('%[C:+%s*([%d]+)[;:%s]+([%d]+)[;:%s]+([%d]+)%]', '[C:%1:%2:%3]')
    local mt = marcas(t)
    if #mt == #mo then
        local i = 0
        t = t:gsub('%[%u:[^%]]*%]', function() i = i + 1 return mo[i] end)
    end
    return t
end

-- letra/número (ASCII ou acentuada em cp850)
local function letra(c) return c ~= '' and (c:match('%w') ~= nil or c:byte() >= 128) end

-- espaço do começo que falta antes de uma letra (palavra grudada) volta; espaço a mais no começo sai quando o
-- original começa com letra ("wheelbarrow" -> " carrinho de mão" dava espaço duplo), mas fica quando a tradução
-- muda a ordem ("'s " -> " de "); espaço do fim segue o original
function corrigir_espacos(orig, trad)
    if trad:match('^ *$') then return trad end
    local oi, of = orig:match('^( *)'), orig:match('( *)$')
    local ti, miolo, tf = trad:match('^( *)(.-)( *)$')
    if #oi > 0 and #ti == 0 and letra(miolo:sub(1, 1)) then ti = oi
    elseif #oi == 0 and #ti > 0 and letra(orig:sub(1, 1)) and letra(miolo:sub(1, 1)) then ti = '' end
    if #of > 0 and #tf == 0 and letra(miolo:sub(-1)) then tf = of
    elseif #of == 0 and #tf > 0 then tf = '' end
    return ti .. miolo .. tf
end

function corrigir_dois_pontos(orig, trad)
    if orig:match(': *$') and not trad:match(': *$') and not trad:match('^ *$') then
        local miolo, fim = trad:match('^(.-)( *)$')
        return miolo .. ':' .. fim
    end
    return trad
end

-- aplica as regras a uma entrada; devolve a tradução nova e a lista de regras que mudaram algo
function corrigir(orig, trad)
    local regras, t = {}, trad
    local function passo(nome, f)
        local novo = f(orig, t)
        if novo ~= t then regras[#regras + 1] = nome t = novo end
    end
    passo('marcas', corrigir_marcas)
    passo('dois_pontos', corrigir_dois_pontos)
    passo('espaco', corrigir_espacos)
    return t, regras
end

-------------------------------------------------------------------------------
-- Instalar / remover
-------------------------------------------------------------------------------

-- entradas: dicionário atual; complemento: {{orig, trad}} já na codificação do dicionário.
-- Devolve o dicionário novo, o registro para desfazer {{orig, antes|nil}} e um resumo por motivo.
function instalar(entradas, complemento)
    local novo, desfazer, resumo = {}, {}, {complemento = 0, novas = 0}
    local comp = {}
    for _, c in ipairs(complemento) do comp[c[1]] = c[2] end
    -- o dicionário do dfint tem chaves repetidas ("fat", "cat"...): cada entrada é lembrada pela ocorrência
    local vistos, ocorr = {}, {}
    for _, e in ipairs(entradas) do
        local o, t = e[1], e[2]
        ocorr[o] = (ocorr[o] or 0) + 1
        local final = t
        if comp[o] then
            final = comp[o]
            if final ~= t then resumo.complemento = resumo.complemento + 1 end
        else
            local regras
            final, regras = corrigir(o, t)
            for _, r in ipairs(regras) do resumo[r] = (resumo[r] or 0) + 1 end
        end
        if final ~= t then desfazer[#desfazer + 1] = {o, t, ocorr[o]} end
        vistos[o] = true
        novo[#novo + 1] = {o, final, ocorr[o]}
    end
    for _, c in ipairs(complemento) do
        if not vistos[c[1]] then
            vistos[c[1]] = true
            novo[#novo + 1] = {c[1], c[2], 1}
            desfazer[#desfazer + 1] = {c[1], nil, 1}
            resumo.novas = resumo.novas + 1
        end
    end
    return novo, desfazer, resumo
end

-- desfaz pelo registro: entradas alteradas voltam ao valor de antes (só se ainda estiverem como o mod deixou),
-- entradas acrescentadas saem
function remover(entradas, desfazer, instaladas)
    local function chave(o, k) return o .. '\0' .. (k or 1) end
    local antes, acrescentadas = {}, {}
    for _, d in ipairs(desfazer) do
        if d[2] == nil then acrescentadas[d[1]] = true else antes[chave(d[1], d[3])] = d[2] end
    end
    local inst
    if instaladas then
        inst = {}
        for _, e in ipairs(instaladas) do inst[chave(e[1], e[3])] = e[2] end
    end
    local novo, ocorr = {}, {}
    for _, e in ipairs(entradas) do
        local o, t = e[1], e[2]
        ocorr[o] = (ocorr[o] or 0) + 1
        local c = chave(o, ocorr[o])
        local mexida = inst == nil or inst[c] == nil or inst[c] == t
        if acrescentadas[o] and mexida then
            -- sai
        elseif antes[c] ~= nil and mexida then
            novo[#novo + 1] = {o, antes[c]}
        else
            novo[#novo + 1] = {o, t}
        end
    end
    return novo
end

-- registro de desfazer: CSV com cabeçalho; entrada acrescentada = tradução vazia marcada por "+"
function escrever_registro(desfazer, info)
    local linhas = {CABECALHO .. ' v' .. VERSAO .. ' ' .. (info or '')}
    for _, d in ipairs(desfazer) do
        if d[2] == nil then linhas[#linhas + 1] = '+' .. aspas(d[1])
        else linhas[#linhas + 1] = aspas(d[1]) .. ',' .. aspas(d[2]) .. (d[3] and (',' .. d[3]) or '') end
    end
    return table.concat(linhas, '\r\n') .. '\r\n'
end

function ler_registro(dados)
    if not dados or dados:sub(1, #CABECALHO) ~= CABECALHO then return nil end
    local out = ler_csv(dados)
    -- acrescentadas: linhas '+"orig"'
    for linha in dados:gmatch('[^\n]+') do
        if linha:sub(1, 2) == '+"' then
            local e = ler_csv(linha:gsub('\r$', ''):sub(2) .. ',""')[1]
            if e then out[#out + 1] = {e[1], nil} end
        end
    end
    local info = dados:match('^' .. CABECALHO:gsub('%p', '%%%0') .. ' v%d+ ([^\r\n]*)')
    return out, info
end
