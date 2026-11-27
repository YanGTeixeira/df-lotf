--@ module = true
-- Conversão de texto UTF-8 (como escrevemos o código) para a codificação da fonte do DF.
-- Sem dfint a fonte é CP437 (sem ã/õ e maiúsculas acentuadas); com dfint em PT a fonte é CP850.
-- Funções puras, exceto detectar_codificacao().

local CP437 = {
    ['á']=160, ['à']=133, ['â']=131, ['ä']=132, ['é']=130, ['ê']=136, ['è']=138, ['í']=161, ['ì']=141,
    ['î']=140, ['ó']=162, ['ô']=147, ['ò']=149, ['ö']=148, ['ú']=163, ['ù']=151, ['û']=150, ['ü']=129,
    ['ç']=135, ['ñ']=164, ['Ç']=128, ['É']=144, ['Ü']=154, ['Ñ']=165, ['Ä']=142, ['Ö']=153,
}
local CP850 = {}
for k, v in pairs(CP437) do CP850[k] = v end
for k, v in pairs({['ã']=198, ['õ']=228, ['Á']=181, ['Â']=182, ['À']=183, ['Ã']=199, ['Ê']=210, ['Í']=214,
                   ['Ó']=224, ['Ô']=226, ['Õ']=229, ['Ú']=233}) do CP850[k] = v end

-- quando o caractere não existe na fonte: tira o acento
local SEM_ACENTO = {
    ['ã']='a', ['õ']='o', ['Á']='A', ['Â']='A', ['À']='A', ['Ã']='A', ['Ê']='E', ['Í']='I', ['Ó']='O',
    ['Ô']='O', ['Õ']='O', ['Ú']='U', ['–']='-', ['—']='-', ['“']='"', ['”']='"', ['‘']="'", ['’']="'",
    ['…']='...', ['•']='*',
}

TABELAS = {cp437 = CP437, cp850 = CP850}

-- converte uma string UTF-8 para bytes da codificação indicada ('cp437' ou 'cp850')
function converter(s, codificacao)
    local tabela = TABELAS[codificacao] or CP437
    local saida = {}
    for ch in s:gmatch('[%z\1-\127\194-\244][\128-\191]*') do
        if #ch == 1 then
            saida[#saida + 1] = ch
        elseif tabela[ch] then
            saida[#saida + 1] = string.char(tabela[ch])
        elseif SEM_ACENTO[ch] then
            saida[#saida + 1] = SEM_ACENTO[ch]
        else
            saida[#saida + 1] = '?'
        end
    end
    return table.concat(saida)
end

-- detecta se o dfint está ativo e qual codificação ele usa
function detectar_codificacao()
    local fs = dfhack.filesystem
    if not (fs.exists('dfhooks_dfint.dll') and fs.exists('dfint-data/encoding.toml')) then
        return 'cp437'
    end
    local f = io.open('dfint-data/encoding.toml', 'r')
    if not f then return 'cp437' end
    local conteudo = f:read('*a')
    f:close()
    local enc = conteudo:match('encoding%s*=%s*"([%w%-]+)"')
    if enc and TABELAS[enc:lower()] then return enc:lower() end
    return 'cp437'
end

local cache_codificacao
-- t('Ração') -> string pronta para exibir no DF
function t(s)
    cache_codificacao = cache_codificacao or detectar_codificacao()
    return converter(s, cache_codificacao)
end

-- formata número com separador de milhar: 12345 -> 12.345
function numero(n)
    local s = tostring(math.floor(n + 0.5))
    local neg = s:sub(1, 1) == '-'
    if neg then s = s:sub(2) end
    s = s:reverse():gsub('(%d%d%d)', '%1.'):reverse():gsub('^%.', '')
    return (neg and '-' or '') .. s
end
