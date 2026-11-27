-- Teste de volume do plugins.luasocket (v0.3.1): send grande e receive em modo não bloqueante.
-- Uso (copiar para dfhack-config/scripts/): tm-rede-teste <bytes> [b|n]   (b = byte a byte, n = receive(1024))
-- Resultado: send de 1 MB ok; receive(1) ~0,8 MB/s de CPU; receive(n) devolve sempre n bytes (lixo no fim);
-- receive("*a") não devolve nada.
local socket = require('plugins.luasocket')
R = {log = {}, modo = ({...})[2]}
_G.TM_REDE_TESTE = R
local function log(s) table.insert(R.log, s) end
local srv = socket.tcp:bind('0.0.0.0', 27099); srv:setNonblocking()
local cli = socket.tcp:connect('127.0.0.1', 27099); cli:setNonblocking()
local acc
for i = 1, 100 do local c = srv:accept(); if c and c.client_id > 0 then acc = c break end end
acc:setNonblocking()
local N = tonumber(({...})[1]) or 4000000
local dados = {}
for i = 1, N // 100 do dados[i] = ('%099d\n'):format(i) end
dados = table.concat(dados)
local t0 = os.clock()
local ok, err = pcall(acc.send, acc, dados)
log(('send %d bytes ok=%s err=%s t=%.3f'):format(#dados, tostring(ok), tostring(err), os.clock() - t0))
local total, frames, pedacos = 0, 0, {}
local function passo()
    frames = frames + 1
    local MODO = R.modo
    if MODO == 'n' then
        for _ = 1, 64 do
            local ok, b = pcall(cli.receive, cli, 1024)
            if ok and b then total = total + #b; pedacos[#pedacos + 1] = b
            else if not ok and not tostring(b):find('block') then log('erro recv: ' .. tostring(b)) end break end
        end
    else
        local t1 = os.clock()
        for _ = 1, 65536 do
            local ok, b = pcall(cli.receive, cli, 1)
            if ok and b then total = total + 1; pedacos[#pedacos + 1] = b else break end
        end
        R.tempo = (R.tempo or 0) + os.clock() - t1
    end
    if total >= #dados or frames > 1500 then
        local junto = table.concat(pedacos)
        log(('tempo lendo %.2f s'):format(R.tempo or 0)); log(('recebido %d de %d em %d quadros; igual=%s'):format(total, #dados, frames, tostring(junto == dados)))
        pcall(cli.close, cli); pcall(acc.close, acc); pcall(srv.close, srv)
        R.fim = true
        return
    end
    dfhack.timeout(1, 'frames', passo)
end
dfhack.timeout(1, 'frames', passo)
