--@ module = true
-- Orquestra o multiplayer dentro do DF:
--  * host: roda o servidor da sala (lógica em sala.lua) e também se conecta a ele como cliente local;
--  * cliente: conecta, envia o relógio a cada segundo e obedece à sincronia (pausa quando bloqueado).
-- Tudo é conduzido por um timer de quadros, que roda mesmo com o jogo pausado.

local P = reqscript('internal/terra-media/protocolo')
local sala = reqscript('internal/terra-media/sala')
local rede = reqscript('internal/terra-media/rede')
local adaptador = reqscript('internal/terra-media/df_adaptador')
local reinos = reqscript('internal/terra-media/reinos')
local texto = reqscript('internal/terra-media/texto')

CHAVE_LOCAL = 'terra-media/multiplayer'   -- config deste jogador (papel, endereço, token)
CHAVE_SALA = 'terra-media/sala'           -- estado da sala (só no save do host)
INTERVALO_RELOGIO = 1.0
INTERVALO_RECONEXAO = 10.0      -- dobra a cada falha, até INTERVALO_RECONEXAO_MAX
INTERVALO_RECONEXAO_MAX = 120.0
MAX_FALHAS_AUTO = 5             -- depois disso só reconecta pelo botão (connect() trava o jogo)
INTERVALO_SALVAR = 5.0
INTERVALO_DIFUSAO = 5.0
MAX_LOG = 60

local function controle() return reqscript('terra-media') end

-- estado em memória (sobrevive a recargas do script)
M = M or nil

local function novo_estado()
    return {
        ativo = false,
        papel = nil,          -- 'host' | 'cliente'
        config = {},          -- persistido: papel, endereco, porta, nome, token, segredo
        -- servidor (host)
        servidor = nil, S = nil, sala_suja = false, ultimo_salvar = 0,
        -- cliente
        con = nil, conectado = false, meu_id = nil, snapshot = nil, sincronia = nil,
        ultimo_relogio = 0, ultima_msg = 0, ultima_tentativa = -1e9, seq = 0,
        bloqueado_anunciado = nil,
        log = {}, ultimo_erro = nil,
    }
end

local function gerar_token()
    local t = {}
    for i = 1, 24 do t[i] = string.char(97 + math.random(0, 25)) end
    return table.concat(t)
end

local function registrar(msg, cor)
    if not M then return end
    table.insert(M.log, {texto = msg, cor = cor or COLOR_WHITE})
    while #M.log > MAX_LOG do table.remove(M.log, 1) end
end

local function anunciar(msg, cor)
    registrar(msg, cor)
    adaptador.anunciar(texto.t('[Sala] ' .. msg), cor)
end

local function salvar_config()
    adaptador.salvar_dados(CHAVE_LOCAL, M.config)
end

-------------------------------------------------------------------------------
-- Servidor (host)
-------------------------------------------------------------------------------

local function config_sala()
    return {mundo_id = adaptador.id_mundo(), versao_mod = P.VERSAO_MOD, segredo_host = M.config.segredo,
            reinos_validos = reinos.ORDEM, gerar_token = gerar_token}
end

local function servidor_enviar(saidas)
    for _, s in ipairs(saidas) do
        local linha = P.codificar(s.tipo, s.dados)
        if s.para == 'todos' then
            for con in pairs(M.S.conexoes) do M.servidor:enviar(con, linha) end
        else
            M.servidor:enviar(s.para, linha)
        end
        if s.tipo == 'sala' then M.sala_suja = true end
    end
end

local function servidor_passo(agora)
    local srv = M.servidor
    srv:aceitar()
    for con, c in pairs(srv.conexoes) do
        for _, linha in ipairs(c:receber()) do
            local msg, err = P.decodificar(linha)
            if msg then
                servidor_enviar(sala.processar(M.S, con, msg, agora))
            else
                srv:enviar(con, P.codificar('erro', {codigo = 'mensagem_invalida', mensagem = err}))
            end
        end
        if not c.viva then
            srv:fechar_conexao(con)
            servidor_enviar(sala.desconectar(M.S, con, agora))
        end
    end
    for _, con in ipairs(sala.expiradas(M.S, agora)) do
        srv:fechar_conexao(con)
        servidor_enviar(sala.desconectar(M.S, con, agora))
    end
    if M.S.fase == 'jogo' and agora - (M.ultima_difusao or 0) >= INTERVALO_DIFUSAO then
        -- atualiza datas dos jogadores na tela de todos
        M.ultima_difusao = agora
        servidor_enviar({{para = 'todos', tipo = 'sala', dados = sala.snapshot(M.S)}})
    end
    if M.sala_suja and agora - M.ultimo_salvar >= INTERVALO_SALVAR then
        adaptador.salvar_dados(CHAVE_SALA, sala.para_salvar(M.S))
        M.sala_suja, M.ultimo_salvar = false, agora
    end
end

local function iniciar_servidor(porta)
    local ok, srv = pcall(rede.Servidor, {porta = porta})
    if not ok then return false, 'Nao foi possivel abrir a porta ' .. porta .. ': ' .. tostring(srv) end
    M.servidor = srv
    M.S = sala.restaurar(adaptador.ler_dados(CHAVE_SALA, nil), config_sala())
    return true
end

-------------------------------------------------------------------------------
-- Cliente
-------------------------------------------------------------------------------

local function cliente_enviar(tipo, dados)
    if not (M and M.con and M.con.viva) then return false end
    M.seq = M.seq + 1
    return M.con:enviar(P.codificar(tipo, dados, M.seq))
end

local function meu_jogador()
    if not (M.snapshot and M.meu_id) then return nil end
    for _, j in ipairs(M.snapshot.jogadores) do
        if j.id == M.meu_id then return j end
    end
end

local function enviar_ola()
    local f = adaptador.info_fortaleza()
    cliente_enviar('ola', {
        nome = texto.limpar_utf8(M.config.nome or ''), token = M.config.token, segredo = M.config.segredo,
        versao_mod = P.VERSAO_MOD, mundo_id = adaptador.id_mundo(),
        fortaleza = {site_id = f.site_id, nome = f.site_nome, raca = f.raca},
    })
end

local function aplicar_sincronia(sinc)
    M.sincronia = sinc
    local motivo = sinc.bloqueado and sinc.motivo or nil
    if motivo ~= M.bloqueado_anunciado then
        if motivo == 'adiantado' then
            anunciar(('Voce esta %s dias a frente de %s. Aguarde.'):format(tostring(sinc.janela_dias or '?'),
                tostring(sinc.esperando or 'outro reino')), COLOR_YELLOW)
        elseif motivo == 'aguardando_jogadores' then
            anunciar('Jogadores insuficientes conectados. O jogo fica pausado.', COLOR_YELLOW)
        elseif motivo == nil and M.bloqueado_anunciado then
            anunciar('Tempo liberado. Pode despausar o jogo.', COLOR_LIGHTGREEN)
        end
        M.bloqueado_anunciado = motivo
    end
end

local TRATAR = {}
function TRATAR.bem_vindo(d)
    M.meu_id = d.jogador_id
    M.config.token = d.token
    salvar_config()
    M.snapshot = d.sala
    M.ultimo_erro = nil
    -- se esta fortaleza já tinha um reino escolhido, pede o mesmo na sala
    local eu = meu_jogador()
    local e = controle().obter_estado()
    if d.sala.fase == 'lobby' and eu and not eu.reino and e and e.reino then
        cliente_enviar('escolher_reino', {reino = e.reino})
    end
end
function TRATAR.sala(d)
    M.snapshot = d
    local eu = meu_jogador()
    if eu and eu.reino then
        local ctl = controle()
        local e = ctl.obter_estado()
        if e and e.reino ~= eu.reino then ctl.escolher_reino(eu.reino) end
    end
end
function TRATAR.sincronia(d) aplicar_sincronia(d) end
function TRATAR.aviso(d) anunciar(tostring(d.texto), COLOR_LIGHTCYAN) end
function TRATAR.conversa(d) registrar(('%s: %s'):format(tostring(d.de), tostring(d.texto)), COLOR_WHITE) end
function TRATAR.erro(d)
    M.ultimo_erro = tostring(d.mensagem)
    anunciar('Erro: ' .. M.ultimo_erro, COLOR_LIGHTRED)
    if d.codigo == 'versao_mod' or d.codigo == 'mundo' or d.codigo == 'sala_cheia'
            or d.codigo == 'partida_em_andamento' then
        -- erro definitivo: não insistir
        M.config.auto = false
        salvar_config()
        if M.con then M.con:fechar() end
    end
end

local function tentar_conectar(agora)
    M.ultima_tentativa = agora
    local endereco = M.papel == 'host' and '127.0.0.1' or M.config.endereco
    -- atenção: conectar BLOQUEIA o jogo (2 s com porta fechada, ~21 s com endereço inalcançável)
    local con, err = rede.conectar(endereco, M.config.porta)
    if not con then
        M.falhas = (M.falhas or 0) + 1
        M.ultimo_erro = 'Falha ao conectar em ' .. endereco .. ':' .. M.config.porta .. ' (' .. tostring(err) .. ')'
        registrar(M.ultimo_erro, COLOR_LIGHTRED)
        if M.falhas >= MAX_FALHAS_AUTO then
            M.config.auto = false
            anunciar('Host inalcancavel. Use "Reconectar" na tela da sala quando ele voltar.', COLOR_LIGHTRED)
        end
        return
    end
    M.falhas = 0
    M.con, M.conectado, M.ultima_msg, M.seq = con, true, agora, 0
    registrar('Conectado a ' .. endereco .. ':' .. M.config.porta, COLOR_LIGHTGREEN)
    enviar_ola()
end

local function cliente_passo(agora)
    if M.con and M.con.viva then
        for _, linha in ipairs(M.con:receber()) do
            local msg = P.decodificar(linha)
            if msg and TRATAR[msg.tipo] then
                M.ultima_msg = agora
                TRATAR[msg.tipo](msg.dados)
            end
        end
        if agora - M.ultima_msg > P.TIMEOUT_SEGUNDOS then
            registrar('Servidor sem resposta.', COLOR_LIGHTRED)
            M.con:fechar()
        end
    end
    if M.con and not M.con.viva then
        M.con, M.conectado = nil, false
        anunciar('Conexao com a sala perdida.', COLOR_LIGHTRED)
        -- sem conexão com a sala não há sincronia: fica bloqueado
        aplicar_sincronia({bloqueado = true, motivo = 'desconectado'})
    end
    if not M.con then
        local espera = math.min(INTERVALO_RECONEXAO_MAX, INTERVALO_RECONEXAO * 2 ^ math.max(0, (M.falhas or 0) - 1))
        if (M.falhas or 0) == 0 then espera = 0 end
        if M.config.auto ~= false and agora - M.ultima_tentativa >= espera then
            tentar_conectar(agora)
        end
        return
    end
    if agora - M.ultimo_relogio >= INTERVALO_RELOGIO then
        M.ultimo_relogio = agora
        cliente_enviar('relogio', {tick = adaptador.tick_absoluto(), pausado = adaptador.pausado()})
    end
end

-------------------------------------------------------------------------------
-- Laço principal
-------------------------------------------------------------------------------

-- cada ligar() inicia uma "geração" do laço; laços antigos param sozinhos
geracao = geracao or 0

local function passo(minha_geracao)
    if not M or not M.ativo or minha_geracao ~= geracao then return end
    local agora = adaptador.agora()
    local ok, err = pcall(function()
        if M.servidor then servidor_passo(agora) end
        cliente_passo(agora)
        if M.sincronia and M.sincronia.bloqueado and not adaptador.pausado() then
            adaptador.pausar()
        end
    end)
    if not ok then
        dfhack.printerr('terra-media multiplayer: ' .. tostring(err))
        registrar('Erro interno: ' .. tostring(err), COLOR_LIGHTRED)
    end
    dfhack.timeout(1, 'frames', function() passo(minha_geracao) end)
end

local function ligar()
    M.ativo = true
    M.ultima_tentativa = -1e9
    geracao = geracao + 1
    local g = geracao
    dfhack.timeout(1, 'frames', function() passo(g) end)
end

-------------------------------------------------------------------------------
-- API pública (usada pela interface e pelo script de controle)
-------------------------------------------------------------------------------

-- chamado ao carregar a fortaleza: retoma a sala salva, se houver
function carregar()
    desligar()
    M = novo_estado()
    M.config = adaptador.ler_dados(CHAVE_LOCAL, {}) or {}
    M.papel = M.config.papel
    if not M.papel then return end
    if M.papel == 'host' then
        local ok, err = iniciar_servidor(M.config.porta)
        if not ok then anunciar(err, COLOR_LIGHTRED) return end
    end
    ligar()
end

function desligar()
    if not M then return end
    M.ativo = false
    geracao = (geracao or 0) + 1
    if M.con then M.con:fechar() end
    if M.servidor then
        if M.S then adaptador.salvar_dados(CHAVE_SALA, sala.para_salvar(M.S)) end
        M.servidor:fechar()
    end
    M.con, M.servidor = nil, nil
end

function criar_sala(porta, nome)
    if M and M.papel then return false, 'Voce ja esta em uma sala. Saia primeiro.' end
    M = novo_estado()
    M.config = {papel = 'host', porta = porta or P.PORTA_PADRAO, nome = nome, segredo = gerar_token(), auto = true}
    M.papel = 'host'
    adaptador.salvar_dados(CHAVE_SALA, {})   -- sala nova
    local ok, err = iniciar_servidor(M.config.porta)
    if not ok then M = nil return false, err end
    salvar_config()
    ligar()
    return true
end

function entrar(endereco, porta, nome)
    if M and M.papel then return false, 'Voce ja esta em uma sala. Saia primeiro.' end
    M = novo_estado()
    M.config = {papel = 'cliente', endereco = endereco, porta = porta or P.PORTA_PADRAO, nome = nome, auto = true}
    M.papel = 'cliente'
    salvar_config()
    ligar()
    return true
end

function sair()
    if not M then return end
    cliente_enviar('sair', {})
    desligar()
    adaptador.salvar_dados(CHAVE_LOCAL, {})
    M = nil
end

function escolher_reino(id) return cliente_enviar('escolher_reino', {reino = id}) end
function marcar_pronto(valor) return cliente_enviar('pronto', {valor = valor}) end
function iniciar_partida() return cliente_enviar('iniciar', {}) end
function conversar(msg) return cliente_enviar('conversa', {texto = texto.limpar_utf8(msg)}) end

function reconectar_agora()
    if M then M.config.auto = true; M.falhas = 0; M.ultima_tentativa = -1e9 end
end

-- visão do estado para a interface
function estado()
    if not M or not M.papel then return {papel = nil} end
    local eu = meu_jogador()
    return {
        papel = M.papel, conectado = M.con ~= nil and M.con.viva, config = M.config,
        meu_id = M.meu_id, eu = eu, sala = M.snapshot, sincronia = M.sincronia,
        log = M.log, erro = M.ultimo_erro,
        -- só para o host: nil = pode iniciar; texto = motivo de não poder
        motivo_nao_iniciar = M.S and sala.motivo_nao_iniciar(M.S) or nil,
    }
end
