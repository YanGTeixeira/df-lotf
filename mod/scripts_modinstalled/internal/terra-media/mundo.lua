--@ module = true
-- Mundo compartilhado: o host escolhe uma pasta de mundo (recém-gerado, com world.dat) e os outros jogadores
-- baixam uma cópia pela sala. PURO: o acesso a arquivos vem de fora (fs = adaptador.sistema_arquivos()).
--
-- fs = {listar(pasta) -> nomes, tamanho(caminho), existe(caminho), criar_pasta(caminho), renomear(de, para),
--       ler(caminho, offset, n) -> bytes, gravar(caminho, bytes, truncar) -> ok}

TAMANHO_PARTE = 32 * 1024        -- bytes por pedido (pequeno: o envio do plugin não trata envio parcial)
JANELA_PEDIDOS = 2               -- pedidos em voo por vez
MAX_TOTAL = 512 * 1024 * 1024
ARQUIVO_MUNDO = 'world.dat'      -- só pastas de mundo recém-gerado têm este arquivo (saves de fortaleza têm world.sav)
SUFIXO_PARCIAL = '.parcial'

local M = reqscript('internal/terra-media/idioma').M   -- erros são mensagens (chave + parâmetros)

-- nome seguro de arquivo/pasta (sem caminhos)
function nome_seguro(n)
    return type(n) == 'string' and #n > 0 and #n <= 120 and not n:find('[/\\:]') and n ~= '.' and n ~= '..'
        and not n:find('%.%.') and not n:find('[%c]')
end

local function ignorar(nome)
    return nome:find('^dfhack%-') ~= nil   -- dados do DFHack da máquina do host
end

function eh_mundo(fs, pasta)
    return fs.existe(pasta .. '/' .. ARQUIVO_MUNDO)
end

-- lista de pastas de mundo compartilháveis em `base` (pasta save/)
function mundos_disponiveis(fs, base, pastas)
    local lista = {}
    for _, p in ipairs(pastas) do
        if eh_mundo(fs, base .. p) then lista[#lista + 1] = p end
    end
    return lista
end

-- manifesto de uma pasta de mundo: {pasta, arquivos = {{nome, tamanho}}, total}. world.dat vai por último.
function manifesto(fs, base, pasta)
    local dir = base .. pasta
    if not eh_mundo(fs, dir) then return nil, M('erro.pasta_sem_mundo') end
    local arquivos, total, mundo = {}, 0, nil
    for _, nome in ipairs(fs.listar(dir)) do
        if not ignorar(nome) then
            local t = fs.tamanho(dir .. '/' .. nome) or 0
            local a = {nome = nome, tamanho = t}
            if nome == ARQUIVO_MUNDO then mundo = a else arquivos[#arquivos + 1] = a end
            total = total + t
        end
    end
    arquivos[#arquivos + 1] = mundo
    if total > MAX_TOTAL then return nil, M('erro.mundo_grande') end
    return {pasta = pasta, arquivos = arquivos, total = total}
end

function manifesto_valido(m)
    if type(m) ~= 'table' or not nome_seguro(m.pasta) or type(m.arquivos) ~= 'table' then return false end
    if type(m.total) ~= 'number' or m.total < 0 or m.total > MAX_TOTAL then return false end
    for _, a in ipairs(m.arquivos) do
        if not nome_seguro(a.nome) or type(a.tamanho) ~= 'number' or a.tamanho < 0 then return false end
    end
    return true
end

-- a pasta tem todos os arquivos do manifesto com o tamanho certo?
function confere(fs, dir, m)
    for _, a in ipairs(m.arquivos) do
        if fs.tamanho(dir .. '/' .. a.nome) ~= a.tamanho then return false end
    end
    return true
end

-- onde guardar o mundo nesta máquina: a pasta de mesmo nome se já for este mundo; senão um nome livre.
-- Nunca sobrescreve pastas existentes. Retorna nome_da_pasta, ja_tem
-- (ignorar_original: só para testes, quando o host baixa o próprio mundo)
function destino(fs, base, m, ignorar_original)
    if not ignorar_original and fs.existe(base .. m.pasta) and confere(fs, base .. m.pasta, m) then
        return m.pasta, true
    end
    local i = 1
    while true do
        local nome = m.pasta .. (i == 1 and '-tm' or ('-tm' .. i))
        local dir = base .. nome
        -- download interrompido anteriormente: pasta nossa sem world.dat -> reaproveita
        if not fs.existe(dir) or (fs.existe(dir .. '/.terra-media') and not fs.existe(dir .. '/' .. ARQUIVO_MUNDO)) then
            return nome, false
        end
        if confere(fs, dir, m) then return nome, true end
        i = i + 1
    end
end

-- trecho pedido pelo cliente (só arquivos do manifesto, por índice)
function ler_parte(fs, base, m, indice, offset)
    local a = m.arquivos[indice]
    if not a or type(offset) ~= 'number' or offset < 0 or offset > a.tamanho then return nil end
    local n = math.min(TAMANHO_PARTE, a.tamanho - offset)
    return fs.ler(base .. m.pasta .. '/' .. a.nome, offset, n)
end

-------------------------------------------------------------------------------
-- Download (lado do cliente)
-------------------------------------------------------------------------------

-- dl = novo_download(fs, base, m, pasta_destino)
function novo_download(fs, base, m, pasta)
    local dir = base .. pasta
    fs.criar_pasta(dir)
    fs.gravar(dir .. '/.terra-media', 'download do mundo da sala\n', true)  -- marca a pasta como nossa
    return {fs = fs, dir = dir, pasta = pasta, m = m, indice = 1, offset = 0, recebidos = 0,
            pendentes = {}, concluido = false, erro = nil}
end

local function caminho_local(dl, a)
    local nome = a.nome == ARQUIVO_MUNDO and (a.nome .. SUFIXO_PARCIAL) or a.nome
    return dl.dir .. '/' .. nome
end

-- próximos pedidos a enviar ({arquivo, offset}), respeitando a janela
function proximos_pedidos(dl)
    local lista = {}
    while #dl.pendentes < JANELA_PEDIDOS and dl.indice <= #dl.m.arquivos do
        local a = dl.m.arquivos[dl.indice]
        local p = {arquivo = dl.indice, offset = dl.offset}
        table.insert(dl.pendentes, p)
        lista[#lista + 1] = p
        dl.offset = dl.offset + TAMANHO_PARTE
        if dl.offset >= a.tamanho then dl.indice, dl.offset = dl.indice + 1, 0 end
    end
    return lista
end

-- recebeu um trecho; retorna true quando o download termina
function receber_parte(dl, d, bytes)
    local p = dl.pendentes[1]
    if not p or d.arquivo ~= p.arquivo or d.offset ~= p.offset then
        dl.erro = M('erro.trecho_fora_ordem')
        return false
    end
    table.remove(dl.pendentes, 1)
    local a = dl.m.arquivos[p.arquivo]
    local esperado = math.min(TAMANHO_PARTE, a.tamanho - p.offset)
    if #bytes ~= esperado then dl.erro = M('erro.trecho_tamanho') return false end
    if not dl.fs.gravar(caminho_local(dl, a), bytes, p.offset == 0) then
        dl.erro = M('erro.gravar_arquivo', {arquivo = a.nome})
        return false
    end
    dl.recebidos = dl.recebidos + #bytes
    if dl.indice > #dl.m.arquivos and #dl.pendentes == 0 then
        local mundo = dl.dir .. '/' .. ARQUIVO_MUNDO
        dl.fs.renomear(mundo .. SUFIXO_PARCIAL, mundo)
        if not confere(dl.fs, dl.dir, dl.m) then dl.erro = M('erro.arquivos_incompletos') return false end
        dl.concluido = true
        return true
    end
    return false
end

function progresso(dl)
    if dl.m.total == 0 then return 1 end
    return dl.recebidos / dl.m.total
end
