--@ module = true
-- Rede TCP não bloqueante sobre plugins.luasocket, com contornos dos bugs do plugin:
--  * accept() sem cliente pendente retorna objeto com client_id == 0;
--  * receive('*l') descarta linhas parciais em modo não bloqueante -> lemos byte a byte com buffer próprio;
--  * select() também indica "pronto para escrita", então não serve para saber se há dados.

local socket = require('plugins.luasocket')

MAX_LINHA = 1024 * 1024      -- linha maior que isso derruba a conexão
MAX_BLOB = 1024 * 1024       -- bloco binário maior que isso derruba a conexão
MAX_BYTES_POR_PASSO = 65536  -- limite de leitura por quadro, para não travar o jogo
MAX_SEGUNDOS_POR_PASSO = 0.012
-- Obs.: receive(n) do plugin sempre devolve n bytes, completando com lixo quando chegou menos;
-- por isso só lemos 1 byte por chamada (~0,8 MB/s de CPU).

-- Formato: linhas de texto terminadas em "\n". Uma linha "#BIN <n>" indica que os próximos n bytes
-- são um bloco binário (entregue como {blob = bytes}).

Conexao = defclass(Conexao)
Conexao.ATTRS{sock = DEFAULT_NIL}

function Conexao:init()
    self.buf = ''
    self.blob_falta = nil
    self.viva = true
end

-- lê o que estiver disponível; retorna lista de itens: linhas (string) ou blocos ({blob = bytes})
function Conexao:receber()
    local itens = {}
    if not self.viva then return itens end
    local pedacos = {}
    local inicio = os.clock()
    for i = 1, MAX_BYTES_POR_PASSO do
        local ok, b = pcall(self.sock.receive, self.sock, 1)
        if ok and b then
            pedacos[#pedacos + 1] = b
        else
            if not (not ok and tostring(b):find('block')) then
                -- erro diferente de "sem dados agora" (ou leitura vazia) = conexão encerrada
                self.viva = false
            end
            break
        end
        if i % 256 == 0 and os.clock() - inicio > MAX_SEGUNDOS_POR_PASSO then break end
    end
    if #pedacos > 0 then self.buf = self.buf .. table.concat(pedacos) end
    while true do
        if self.blob_falta then
            if #self.buf < self.blob_falta then break end
            itens[#itens + 1] = {blob = self.buf:sub(1, self.blob_falta)}
            self.buf = self.buf:sub(self.blob_falta + 1)
            self.blob_falta = nil
        else
            local i = self.buf:find('\n', 1, true)
            if not i then break end
            local linha = self.buf:sub(1, i - 1):gsub('\r$', '')
            self.buf = self.buf:sub(i + 1)
            local n = linha:match('^#BIN (%d+)$')
            if n then
                n = tonumber(n)
                if n > MAX_BLOB then self.viva = false break end
                self.blob_falta = n
            else
                itens[#itens + 1] = linha
            end
        end
    end
    if not self.blob_falta and #self.buf > MAX_LINHA then self.viva = false end
    return itens
end

function Conexao:enviar(texto)
    if not self.viva then return false end
    local ok = pcall(self.sock.send, self.sock, texto)
    if not ok then self.viva = false end
    return ok
end

function Conexao:enviar_blob(bytes)
    return self:enviar(('#BIN %d\n'):format(#bytes) .. bytes)
end

function Conexao:fechar()
    if self.sock then pcall(self.sock.close, self.sock) end
    self.viva = false
end

Servidor = defclass(Servidor)
Servidor.ATTRS{porta = DEFAULT_NIL, endereco = '0.0.0.0'}

function Servidor:init()
    self.sock = socket.tcp:bind(self.endereco, self.porta)
    self.sock:setNonblocking()
    self.conexoes = {}    -- [id] = Conexao
    self.proximo_id = 1
end

-- aceita novas conexões; retorna lista de ids novos
function Servidor:aceitar()
    local novos = {}
    for _ = 1, 8 do
        local ok, c = pcall(self.sock.accept, self.sock)
        if not ok or not c or not c.client_id or c.client_id <= 0 then break end
        c:setNonblocking()
        local id = self.proximo_id
        self.proximo_id = id + 1
        self.conexoes[id] = Conexao{sock = c}
        novos[#novos + 1] = id
    end
    return novos
end

function Servidor:enviar(id, texto)
    local c = self.conexoes[id]
    return c and c:enviar(texto) or false
end

function Servidor:enviar_blob(id, bytes)
    local c = self.conexoes[id]
    return c and c:enviar_blob(bytes) or false
end

function Servidor:fechar_conexao(id)
    local c = self.conexoes[id]
    if c then c:fechar() end
    self.conexoes[id] = nil
end

function Servidor:fechar()
    for id in pairs(self.conexoes) do self:fechar_conexao(id) end
    pcall(self.sock.close, self.sock)
end

-- conecta a um servidor (bloqueia até conectar ou falhar). Retorna Conexao ou nil, erro
function conectar(endereco, porta)
    local ok, c = pcall(socket.tcp.connect, socket.tcp, endereco, porta)
    if not ok then return nil, tostring(c):gsub('^.*C%+%+ exception: ', '') end
    c:setNonblocking()
    return Conexao{sock = c}
end

-------------------------------------------------------------------------------
-- Modo offline: a mesma sala, sem rede (MP-02). Conexões em memória com a mesma interface das TCP.
-------------------------------------------------------------------------------

ConexaoLocal = defclass(ConexaoLocal)

function ConexaoLocal:init()
    self.fila = {}
    self.viva = true
    self.par = nil
end

function ConexaoLocal:receber()
    local itens = self.fila
    self.fila = {}
    if self.viva and not (self.par and self.par.viva) then self.viva = false end
    return itens
end

function ConexaoLocal:enviar(texto)
    if not (self.viva and self.par and self.par.viva) then self.viva = false return false end
    for linha in tostring(texto):gmatch('([^\n]*)\n') do table.insert(self.par.fila, linha) end
    return true
end

function ConexaoLocal:enviar_blob(bytes)
    if not (self.viva and self.par and self.par.viva) then return false end
    table.insert(self.par.fila, {blob = bytes})
    return true
end

function ConexaoLocal:fechar()
    self.viva = false
    if self.par then self.par.viva = false end
end

ServidorLocal = defclass(ServidorLocal)

function ServidorLocal:init()
    self.conexoes = {}
    self.proximo_id = 1
    self.pendentes = {}
end

-- o cliente local "conecta": devolve a ponta do cliente; a do servidor entra no próximo aceitar()
function ServidorLocal:conectar()
    local srv, cli = ConexaoLocal{}, ConexaoLocal{}
    srv.par, cli.par = cli, srv
    table.insert(self.pendentes, srv)
    return cli
end

function ServidorLocal:aceitar()
    local novos = {}
    for _, c in ipairs(self.pendentes) do
        local id = self.proximo_id
        self.proximo_id = id + 1
        self.conexoes[id] = c
        novos[#novos + 1] = id
    end
    self.pendentes = {}
    return novos
end

ServidorLocal.enviar = Servidor.enviar
ServidorLocal.enviar_blob = Servidor.enviar_blob
ServidorLocal.fechar_conexao = Servidor.fechar_conexao

function ServidorLocal:fechar()
    for id in pairs(self.conexoes) do self:fechar_conexao(id) end
end

-------------------------------------------------------------------------------
-- HTTP mínimo (v0.16): descobrir o IP público do host num serviço "qual é o meu IP" (texto puro, porta 80).
-- Conectar bloqueia (como conectar()); a resposta é lida nos quadros seguintes com Conexao:receber().
-------------------------------------------------------------------------------

SERVICO_IP = {host = 'api.ipify.org', caminho = '/'}

function http_get(host, caminho)
    local con, err = conectar(host, 80)
    if not con then return nil, err end
    con:enviar(('GET %s HTTP/1.0\r\nHost: %s\r\nConnection: close\r\n\r\n'):format(caminho, host))
    return con
end

-- linhas da resposta HTTP -> corpo (texto depois da linha em branco)
function corpo_http(linhas)
    local corpo, depois = {}, false
    for _, l in ipairs(linhas) do
        if type(l) == 'string' then
            if depois then corpo[#corpo + 1] = l elseif l == '' then depois = true end
        end
    end
    return table.concat(corpo, '\n')
end
