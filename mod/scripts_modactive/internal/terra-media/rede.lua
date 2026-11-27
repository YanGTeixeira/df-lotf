--@ module = true
-- Rede TCP não bloqueante sobre plugins.luasocket, com contornos dos bugs do plugin:
--  * accept() sem cliente pendente retorna objeto com client_id == 0;
--  * receive('*l') descarta linhas parciais em modo não bloqueante -> lemos byte a byte com buffer próprio;
--  * select() também indica "pronto para escrita", então não serve para saber se há dados.

local socket = require('plugins.luasocket')

MAX_LINHA = 1024 * 1024      -- linha maior que isso derruba a conexão
MAX_BYTES_POR_PASSO = 65536  -- limite de leitura por quadro, para não travar o jogo

Conexao = defclass(Conexao)
Conexao.ATTRS{sock = DEFAULT_NIL}

function Conexao:init()
    self.buf = ''
    self.viva = true
end

-- lê o que estiver disponível; retorna lista de linhas completas
function Conexao:receber()
    local linhas = {}
    if not self.viva then return linhas end
    local pedacos = {}
    for _ = 1, MAX_BYTES_POR_PASSO do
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
    end
    if #pedacos > 0 then self.buf = self.buf .. table.concat(pedacos) end
    while true do
        local i = self.buf:find('\n', 1, true)
        if not i then break end
        linhas[#linhas + 1] = self.buf:sub(1, i - 1):gsub('\r$', '')
        self.buf = self.buf:sub(i + 1)
    end
    if #self.buf > MAX_LINHA then self.viva = false end
    return linhas
end

function Conexao:enviar(texto)
    if not self.viva then return false end
    local ok = pcall(self.sock.send, self.sock, texto)
    if not ok then self.viva = false end
    return ok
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
