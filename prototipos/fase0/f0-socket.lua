-- Fase 0: servidor TCP não bloqueante dentro do DF, acionado por timer de frames.
-- Contorna bugs do plugins.luasocket: accept() retorna id 0 sem cliente;
-- receive('*l') perde linhas parciais em modo não bloqueante.
local socket = require('plugins.luasocket')
local args = {...}
G_F0 = G_F0 or {}

local function ler_disponivel(c)
    -- lê byte a byte até "would block"; retorna false se a conexão caiu
    for _ = 1, 65536 do
        local ok, b = pcall(function() return c.sock:receive(1) end)
        if ok and b then
            c.buf = c.buf .. b
        else
            local msg = tostring(b)
            if not G_F0.erros_vistos[msg] then
                G_F0.erros_vistos[msg] = true
                table.insert(G_F0.log, 'erro receive: ' .. msg)
            end
            if msg:find('block') then return true end
            return false
        end
    end
    return true
end

local function proximas_linhas(c)
    local linhas = {}
    while true do
        local i = c.buf:find('\n', 1, true)
        if not i then break end
        table.insert(linhas, c.buf:sub(1, i - 1))
        c.buf = c.buf:sub(i + 1)
    end
    return linhas
end

if args[1] == 'stop' then
    G_F0.ativo = false
    for _, c in ipairs(G_F0.clientes or {}) do pcall(function() c.sock:close() end) end
    if G_F0.srv then pcall(function() G_F0.srv:close() end) end
    G_F0 = {}
    print('parado'); return
end
if args[1] == 'status' then
    print('ativo', G_F0.ativo, 'frames', G_F0.frames, 'clientes', #(G_F0.clientes or {}))
    print(table.concat(G_F0.log or {}, '\n'))
    return
end
local porta = tonumber(args[1]) or 27015
G_F0.srv = socket.tcp:bind('0.0.0.0', porta)
G_F0.srv:setNonblocking()
G_F0.clientes, G_F0.log, G_F0.frames, G_F0.ativo, G_F0.erros_vistos = {}, {}, 0, true, {}
local function loop()
    if not G_F0.ativo then return end
    G_F0.frames = G_F0.frames + 1
    local c = G_F0.srv:accept()
    if c and c.client_id and c.client_id > 0 then
        c:setNonblocking()
        local con = {sock = c, buf = ''}
        table.insert(G_F0.clientes, con)
        table.insert(G_F0.log, 'conectou #' .. c.client_id)
        c:send('{"tipo":"ola","df":"' .. dfhack.getDFVersion() .. '"}\n')
    end
    for i = #G_F0.clientes, 1, -1 do
        local con = G_F0.clientes[i]
        local vivo = ler_disponivel(con)
        for _, linha in ipairs(proximas_linhas(con)) do
            table.insert(G_F0.log, 'recebeu: ' .. linha)
            con.sock:send('eco:' .. linha .. '\n')
        end
        if not vivo then
            table.insert(G_F0.log, 'desconectou')
            pcall(function() con.sock:close() end)
            table.remove(G_F0.clientes, i)
        end
    end
    dfhack.timeout(1, 'frames', loop)
end
loop()
print('servidor na porta ' .. porta)
