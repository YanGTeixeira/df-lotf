-- P-05 (protótipo descartável): online sem servidor pago (D-20).
-- Roda no DF: `lua -f <caminho>` ou copiar para hack/scripts. Não abre portas nem acessa a internet.
--
-- Perguntas:
--   a) o código de convite consegue levar IP:porta ou um túnel conhecido (bore.pub:porta)? ida e volta
--   b) migração de host: a cópia do estado que os clientes guardam permite outro jogador subir a sala,
--      com os jogadores reconectando pelo token SEM que a cópia exponha os tokens?
--   c) o DFHack copia texto para a área de transferência (para o jogador colar o código)?

local sala = reqscript('internal/terra-media/sala')
local P = reqscript('internal/terra-media/protocolo')

local ok_total, falhas = 0, {}
local function teste(nome, fn)
    local ok, err = pcall(fn)
    if ok then ok_total = ok_total + 1 else falhas[#falhas + 1] = nome .. ': ' .. tostring(err) end
end
local function igual(a, b, m) if a ~= b then error(('%s: esperado %s, obtido %s'):format(m or '', tostring(b), tostring(a)), 2) end end

-------------------------------------------------------------------------------
-- a) código de convite: base32 (sem letras ambíguas) de 6 bytes = IPv4 + porta, ou 3 bytes = túnel + porta
-------------------------------------------------------------------------------
local ALFA = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789'   -- 31 símbolos (sem I, L, O, 0, 1)
local TUNEIS = {'bore.pub'}                      -- índice 1.. = hosts de túnel conhecidos

local function para_num(bytes) local n = 0 for _, b in ipairs(bytes) do n = n * 256 + b end return n end
local function codificar(endereco, porta)
    local a, b, c, d = endereco:match('^(%d+)%.(%d+)%.(%d+)%.(%d+)$')
    local n
    if a then
        n = para_num({tonumber(a), tonumber(b), tonumber(c), tonumber(d), porta // 256, porta % 256})
        n = n * 2           -- bit 0 = 0: IP
    else
        local t
        for i, h in ipairs(TUNEIS) do if h == endereco then t = i end end
        assert(t, 'túnel desconhecido')
        n = (para_num({t, porta // 256, porta % 256})) * 2 + 1
    end
    local s = ''
    repeat s = ALFA:sub(n % #ALFA + 1, n % #ALFA + 1) .. s; n = n // #ALFA until n == 0
    return 'TM-' .. s
end
local function decodificar(cod)
    cod = cod:upper():gsub('^TM%-', ''):gsub('[^%w]', '')
    local n = 0
    for ch in cod:gmatch('.') do
        local i = ALFA:find(ch, 1, true); if not i then return nil end
        n = n * #ALFA + (i - 1)
    end
    if n % 2 == 1 then
        n = n // 2
        local porta, t = n % 65536, n // 65536
        return TUNEIS[t], porta
    end
    n = n // 2
    local porta = n % 65536; n = n // 65536
    local ip = {}
    for i = 4, 1, -1 do ip[i] = n % 256; n = n // 256 end
    return table.concat(ip, '.'), porta
end

teste('convite IP ida e volta', function()
    for _, caso in ipairs({{'203.0.113.7', 27016}, {'255.255.255.255', 65535}, {'1.2.3.4', 1}}) do
        local c = codificar(caso[1], caso[2])
        local ip, porta = decodificar(c)
        igual(ip, caso[1], c); igual(porta, caso[2], c)
        assert(#c <= 14, 'código curto: ' .. c)
    end
end)
teste('convite túnel ida e volta', function()
    local c = codificar('bore.pub', 41234)
    local h, porta = decodificar(c:lower())    -- aceita minúsculas
    igual(h, 'bore.pub'); igual(porta, 41234)
end)

-------------------------------------------------------------------------------
-- b) migração de host
-------------------------------------------------------------------------------
local md5 = dfhack.internal.md5

-- cópia que o host manda aos clientes de tempos em tempos: igual ao save, mas tokens só como hash
local function copia_para_clientes(S)
    local c = sala.para_salvar(S)
    for _, j in ipairs(c.jogadores) do j.token_md5 = md5(j.token); j.token = nil end
    return c
end
-- o novo host restaura; o token de cada um é conferido pelo hash e passa a valer de novo
local function restaurar_migrada(copia, config)
    local S = sala.restaurar(copia, config)
    return S
end
local function ola_migrado(S, con, d, agora)
    if type(d.token) == 'string' then
        for _, j in pairs(S.jogadores) do
            if not j.token and j.token_md5 == md5(d.token) then j.token, j.token_md5 = d.token, nil end
        end
    end
    return sala.processar(S, con, {tipo = 'ola', dados = d}, agora)
end

local function msg(tipo, dados) return {tipo = tipo, dados = dados or {}} end
local function tem(saidas, tipo, codigo)
    for _, x in ipairs(saidas) do
        if x.tipo == tipo and (not codigo or x.dados.codigo == codigo) then return x end
    end
end
local function config(segredo)
    local n = 0
    return {mundo_id = 'M1', versao_mod = 'v', segredo_host = segredo, reinos_validos = {'erebor', 'gondor', 'lothlorien', 'mordor'},
            gerar_token = function() n = n + 1 return segredo .. '-tok' .. n end}
end

teste('migração de host', function()
    -- sala original: A (host, erebor), B (gondor), C (mordor)
    local S = sala.nova(config('S1'))
    local tokens = {}
    for i, nome in ipairs({'A', 'B', 'C'}) do
        local r = sala.processar(S, i, msg('ola', {nome = nome, versao_mod = 'v', mundo_id = 'M1', segredo = i == 1 and 'S1' or nil}), 0)
        tokens[nome] = tem(r, 'bem_vindo').dados.token
    end
    for i, r in ipairs({'erebor', 'gondor', 'mordor'}) do
        sala.processar(S, i, msg('escolher_reino', {reino = r}), 0)
        sala.processar(S, i, msg('pronto', {valor = true}), 0)
    end
    sala.processar(S, 1, msg('iniciar'), 0)
    igual(S.fase, 'jogo')
    sala.processar(S, 2, msg('propor', {para = 'erebor', tipo = 'passagem'}), 0)
    sala.processar(S, 3, msg('declarar_guerra', {reino = 'gondor'}), 0)

    -- a cópia que circula não tem tokens
    local copia = copia_para_clientes(S)
    local texto = P.codificar('copia_sala', copia)
    for _, t in pairs(tokens) do assert(not texto:find(t, 1, true), 'token vazou na cópia') end
    local volta = P.decodificar(texto).dados

    -- o host A cai; B vira host com segredo novo
    local S2 = restaurar_migrada(volta, config('S2'))
    igual(S2.fase, 'jogo')
    -- B entra com o próprio token: volta como o mesmo jogador, mesmo reino
    local r = ola_migrado(S2, 10, {nome = 'B', versao_mod = 'v', mundo_id = 'M1', token = tokens.B}, 100)
    local bv = tem(r, 'bem_vindo'); assert(bv, 'B reconectou')
    igual(bv.dados.token, tokens.B)
    igual(S2.jogadores[bv.dados.jogador_id].reino, 'gondor')
    -- alguém sem token não entra numa partida em andamento; token falso também não
    assert(tem(ola_migrado(S2, 11, {nome = 'X', versao_mod = 'v', mundo_id = 'M1'}, 100), 'erro', 'partida_em_andamento'))
    assert(tem(ola_migrado(S2, 12, {nome = 'X', versao_mod = 'v', mundo_id = 'M1', token = 'chute'}, 100), 'erro', 'partida_em_andamento'))
    -- C e o antigo host A também voltam
    assert(tem(ola_migrado(S2, 13, {nome = 'C', versao_mod = 'v', mundo_id = 'M1', token = tokens.C}, 100), 'bem_vindo'))
    local ra = tem(ola_migrado(S2, 14, {nome = 'A', versao_mod = 'v', mundo_id = 'M1', token = tokens.A}, 100), 'bem_vindo')
    igual(S2.jogadores[ra.dados.jogador_id].reino, 'erebor')
    -- diplomacia preservada: a guerra C x B e a proposta de B continuam
    local pub = sala.snapshot(S2).diplomacia
    assert(pub, 'diplomacia no snapshot')
    local antes, depois = P.codificar('d', sala.snapshot(S).diplomacia), P.codificar('d', pub)
    igual(depois, antes, 'diplomacia igual depois da migração')
    -- tamanho da cópia (vai pela rede periodicamente)
    print(('  cópia da sala: %d bytes'):format(#texto))
end)

-------------------------------------------------------------------------------
-- c) área de transferência
-------------------------------------------------------------------------------
teste('área de transferência', function()
    local antes = dfhack.internal.getClipboardTextCp437()
    local cod = codificar('203.0.113.7', 27016)
    assert(dfhack.internal.setClipboardTextCp437(cod) ~= false)
    igual(dfhack.internal.getClipboardTextCp437(), cod)
    if antes then dfhack.internal.setClipboardTextCp437(antes) end   -- devolve o que o jogador tinha
end)

print(('P-05: %d ok, %d falha(s)'):format(ok_total, #falhas))
for _, f in ipairs(falhas) do print('  FALHA ' .. f) end
print('  exemplo de código: ' .. codificar('203.0.113.7', 27016) .. ' / túnel: ' .. codificar('bore.pub', 41234))
