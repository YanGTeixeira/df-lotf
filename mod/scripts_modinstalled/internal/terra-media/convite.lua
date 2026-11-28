--@ module = true
-- Código de convite da sala (MP-04, v0.16). PURO.
-- O código leva o endereço público do host + a porta, num texto curto para ditar ou colar:
--   IPv4 + porta          -> TM-XXXX-XXXX-X   (endereço do roteador com a porta aberta, à mão ou por UPnP)
--   túnel conhecido+porta -> TM-XXXX-X        (ex.: bore.pub:41234, o endereço que o túnel gratuito mostra)
-- Alfabeto sem letras ambíguas (sem I, L, O, 0, 1); aceita minúsculas, espaços e hífens. O último símbolo
-- confere o resto (erro de digitação = código inválido, não um endereço errado).
-- Quem entra também pode digitar o endereço direto ("bore.pub:41234", "203.0.113.7:27016", "192.168.0.10").

ALFA = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789'   -- 31 símbolos
local B = #ALFA
PREFIXO = 'TM'
TUNEIS = {'bore.pub'}                      -- índice 1.. = túneis conhecidos (a ordem nunca muda)

local function ipv4(endereco)
    local a, b, c, d = tostring(endereco or ''):match('^(%d+)%.(%d+)%.(%d+)%.(%d+)$')
    if not a then return nil end
    local t = {tonumber(a), tonumber(b), tonumber(c), tonumber(d)}
    for _, x in ipairs(t) do if x > 255 then return nil end end
    return t
end

local function porta_valida(p)
    p = tonumber(p)
    return p and p >= 1 and p <= 65535 and p == math.floor(p) and p or nil
end

local function indice_tunel(endereco)
    endereco = tostring(endereco or ''):lower()
    for i, h in ipairs(TUNEIS) do if h == endereco then return i end end
end

local function soma(simbolos)
    local s = 0
    for i, v in ipairs(simbolos) do s = s + i * (v + 1) end
    return s % B
end

-- endereço privado (rede local): o código não serve para quem está fora da rede
function endereco_privado(endereco)
    local t = ipv4(endereco)
    if not t then return false end
    return t[1] == 10 or t[1] == 127 or (t[1] == 172 and t[2] >= 16 and t[2] <= 31) or (t[1] == 192 and t[2] == 168)
        or (t[1] == 169 and t[2] == 254) or (t[1] == 100 and t[2] >= 64 and t[2] <= 127)   -- CGNAT da operadora
end

-- retorna o código ou nil, motivo ('endereco' | 'porta')
function codificar(endereco, porta)
    porta = porta_valida(porta)
    if not porta then return nil, 'porta' end
    local n
    local ip = ipv4(endereco)
    if ip then
        n = ((((ip[1] * 256 + ip[2]) * 256 + ip[3]) * 256 + ip[4]) * 65536 + porta) * 2
    else
        local t = indice_tunel(endereco)
        if not t then return nil, 'endereco' end
        n = (t * 65536 + porta) * 2 + 1
    end
    local simbolos = {}
    repeat
        table.insert(simbolos, 1, n % B)
        n = n // B
    until n == 0
    simbolos[#simbolos + 1] = soma(simbolos)
    local s = {}
    for i, v in ipairs(simbolos) do
        if i > 1 and (i - 1) % 4 == 0 then s[#s + 1] = '-' end
        s[#s + 1] = ALFA:sub(v + 1, v + 1)
    end
    return PREFIXO .. '-' .. table.concat(s)
end

-- retorna endereco, porta ou nil, motivo ('codigo' | 'conferencia')
function decodificar(codigo)
    local c = tostring(codigo or ''):upper():gsub('[%s%-_]', '')
    c = c:gsub('^' .. PREFIXO, '')
    if #c < 3 or #c > 14 then return nil, 'codigo' end
    local simbolos = {}
    for ch in c:gmatch('.') do
        local i = ALFA:find(ch, 1, true)
        if not i then return nil, 'codigo' end
        simbolos[#simbolos + 1] = i - 1
    end
    local conf = table.remove(simbolos)
    if soma(simbolos) ~= conf then return nil, 'conferencia' end
    local n = 0
    for _, v in ipairs(simbolos) do n = n * B + v end
    if n % 2 == 1 then
        n = n // 2
        local h = TUNEIS[n // 65536]
        local porta = porta_valida(n % 65536)
        if not (h and porta) then return nil, 'codigo' end
        return h, porta
    end
    n = n // 2
    local porta = porta_valida(n % 65536)
    n = n // 65536
    if not porta or n >= 2 ^ 32 then return nil, 'codigo' end
    local ip = {}
    for i = 4, 1, -1 do ip[i] = n % 256; n = n // 256 end
    return table.concat(ip, '.'), porta
end

-- parece um código (e não um endereço)?
function eh_codigo(s)
    s = tostring(s or ''):gsub('^%s+', ''):gsub('%s+$', '')
    if s:upper():match('^' .. PREFIXO .. '%-') then return true end
    return false
end

local function nome_host_valido(h)
    return #h > 0 and #h <= 253 and h:match('^[%w%.%-]+$') ~= nil and not h:match('^[%.%-]') and not h:match('%.%.')
end

-- o que o jogador digitou no campo "código ou endereço": código, "host:porta" ou só "host" (porta padrão).
-- Retorna endereco, porta, eh_codigo ou nil, motivo ('vazio' | 'codigo' | 'conferencia' | 'endereco' | 'porta')
function ler_entrada(s, porta_padrao)
    s = tostring(s or ''):gsub('^%s+', ''):gsub('%s+$', '')
    if #s == 0 then return nil, 'vazio' end
    if eh_codigo(s) then
        local e, p = decodificar(s)
        if not e then return nil, p end
        return e, p, true
    end
    local host, porta = s:match('^([^:]+):(%d+)$')
    if not host then host, porta = s, porta_padrao end
    host = host:lower()
    if not nome_host_valido(host) then return nil, 'endereco' end
    if host:match('^[%d%.]+$') and not ipv4(host) then return nil, 'endereco' end
    porta = porta_valida(porta)
    if not porta then return nil, 'porta' end
    return host, porta, false
end

-- endereço que um túnel mostra ("listening at bore.pub:41234", "bore.pub:41234", "tcp://bore.pub:41234").
-- Retorna host, porta ou nil
function ler_endereco_tunel(s)
    s = tostring(s or '')
    local h, p = s:match('([%w][%w%.%-]*%.[%a]+):(%d+)')
    if not h then h, p = s:match('(%d+%.%d+%.%d+%.%d+):(%d+)') end
    p = porta_valida(p)
    if not (h and p) then return nil end
    return h:lower(), p
end
