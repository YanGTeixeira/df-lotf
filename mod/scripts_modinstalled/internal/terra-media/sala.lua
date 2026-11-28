--@ module = true
-- Lógica do servidor da sala. PURA: não usa rede nem df.*.
-- Recebe mensagens já decodificadas e devolve uma lista de saídas:
--   {para = id_conexao | 'todos', tipo = '...', dados = {...}}
-- `agora` é um relógio em segundos fornecido por quem chama (testável).

local P = reqscript('internal/terra-media/protocolo')
local mapa = reqscript('internal/terra-media/mapa')
local diplo = reqscript('internal/terra-media/diplomacia')
local idioma = reqscript('internal/terra-media/idioma')
local regras = reqscript('internal/terra-media/regras')
local partida = reqscript('internal/terra-media/partida')
local simulacao = reqscript('internal/terra-media/simulacao')
local guerra = reqscript('internal/terra-media/guerra')
local itens = reqscript('internal/terra-media/itens')
local estruturas = reqscript('internal/terra-media/estruturas')
local validacao = reqscript('internal/terra-media/validacao')

-- avisos e erros saem como MENSAGENS (chave + parâmetros): cada cliente mostra no próprio idioma
local M = idioma.M
local function R(id) return '@reino.' .. tostring(id) end

REENVIO_EVENTOS_SEGUNDOS = 10   -- evento entregue e não confirmado é reenviado depois disso
MAX_MERCADO = 80                -- linhas do resumo de mercadorias de cada jogador

local function contar(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
local avisar_reino   -- aviso para o dono de um reino (definida mais abaixo; o relógio também usa)

-- config = {mundo_id, versao_mod, segredo_host, reinos_validos = {ids}, gerar_token = function() end,
--           regras = tabela de regras.lua (padrão: offline),
--           manifesto = function(pasta) -> m | nil, erro,      (mundo compartilhado; opcionais)
--           ler_parte = function(m, arquivo, offset) -> bytes | nil,
--           hash = function(texto) -> texto   (v0.16: tokens na cópia da sala que circula entre os clientes),
--           limitar_taxa = true               (v0.16: limite de mensagens por conexão)}
function nova(config)
    return {
        fase = 'lobby',
        sala_id = config.sala_id,
        geracao = 0,        -- v0.16: quantas vezes a sala mudou de host (migração, MP-07)
        hash = config.hash,
        taxas = {},         -- [con] = balde de fichas (limite de mensagens; não é salvo)
        limitar_taxa = config.limitar_taxa,   -- só conexões de rede de verdade (multiplayer liga)
        mundo_id = config.mundo_id,
        versao_mod = config.versao_mod or P.VERSAO_MOD,
        segredo_host = config.segredo_host,
        reinos_validos = config.reinos_validos or {},
        gerar_token = config.gerar_token,
        manifesto = config.manifesto,
        ler_parte = config.ler_parte,
        mundo = nil,        -- manifesto do mundo compartilhado (definido pelo host)
        regras = regras.normalizar(config.regras or regras.padrao('lan'), config.reinos_validos),
        est = partida.novo(),   -- camada estratégica (IA, histórico, placar)
        diplo = diplo.nova(),
        jogadores = {},     -- [id] = jogador
        ordem = {},         -- ids na ordem de entrada
        conexoes = {},      -- [con] = id do jogador (não é salvo)
        proximo_id = 1,
    }
end

local function jogador_da_conexao(S, con)
    local id = S.conexoes[con]
    return id and S.jogadores[id] or nil
end

local function conexao_do_jogador(S, id)
    for con, jid in pairs(S.conexoes) do if jid == id then return con end end
end

function conectados(S)
    local lista = {}
    for _, id in ipairs(S.ordem) do
        local j = S.jogadores[id]
        if j and j.conectado then lista[#lista + 1] = j end
    end
    return lista
end

local function reino_ocupado(S, reino, exceto_id)
    for id, j in pairs(S.jogadores) do
        if id ~= exceto_id and j.reino == reino then return true end
    end
    return false
end

local function reino_valido(S, reino)
    for _, r in ipairs(S.reinos_validos) do
        if r == reino then return regras.participa(S.regras, reino) end
    end
    return false
end

-- reinos da partida sem jogador (controlados pela IA quando a partida começa)
function reinos_livres(S)
    local livres = {}
    for _, r in ipairs(S.reinos_validos) do
        if regras.participa(S.regras, r) and not reino_ocupado(S, r) then livres[#livres + 1] = r end
    end
    return livres
end

local function min_jogadores(S) return regras.min_jogadores(S.regras) end

-- resumo do mundo compartilhado (o manifesto completo vai só por pedido)
function resumo_mundo(S)
    local m = S.mundo
    if not m then return nil end
    return {pasta = m.pasta, total = m.total, arquivos = #m.arquivos, versao = m.versao}
end

-- visão pública da sala (sem tokens)
function snapshot(S)
    local js = {}
    for _, id in ipairs(S.ordem) do
        local j = S.jogadores[id]
        js[#js + 1] = {id = j.id, nome = j.nome, reino = j.reino, pronto = j.pronto, conectado = j.conectado,
                       ia = j.ia, host = j.host, tick = j.tick, fortaleza = j.fortaleza,
                       mundo_estado = j.mundo_estado, mundo_progresso = j.mundo_progresso}
    end
    local em_jogo = S.fase ~= 'lobby'
    return {fase = S.fase, jogadores = js, reinos_ia = em_jogo and reinos_livres(S) or {},
            versao_mod = S.versao_mod, territorios = S.territorios, janelas = S.janelas,
            mundo = resumo_mundo(S), diplomacia = em_jogo and diplo.publico(S.diplo) or nil,
            regras = S.regras, partida = em_jogo and partida.publico(S) or nil,
            sala_id = S.sala_id, geracao = S.geracao, substituida = S.substituida}
end

-- janela de sincronia (em dias) entre dois reinos. Padrão: P.DIAS_SINCRONIA (paz).
-- Guerra / exército em trânsito reduzem a janela do par (definir_janela) ao tempo de marcha.
local function chave_par(a, b)
    a, b = tostring(a), tostring(b)
    if a > b then a, b = b, a end
    return a .. '|' .. b
end

function definir_janela(S, reino_a, reino_b, dias)
    S.janelas = S.janelas or {}
    S.janelas[chave_par(reino_a, reino_b)] = dias
end

-- em paz: P.DIAS_SINCRONIA; em guerra ou com caravana em trânsito entre os dois: o tempo de marcha (até a de paz)
function janela(S, reino_a, reino_b)
    local d = S.janelas and S.janelas[chave_par(reino_a, reino_b)]
    if d then return d end
    if reino_a and reino_b and S.diplo
            and (diplo.em_guerra(S.diplo, reino_a, reino_b) or diplo.em_transito(S.diplo, reino_a, reino_b)) then
        return mapa.janela_guerra(reino_a, reino_b, P.DIAS_SINCRONIA)
    end
    return P.DIAS_SINCRONIA
end

-- situação de sincronia de tempo para um jogador:
-- não pode passar de (tick do outro + janela do par) para nenhum outro jogador conectado
function sincronia(S, j)
    if S.fase == 'lobby' then
        return {bloqueado = true, motivo = 'lobby'}
    end
    if S.fase == 'fim' then
        return {bloqueado = false, fim = true}     -- a partida acabou: cada um segue livre na sua fortaleza
    end
    local on = conectados(S)
    if #on < min_jogadores(S) then
        return {bloqueado = true, motivo = 'aguardando_jogadores'}
    end
    local limite, menor, quem
    for _, o in ipairs(on) do
        if o.tick == nil then return {bloqueado = true, motivo = 'aguardando_embarque', esperando = o.nome} end
        if o.id ~= j.id then
            local l = o.tick + janela(S, j.reino, o.reino) * P.TICKS_POR_DIA
            if not limite or l < limite then limite, quem = l, o end
            if not menor or o.tick < menor then menor = o.tick end
        end
    end
    if j.tick and limite and j.tick >= limite then
        return {bloqueado = true, motivo = 'adiantado', limite_tick = limite, menor_tick = menor,
                esperando = quem and quem.nome, janela_dias = janela(S, j.reino, quem.reino)}
    end
    return {bloqueado = false, limite_tick = limite, menor_tick = menor}
end

-- mensagem: chave do catálogo (string) ou mensagem pronta {k, p}
local function erro(con, codigo, mensagem)
    if type(mensagem) == 'string' then mensagem = M(mensagem) end
    return {para = con, tipo = 'erro', dados = {codigo = codigo, mensagem = mensagem}}
end

local function difusao_sala(S, saidas)
    saidas[#saidas + 1] = {para = 'todos', tipo = 'sala', dados = snapshot(S)}
end

local function aviso(saidas, msg)
    saidas[#saidas + 1] = {para = 'todos', tipo = 'aviso', dados = {msg = msg}}
end

local function limpar_nome(nome, id)
    nome = type(nome) == 'string' and nome:gsub('^%s+', ''):gsub('%s+$', ''):gsub('[%c]', '') or ''
    if #nome == 0 then nome = 'Jogador ' .. id end
    return nome:sub(1, 24)
end

local H = {}  -- handlers por tipo

function H.ola(S, con, d, agora, saidas)
    if d.versao_mod ~= S.versao_mod then
        saidas[#saidas + 1] = erro(con, 'versao_mod',
            M('erro.versao_mod', {sala = tostring(S.versao_mod), sua = tostring(d.versao_mod)}))
        return
    end
    if S.mundo_id and d.mundo_id and d.mundo_id ~= S.mundo_id then
        saidas[#saidas + 1] = erro(con, 'mundo', 'erro.mundo_diferente')
        return
    end
    -- v0.16 (MP-07): quem conhece uma geração mais nova da sala está numa sala que outro jogador assumiu
    if tonumber(d.geracao) and tonumber(d.geracao) > (S.geracao or 0) then
        if not S.substituida then
            S.substituida = true
            aviso(saidas, M('aviso.sala_substituida'))
        end
        saidas[#saidas + 1] = erro(con, 'sala_migrada', 'erro.sala_migrada')
        return
    end
    local j
    if type(d.token) == 'string' and #d.token > 0 then
        for _, o in pairs(S.jogadores) do
            if o.token == d.token then j = o end
            -- sala assumida a partir da cópia (só o hash do token circula): o token volta a valer
            if not j and not o.token and o.token_md5 and S.hash and o.token_md5 == S.hash(d.token) then
                o.token, o.token_md5 = d.token, nil
                j = o
            end
        end
    end
    if j then
        -- reconexão: troca a conexão antiga, se ainda existir
        local antiga = conexao_do_jogador(S, j.id)
        if antiga then S.conexoes[antiga] = nil end
        j.conectado, j.ia = true, false
        if S.segredo_host and d.segredo == S.segredo_host then j.host = true end
    else
        if S.fase ~= 'lobby' then
            saidas[#saidas + 1] = erro(con, 'partida_em_andamento', 'erro.partida_comecou')
            return
        end
        if contar(S.jogadores) >= math.min(P.MAX_JOGADORES, S.regras.max_jogadores) then
            saidas[#saidas + 1] = erro(con, 'sala_cheia', 'erro.sala_cheia')
            return
        end
        local id = S.proximo_id
        S.proximo_id = id + 1
        j = {id = id, nome = limpar_nome(d.nome, id), token = S.gerar_token(), pronto = false,
             conectado = true, ia = false, host = (S.segredo_host ~= nil and d.segredo == S.segredo_host)}
        S.jogadores[id] = j
        S.ordem[#S.ordem + 1] = id
    end
    j.fortaleza = d.fortaleza
    j.ultima_msg = agora
    S.conexoes[con] = j.id
    saidas[#saidas + 1] = {para = con, tipo = 'bem_vindo', dados = {jogador_id = j.id, token = j.token,
                                                                    sala = snapshot(S), ultima_acao = j.ultima_acao}}
    difusao_sala(S, saidas)
    aviso(saidas, M('aviso.entrou', {nome = j.nome}))
end

function H.escolher_reino(S, con, d, agora, saidas, j)
    if S.fase ~= 'lobby' then return saidas, erro(con, 'fase', 'erro.reino_so_lobby') end
    if not reino_valido(S, d.reino) then return saidas, erro(con, 'reino_invalido', 'erro.reino_invalido') end
    if reino_ocupado(S, d.reino, j.id) then return saidas, erro(con, 'reino_ocupado', 'erro.reino_ocupado') end
    j.reino, j.pronto = d.reino, false
    difusao_sala(S, saidas)
end

function H.pronto(S, con, d, agora, saidas, j)
    if S.fase ~= 'lobby' then return saidas, erro(con, 'fase', 'erro.partida_comecou') end
    if d.valor and not j.reino then return saidas, erro(con, 'sem_reino', 'erro.escolha_reino') end
    j.pronto = d.valor and true or false
    difusao_sala(S, saidas)
end

-- retorna nil se pode iniciar, ou o motivo (mensagem)
function motivo_nao_iniciar(S)
    if S.fase ~= 'lobby' then return M('erro.partida_comecou') end
    local on = conectados(S)
    if #on < min_jogadores(S) then return M('motivo.min_jogadores', {n = min_jogadores(S)}) end
    local offline = S.regras.modo == 'offline'
    for _, o in ipairs(on) do
        if not o.reino then return M('motivo.sem_reino', {nome = o.nome}) end
        if not o.pronto and not offline then return M('motivo.nao_pronto', {nome = o.nome}) end
        if S.mundo and o.mundo_estado ~= 'ok' then return M('motivo.sem_mundo', {nome = o.nome}) end
    end
    return nil
end

function H.iniciar(S, con, d, agora, saidas, j)
    if not j.host then return saidas, erro(con, 'nao_host', 'erro.so_host_inicia') end
    local motivo = motivo_nao_iniciar(S)
    if motivo then return saidas, erro(con, 'nao_pode_iniciar', motivo) end
    S.fase = 'jogo'
    S.territorios = S.territorios or partida.territorios_iniciais(S)
    S.est = partida.novo()
    -- identifica a partida: os ids de eventos recomeçam a cada sala e a fortaleza guarda os já aplicados
    S.est.id = S.gerar_token and S.gerar_token() or tostring(agora)
    partida.iniciar(S)
    for _, o in pairs(S.jogadores) do o.pronto = false end
    difusao_sala(S, saidas)
    aviso(saidas, M('aviso.partida_comecou'))
end

function H.relogio(S, con, d, agora, saidas, j)
    if type(d.mundo_id) == 'string' then
        if not S.mundo_id then
            S.mundo_id = d.mundo_id     -- o primeiro jogador a entrar numa fortaleza fixa o mundo da sala
        elseif d.mundo_id ~= S.mundo_id then
            saidas[#saidas + 1] = erro(con, 'mundo', 'erro.fortaleza_outro_mundo')
            return
        end
    end
    if type(d.tick) == 'number' then j.tick = d.tick end
    j.pausado = d.pausado and true or false
    saidas[#saidas + 1] = {para = con, tipo = 'sincronia', dados = sincronia(S, j)}
    if S.fase ~= 'lobby' then
        entregar_eventos(S, con, j, agora, saidas)
        processar_eventos_ia(S, saidas)
    end
    if S.fase == 'jogo' then
        local fase_antes = S.fase
        for _, a in ipairs(partida.avancar(S, executor(S, agora, saidas))) do
            -- aviso só para um reino ({para, msg}) ou para todos (mensagem)
            if a.para then avisar_reino(S, saidas, a.para, a.msg) else aviso(saidas, a) end
        end
        if S.fase ~= fase_antes or S.territorios_mudaram then
            S.territorios_mudaram = nil
            difusao_sala(S, saidas)
        end
    end
end

-- host altera as regras no lobby (o modo da partida não muda: offline continua offline)
function H.definir_regras(S, con, d, agora, saidas, j)
    if not j.host then return saidas, erro(con, 'nao_host', 'erro.so_host_regras') end
    if S.fase ~= 'lobby' then return saidas, erro(con, 'fase', 'erro.regras_so_lobby') end
    local novo = regras.normalizar(d.regras, S.reinos_validos)
    novo.modo = S.regras.modo
    if novo.modo == 'offline' then novo.max_jogadores = 1 end
    S.regras = novo
    -- quem escolheu um reino que saiu da partida volta a escolher
    for _, o in pairs(S.jogadores) do
        if o.reino and not regras.participa(S.regras, o.reino) then o.reino, o.pronto = nil, false end
    end
    difusao_sala(S, saidas)
    aviso(saidas, M('aviso.regras_mudaram'))
end

-- resumo do censo da fortaleza de um humano (para a IA, o placar e o histórico)
local function numeros(t, max)
    local r, n = {}, 0
    for k, v in pairs(type(t) == 'table' and t or {}) do
        n = n + 1
        if n > (max or 40) then break end
        if type(k) == 'string' and type(v) == 'number' and v == v then r[k] = v end
    end
    return r
end

function H.censo(S, con, d, agora, saidas, j)
    if S.fase == 'lobby' or not j.reino then return end
    S.est.censos[j.reino] = {populacao = numeros(d.populacao), recursos = numeros(d.recursos),
                             indices = numeros(d.indices), riqueza = tonumber(d.riqueza) or 0,
                             abastecimento_dias = tonumber(d.abastecimento_dias), tick = j.tick,
                             camas = tonumber(d.camas), arvores = tonumber(d.arvores),
                             estruturas = numeros(d.estruturas, 20), artefatos = tonumber(d.artefatos)}
    validacao.declarar_saldo(j, S.est.censos[j.reino].recursos)    -- v0.16: base dos pagamentos (ECO-06)
    -- o placar mostra logo os números do censo (sem esperar o fim do mês); o histórico continua mensal
    if S.fase == 'jogo' then S.est.placar = partida.calcular_placar(S) end
end

function H.pedir_historico(S, con, d, agora, saidas, j)
    saidas[#saidas + 1] = {para = con, tipo = 'historico', dados = {historico = S.est.historico or {}}}
end

-- log das decisões da IA (IA-12): só o host vê (revela o raciocínio da IA)
function H.pedir_log_ia(S, con, d, agora, saidas, j)
    if not j.host then return saidas, erro(con, 'nao_host', 'erro.so_host') end
    saidas[#saidas + 1] = {para = con, tipo = 'log_ia', dados = {log = S.est.log or {}}}
end

-- o cliente não conseguiu mandar a sua parte de um acordo (faltam itens)
function H.acordo_falhou(S, con, d, agora, saidas, j)
    local ac = S.diplo.acordos[d.id]
    if not ac or (ac.de ~= j.reino and ac.para ~= j.reino) then return end
    local txt = diplo.quebrar_acordo(S.diplo, d.id, j.reino)
    if txt then aviso(saidas, txt) end
    difusao_sala(S, saidas)
end

function H.cancelar_acordo(S, con, d, agora, saidas, j)
    if S.fase ~= 'jogo' then return saidas, erro(con, 'fase', 'erro.so_partida') end
    local txt, err = diplo.cancelar_acordo(S.diplo, d.id, j.reino)
    if not txt then return saidas, erro(con, 'diplomacia', err) end
    aviso(saidas, txt)
    difusao_sala(S, saidas)
end

function H.conversa(S, con, d, agora, saidas, j)
    if type(d.texto) ~= 'string' or #d.texto == 0 then return end
    saidas[#saidas + 1] = {para = 'todos', tipo = 'conversa', dados = {de = j.nome, texto = d.texto:sub(1, 200)}}
end

function H.sair(S, con, d, agora, saidas, j)
    local extra = desconectar(S, con, agora)
    for _, s in ipairs(extra) do saidas[#saidas + 1] = s end
end

-------------------------------------------------------------------------------
-- Diplomacia e comércio
-------------------------------------------------------------------------------

-- reino sem dono (controlado pela IA desde o início)
function reino_da_ia(S, reino)
    for _, j in pairs(S.jogadores) do if j.reino == reino then return false end end
    return reino_valido(S, reino)
end

-- conexão do jogador (conectado) dono do reino
local function conexao_do_reino(S, reino)
    for con, id in pairs(S.conexoes) do
        local j = S.jogadores[id]
        if j and j.reino == reino then return con end
    end
end

avisar_reino = function(S, saidas, reino, msg)
    local con = conexao_do_reino(S, reino)
    if con then saidas[#saidas + 1] = {para = con, tipo = 'aviso', dados = {msg = msg}} end
end

local function ticks_dos_reinos(S)
    local t = {}
    for _, j in pairs(S.jogadores) do if j.reino then t[j.reino] = j.tick end end
    local relogio_ia = S.est and S.est.tick or partida.relogio(S)
    for _, r in ipairs(reinos_livres(S)) do t[r] = relogio_ia end
    return t
end

-- eventos que já chegaram para o reino deste jogador
function entregar_eventos(S, con, j, agora, saidas)
    if not (j.reino and j.tick) then return end
    local lista = {}
    for _, ev in ipairs(diplo.eventos_para(S.diplo, j.reino, j.tick)) do
        if not ev.enviado_em or agora - ev.enviado_em >= REENVIO_EVENTOS_SEGUNDOS then
            ev.enviado_em = agora
            lista[#lista + 1] = ev
        end
    end
    if #lista > 0 then
        saidas[#saidas + 1] = {para = con, tipo = 'eventos', dados = {lista = lista, partida = S.est and S.est.id}}
    end
end

-- caravanas para reinos da IA chegam quando o relógio do jogador mais lento alcança a data
function processar_eventos_ia(S, saidas)
    local menor
    for _, o in ipairs(conectados(S)) do
        if o.tick and (not menor or o.tick < menor) then menor = o.tick end
    end
    if not menor then return end
    for _, reino in ipairs(reinos_livres(S)) do
        for _, ev in ipairs(diplo.eventos_para(S.diplo, reino, menor)) do
            diplo.confirmar_evento(S.diplo, ev.id)
            partida.receber_evento(S, reino, ev)
            if ev.tipo == 'caravana' and ev.de ~= reino then
                avisar_reino(S, saidas, ev.de, M('aviso.caravana_chegou', {reino = R(reino)}))
            end
        end
    end
end

-------------------------------------------------------------------------------
-- Ações da IA: os MESMOS handlers de um jogador (IA-01)
-------------------------------------------------------------------------------

ACOES_IA = {propor = true, responder_proposta = true, cancelar_proposta = true, enviar_caravana = true,
            declarar_guerra = true, romper_tratado = true, cancelar_acordo = true, formar_exercito = true,
            pesquisar = true, especializar = true, ocupar = true, recuar_exercito = true, reconstruir = true}

-- executa uma ação em nome de um reino da IA. As saídas endereçadas à "conexão" da IA voltam como resposta;
-- as demais (avisos para todos, para humanos) seguem em `saidas`.
function acao_ia(S, reino, tipo, dados, agora, saidas)
    local handler = H[tipo]
    if not (handler and ACOES_IA[tipo]) then return {erro('ia:' .. reino, 'acao', 'erro.tipo_desconhecido')} end
    local con = 'ia:' .. tostring(reino)
    local j = {id = con, nome = con, reino = reino, ia = true, conectado = true,
               tick = (S.est and S.est.tick) or partida.relogio(S) or 0}
    local antes = #saidas
    local _, e = handler(S, con, dados or {}, agora, saidas, j)
    local resposta = {}
    for i = #saidas, antes + 1, -1 do
        if saidas[i].para == con then table.insert(resposta, 1, table.remove(saidas, i)) end
    end
    if e then resposta[#resposta + 1] = e end
    return resposta
end

function executor(S, agora, saidas)
    return function(reino, tipo, dados) return acao_ia(S, reino, tipo, dados, agora, saidas) end
end

local function exige_jogo(S, con, j)
    if S.fase ~= 'jogo' then return erro(con, 'fase', 'erro.so_partida') end
    if not j.reino then return erro(con, 'sem_reino', 'erro.sem_reino') end
end

local function reino_alvo(S, con, j, reino)
    if not reino_valido(S, reino) or reino == j.reino then return erro(con, 'reino_invalido', 'erro.reino_invalido') end
end

-- v0.16 (MP-09, ECO-06): itens que um humano manda (já saíram da fortaleza dele). Formato sempre; no modo estrito,
-- coerência com o que ele declarou ter (estoque do mercado ou saldo do censo, se tipo == 'pagamento').
-- Retorna os itens limpos | nil, erro, itens que podem voltar (formato válido)
local function conferir_itens(S, con, j, itens, tipo, vazia_ok)
    if j.ia then return itens or {} end
    local l, motivo = validacao.limpar_itens(itens, diplo.MAX_ITENS, vazia_ok)
    if not l then
        return nil, erro(con, 'itens_invalidos', M('erro.itens_invalidos', {motivo = '@validacao.' .. motivo}))
    end
    if validacao.estrito(S) and #l > 0 then
        local ok, m
        if tipo == 'pagamento' then ok, m = validacao.conferir_pagamento(j, l)
        else ok, m = validacao.conferir_estoque(j, l) end
        if not ok then
            return nil, erro(con, 'itens_invalidos', M('erro.itens_invalidos', {motivo = '@validacao.' .. m})), l
        end
    end
    return l
end

local function devolver_itens(S, j, itens, motivo)
    if j.reino and type(itens) == 'table' and #itens > 0 then
        diplo.novo_evento(S.diplo, {tipo = 'devolucao', de = j.reino, para = j.reino, chegada_tick = 0,
                                    itens = itens, motivo = motivo})
    end
end

function H.declarar_guerra(S, con, d, agora, saidas, j)
    local e = exige_jogo(S, con, j) or reino_alvo(S, con, j, d.reino)
    if e then return saidas, e end
    local txt, err = diplo.declarar_guerra(S.diplo, j.reino, d.reino)
    if not txt then return saidas, erro(con, 'diplomacia', err) end
    aviso(saidas, txt)
    difusao_sala(S, saidas)
end

function H.romper_tratado(S, con, d, agora, saidas, j)
    local e = exige_jogo(S, con, j) or reino_alvo(S, con, j, d.reino)
    if e then return saidas, e end
    local txt, err = diplo.romper(S.diplo, j.reino, d.reino, d.tratado)
    if not txt then return saidas, erro(con, 'diplomacia', err) end
    aviso(saidas, txt)
    difusao_sala(S, saidas)
end

function H.propor(S, con, d, agora, saidas, j)
    if d.oferta ~= nil then
        local l, e, volta = conferir_itens(S, con, j, d.oferta, 'mercadoria', true)
        if not l then devolver_itens(S, j, volta, 'itens_recusados') return saidas, e end
        d.oferta = l
    end
    local e = exige_jogo(S, con, j) or reino_alvo(S, con, j, d.para)
    if e then return saidas, e end
    local p, err = diplo.propor(S.diplo, j.reino, d.para, d.tipo, d, j.tick, S.territorios)
    if not p then
        difusao_sala(S, saidas)
        return saidas, erro(con, 'diplomacia', err)
    end
    p.dia = S.est and S.est.dia
    if reino_da_ia(S, d.para) then
        -- o agente da IA decide na hora e responde pela mesma API (responder_proposta)
        local aceitar, motivo = partida.responder(S, p, executor(S, agora, saidas))
        if not aceitar and motivo then
            saidas[#saidas + 1] = {para = con, tipo = 'aviso', dados = {msg = M('aviso.ia_responde', {reino = R(d.para), motivo = motivo})}}
        end
    else
        avisar_reino(S, saidas, d.para, M('aviso.proposta_recebida', {de = R(j.reino), tipo = '@proposta.' .. d.tipo}))
    end
    difusao_sala(S, saidas)
end

function H.responder_proposta(S, con, d, agora, saidas, j)
    if d.itens ~= nil then
        local l, e, volta = conferir_itens(S, con, j, d.itens, 'mercadoria', true)
        if not l then devolver_itens(S, j, volta, 'itens_recusados') return saidas, e end
        d.itens = l
    end
    local e = exige_jogo(S, con, j)
    if e then return saidas, e end
    local p = S.diplo.propostas[d.id]
    local res, err = diplo.responder(S.diplo, d.id, j.reino, d.aceitar and true or false, {itens = d.itens},
        S.territorios, ticks_dos_reinos(S))
    if not res then
        difusao_sala(S, saidas)
        return saidas, erro(con, 'diplomacia', err)
    end
    if res.noticia then aviso(saidas, res.noticia) end
    if res.cessao then partida.ceder_regiao(S, res.cessao) end
    for _, ev in ipairs(res.eventos) do
        if ev.tipo == 'caravana' then
            avisar_reino(S, saidas, ev.para, M('aviso.batedores', {de = R(ev.de), n = math.ceil(ev.dias)}))
        end
    end
    if p then avisar_reino(S, saidas, p.de, M('aviso.proposta_respondida', {quem = R(j.reino), tipo = '@proposta.' .. p.tipo})) end
    if p and not d.aceitar and S.est.memorias[p.de] then
        reqscript('internal/terra-media/ia').lembrar_recusa(S.est.memorias[p.de], j.reino, p.tipo, S.est.dia)
    end
    difusao_sala(S, saidas)
end

function H.cancelar_proposta(S, con, d, agora, saidas, j)
    local e = exige_jogo(S, con, j)
    if e then return saidas, e end
    local res, err = diplo.cancelar(S.diplo, d.id, j.reino)
    if not res then return saidas, erro(con, 'diplomacia', err) end
    difusao_sala(S, saidas)
end

function H.enviar_caravana(S, con, d, agora, saidas, j)
    local l, ei, volta = conferir_itens(S, con, j, d.itens, 'mercadoria')
    if not l then devolver_itens(S, j, volta, 'itens_recusados') return saidas, ei end
    d.itens = l
    local e = exige_jogo(S, con, j)
    if e then
        -- os itens já saíram da fortaleza: devolve
        if j.reino and type(d.itens) == 'table' and #d.itens > 0 then
            diplo.novo_evento(S.diplo, {tipo = 'devolucao', de = j.reino, para = j.reino, chegada_tick = 0,
                                        itens = d.itens, motivo = 'fora_da_partida'})
        end
        return saidas, e
    end
    local ac = d.acordo and S.diplo.acordos[d.acordo]
    local ev, err = diplo.enviar_caravana(S.diplo, S.territorios, j.reino, d.para, d.itens, j.tick, ac ~= nil)
    if not ev then
        difusao_sala(S, saidas)
        return saidas, erro(con, 'diplomacia', err)
    end
    if ac and ac.pendente then ac.pendente[j.reino] = nil end
    avisar_reino(S, saidas, d.para, M('aviso.batedores', {de = R(j.reino), n = math.ceil(ev.dias)}))
    difusao_sala(S, saidas)
end

function H.evento_ok(S, con, d, agora, saidas, j)
    local ev = S.diplo.eventos[d.id]
    if ev and ev.para == j.reino then
        diplo.confirmar_evento(S.diplo, d.id)
        if ev.tipo == 'caravana' then
            avisar_reino(S, saidas, ev.de, M('aviso.caravana_chegou', {reino = R(ev.para)}))
            difusao_sala(S, saidas)
        end
    end
end

-- Guerra (v0.9) ------------------------------------------------------------------

-- exército formado. Humano: as unidades e os suprimentos JÁ saíram da fortaleza (o cliente faz isso antes de
-- mandar); se o pedido for recusado, eles voltam pelo evento 'retorno'. IA: saem do modelo em partida.agir.
function H.formar_exercito(S, con, d, agora, saidas, j)
    local e = exige_jogo(S, con, j)
    local ex, err
    if not e then
        S.est = S.est or partida.novo()
        local b = partida.bonus_de(S, j.reino)
        if not j.ia and validacao.estrito(S) then
            -- v0.16: tropas e suprimentos coerentes com o censo e o equipamento declarado (MP-09)
            local censo = S.est.censos[j.reino]
            local ok, m = validacao.conferir_tropas(d.tropas, censo, function(kit)
                return guerra.forca_soldado({habilidade = 20, arma = true, armadura = 6, kit = guerra.limpar_kit(kit)})
            end)
            if ok then ok, m = validacao.conferir_suprimentos(d.suprimentos, censo) end
            if not ok then err = M('erro.itens_invalidos', {motivo = '@validacao.' .. m}) end
        end
        if not err then ex, err = guerra.formar(S.est.guerra, {diplo = S.diplo, territorios = S.territorios, dia = S.est.dia,
                                               tick = j.tick, marcha = b.marcha,
                                               estrutura = function(id, reino) return partida.validar_expedicao(S, id, reino) end},
                                       j.reino, d, not j.ia) end
        if not ex then e = erro(con, 'guerra', err) end
    end
    if e then
        if not j.ia and j.reino and type(d.tropas) == 'table' then
            local vivos = {}
            for _, t in ipairs(d.tropas) do if tonumber(t.uid) then vivos[#vivos + 1] = tonumber(t.uid) end end
            local sup = type(d.suprimentos) == 'table' and d.suprimentos or {}
            diplo.novo_evento(S.diplo, {tipo = 'retorno', de = j.reino, para = j.reino, chegada_tick = 0, vivos = vivos,
                mortos = {}, itens = {}, recusado = true,
                sobras = {alimentos = tonumber(sup.alimentos) or 0, bebida = tonumber(sup.bebida) or 0}})
        end
        return saidas, e
    end
    partida.classificar_tropas(S, ex)          -- v0.12: tropas próprias do reino (RAC-10)
    ex.moral = partida.moral(S, j.reino)       -- v0.10: o bem-estar do reino pesa na batalha
    ex.tec = 1 + (tonumber(partida.bonus_de(S, j.reino).forca) or 0)   -- v0.11: tecnologias militares
    if ex.alvo then ex.tec = ex.tec + itens.bonus_contra(S.est.artefatos, j.reino, ex.alvo) end   -- v0.13: Glamdring
    if j.ia and type(d.equip) == 'table' then ex.equip = {armas = tonumber(d.equip.armas) or 0,
                                                          armaduras = tonumber(d.equip.armaduras) or 0} end
    if ex.objetivo == 'expedicao' then
        local e = partida.garantir_estruturas(S)[ex.estrutura]
        aviso(saidas, M('guerra.noticia.expedicao', {a = R(j.reino), regiao = '@regiao.' .. ex.destino, n = #ex.tropas,
                                                     estrutura = '@' .. estruturas.chave_nome(e)}))
    elseif ex.objetivo == 'defender' then
        aviso(saidas, M('guerra.noticia.reforco', {a = R(j.reino), b = R(d.alvo), regiao = '@regiao.' .. ex.destino,
                                                   n = #ex.tropas}))
    else
        aviso(saidas, M('guerra.noticia.partiu', {a = R(j.reino), b = R(d.alvo), regiao = '@regiao.' .. ex.destino,
                                                  n = #ex.tropas}))
        avisar_reino(S, saidas, d.alvo, M('guerra.aviso.batedores', {de = R(j.reino), regiao = '@regiao.' .. ex.destino,
                                                                    n = ex.dias_ida, tropas = #ex.tropas}))
    end
    saidas[#saidas + 1] = {para = con, tipo = 'exercito_formado', dados = {id = ex.id, ref = d.ref, dias = ex.dias_ida}}
    difusao_sala(S, saidas)
end

-- ordem de recuo de um exército em campo (humano ou IA)
function H.recuar_exercito(S, con, d, agora, saidas, j)
    local e = exige_jogo(S, con, j)
    if e then return saidas, e end
    local ex, err = partida.recuar_exercito(S, j.reino, d.id)
    if not ex then return saidas, erro(con, 'guerra', err) end
    avisar_reino(S, saidas, j.reino, M('guerra.aviso.recuou', {regiao = '@regiao.' .. ex.destino, n = ex.dias_volta}))
    difusao_sala(S, saidas)
end

-- Tecnologias e expansão (v0.11) ---------------------------------------------------

-- pagamento recusado: os itens voltam à fortaleza do humano
local function devolver_pagamento(S, j, d, motivo)
    if not j.ia and j.reino and type(d.itens) == 'table' and #d.itens > 0 then
        diplo.novo_evento(S.diplo, {tipo = 'devolucao', de = j.reino, para = j.reino, chegada_tick = 0,
                                    itens = d.itens, motivo = motivo})
    end
end

local function itens_validos(d)
    local l = {}
    if type(d.itens) ~= 'table' then return l end
    for i = 1, math.min(#d.itens, diplo.MAX_ITENS) do
        if type(d.itens[i]) == 'table' then l[#l + 1] = d.itens[i] end
    end
    return l
end

-- começa uma pesquisa. Humano: os itens do custo JÁ saíram da fortaleza; IA: saíram do modelo (partida.agir)
function H.pesquisar(S, con, d, agora, saidas, j)
    if d.itens ~= nil then
        local l, ei, volta = conferir_itens(S, con, j, d.itens, 'pagamento', true)
        if not l then devolver_itens(S, j, volta, 'pesquisa_recusada') return saidas, ei end
        d.itens = l
    end
    local e = exige_jogo(S, con, j)
    local atual, err
    if not e then
        atual, err = partida.pesquisar(S, j.reino, d.tec, itens_validos(d))
        if not atual then e = erro(con, 'tecnologia', err) end
    end
    if e then
        devolver_pagamento(S, j, d, 'pesquisa_recusada')
        return saidas, e
    end
    avisar_reino(S, saidas, j.reino, M('tec.aviso.iniciou', {tec = '@tec.' .. atual.id .. '.nome', n = atual.total}))
    -- v0.17: o legado é público — todos ficam sabendo (e a IA reage, D-55)
    if partida.eh_legado(atual.id) then
        aviso(saidas, M('vitoria.aviso_legado', {reino = R(j.reino), tec = '@tec.' .. atual.id .. '.nome',
                                                  n = math.ceil(atual.total / 28)}))
    end
    difusao_sala(S, saidas)
end

function H.especializar(S, con, d, agora, saidas, j)
    local e = exige_jogo(S, con, j)
    if e then return saidas, e end
    local ok, err = partida.especializar(S, j.reino, d.ramo)
    if not ok then return saidas, erro(con, 'tecnologia', err) end
    aviso(saidas, M('tec.noticia.especializou', {reino = R(j.reino), ramo = '@tec.ramo.' .. tostring(d.ramo)}))
    difusao_sala(S, saidas)
end

-- manda colonos ocupar uma região livre vizinha (IA-07; humanos também)
function H.ocupar(S, con, d, agora, saidas, j)
    if d.itens ~= nil then
        local l, ei, volta = conferir_itens(S, con, j, d.itens, 'pagamento', true)
        if not l then devolver_itens(S, j, volta, 'ocupacao_recusada') return saidas, ei end
        d.itens = l
    end
    local e = exige_jogo(S, con, j)
    local dias, err
    if not e then
        dias, err = partida.ocupar(S, j.reino, d.regiao, itens_validos(d))
        if not dias then e = erro(con, 'ocupar', err) end
    end
    if e then
        devolver_pagamento(S, j, d, 'ocupacao_recusada')
        return saidas, e
    end
    aviso(saidas, M('ocupar.partiram', {reino = R(j.reino), regiao = '@regiao.' .. d.regiao, n = dias}))
    difusao_sala(S, saidas)
end

-- reconstrução de uma estrutura do mapa (v0.13, MUN-08). Humano: o pagamento JÁ saiu da fortaleza
function H.reconstruir(S, con, d, agora, saidas, j)
    if d.itens ~= nil then
        local l, ei, volta = conferir_itens(S, con, j, d.itens, 'pagamento', true)
        if not l then devolver_itens(S, j, volta, 'obra_recusada') return saidas, ei end
        d.itens = l
    end
    local e = exige_jogo(S, con, j)
    local est, err
    if not e then
        est, err = partida.reconstruir(S, j.reino, d.estrutura, itens_validos(d))
        if not est then e = erro(con, 'estrutura', err) end
    end
    if e then
        devolver_pagamento(S, j, d, 'obra_recusada')
        return saidas, e
    end
    aviso(saidas, M('estrutura.noticia.obra', {reino = R(j.reino), estrutura = '@' .. estruturas.chave_nome(est),
                                               regiao = '@regiao.' .. est.regiao, n = est.obra.fim - est.obra.inicio}))
    difusao_sala(S, saidas)
end

-- o defensor humano retirou o saque da fortaleza: vai com o exército (ou chega depois, se ele já voltou)
function H.saque_entregue(S, con, d, agora, saidas, j)
    if not (S.est and j.reino and type(d.itens) == 'table') then return end
    local itens = {}
    for i = 1, math.min(#d.itens, diplo.MAX_ITENS) do
        if type(d.itens[i]) == 'table' then itens[#itens + 1] = d.itens[i] end
    end
    local ex = S.est.guerra.exercitos[tonumber(d.exercito) or -1]
    if ex and ex.fase ~= 'fim' then
        guerra.adicionar_saque(ex, itens)
    else
        local dono = tostring(d.de or '')
        if reino_valido(S, dono) then
            diplo.novo_evento(S.diplo, {tipo = 'saque_chegou', de = j.reino, para = dono, chegada_tick = 0, itens = itens})
        end
    end
end

-- o defensor humano terminou a batalha dentro do DF dele (v0.12, GUE-07): resultado medido lá
function H.resultado_batalha(S, con, d, agora, saidas, j)
    local e = exige_jogo(S, con, j)
    if e then return saidas, e end
    local avisos, err = partida.resultado_batalha_df(S, j.reino, d)
    -- resposta para o cliente parar de reenviar (mesmo se o exército já não esperava: resultado repetido)
    saidas[#saidas + 1] = {para = con, tipo = 'resultado_ok', dados = {exercito = d.exercito}}
    if not avisos then return saidas end
    for _, a in ipairs(avisos) do
        if a.para then avisar_reino(S, saidas, a.para, a.msg) else aviso(saidas, a) end
    end
    S.territorios_mudaram = nil
    difusao_sala(S, saidas)
end

function H.pedir_relatorios(S, con, d, agora, saidas, j)
    if not (S.est and j.reino) then return end
    saidas[#saidas + 1] = {para = con, tipo = 'relatorios', dados = {lista = guerra.relatorios_de(S.est.guerra, j.reino)}}
end

-- resumo de mercadorias que o jogador tem para trocar (para os outros montarem pedidos)
function H.mercado(S, con, d, agora, saidas, j)
    if type(d.grupos) ~= 'table' then return end
    local g = {}
    for i = 1, math.min(#d.grupos, MAX_MERCADO) do g[i] = d.grupos[i] end
    j.mercado = g
    validacao.declarar_estoque(j, g, true)
end

-- v0.16 (ECO-06): o que a fortaleza tinha das chaves que vão sair agora (vem logo antes de uma ação com itens)
function H.estoque(S, con, d, agora, saidas, j)
    if type(d.grupos) ~= 'table' then return end
    local g = {}
    for i = 1, math.min(#d.grupos, diplo.MAX_ITENS) do g[i] = d.grupos[i] end
    validacao.declarar_estoque(j, g, false)
end

function H.pedir_mercado(S, con, d, agora, saidas, j)
    local grupos = {}
    for _, o in pairs(S.jogadores) do
        if o.reino == d.reino then grupos = o.mercado or {} end
    end
    local m = S.est and S.est.modelos[d.reino]
    if m then grupos = simulacao.mercado(m) end
    saidas[#saidas + 1] = {para = con, tipo = 'mercado', dados = {reino = d.reino, grupos = grupos}}
end

-- host escolhe a pasta de mundo a compartilhar
function H.definir_mundo(S, con, d, agora, saidas, j)
    if not j.host then return saidas, erro(con, 'nao_host', 'erro.so_host_mundo') end
    if S.fase ~= 'lobby' then return saidas, erro(con, 'fase', 'erro.mundo_so_lobby') end
    if not S.manifesto then return saidas, erro(con, 'sem_suporte', 'erro.sem_suporte_mundo') end
    local m, err = S.manifesto(d.pasta)
    if not m then return saidas, erro(con, 'mundo_invalido', err or 'erro.mundo_invalido') end
    m.versao = ((S.mundo and S.mundo.versao) or 0) + 1
    S.mundo, S.mundo_id = m, nil
    for _, o in pairs(S.jogadores) do
        o.pronto = false
        if not o.host then o.mundo_estado, o.mundo_progresso = nil, nil end
    end
    j.mundo_estado = 'ok'
    difusao_sala(S, saidas)
    aviso(saidas, M('aviso.mundo_definido', {pasta = m.pasta}))
end

function H.pedir_manifesto(S, con, d, agora, saidas, j)
    if not S.mundo then return saidas, erro(con, 'sem_mundo', 'erro.sem_mundo') end
    saidas[#saidas + 1] = {para = con, tipo = 'manifesto', dados = S.mundo}
end

function H.pedir_parte(S, con, d, agora, saidas, j)
    if not (S.mundo and S.ler_parte) or d.versao ~= S.mundo.versao then
        return saidas, erro(con, 'mundo_mudou', 'erro.mundo_mudou')
    end
    local bytes = S.ler_parte(S.mundo, d.arquivo, d.offset)
    if not bytes then return saidas, erro(con, 'parte_invalida', 'erro.trecho_invalido') end
    saidas[#saidas + 1] = {para = con, tipo = 'mundo_parte', dados = {arquivo = d.arquivo, offset = d.offset},
                           blob = bytes}
end

local ESTADOS_MUNDO = {ok = true, baixando = true, falta = true, erro = true}
function H.estado_mundo(S, con, d, agora, saidas, j)
    if not ESTADOS_MUNDO[d.estado] then return end
    local mudou = j.mundo_estado ~= d.estado
    j.mundo_estado = d.estado
    j.mundo_progresso = type(d.progresso) == 'number' and math.floor(d.progresso * 100) or nil
    if mudou or d.estado ~= 'baixando' then difusao_sala(S, saidas) end
end

-- depois de o DF ficar travado (ex.: carregando um mundo), não derruba ninguém por timeout
function renovar(S, agora)
    for _, id in pairs(S.conexoes) do
        local j = S.jogadores[id]
        if j then j.ultima_msg = agora end
    end
end

-- processa uma mensagem de uma conexão; retorna lista de saídas
function processar(S, con, msg, agora)
    local saidas = {}
    -- v0.16 (MP-09): limite de mensagens por conexão
    if S.limitar_taxa then
        S.taxas = S.taxas or {}
        local ctl = S.taxas[con] or {}
        S.taxas[con] = ctl
        if not validacao.dentro_da_taxa(ctl, agora) then
            if ctl.taxa.recusadas == 1 then return {erro(con, 'taxa', 'erro.muitas_mensagens')} end
            return saidas
        end
    end
    local handler = H[msg.tipo]
    if not handler then
        return {erro(con, 'tipo_desconhecido', M('erro.tipo_desconhecido', {tipo = tostring(msg.tipo)}))}
    end
    if msg.tipo == 'ola' then
        handler(S, con, msg.dados, agora, saidas)
        return saidas
    end
    local j = jogador_da_conexao(S, con)
    if not j then return {erro(con, 'nao_identificado', 'erro.nao_identificado')} end
    j.ultima_msg = agora
    -- v0.16 (MP-09): ação repetida (mesmo número ou menor) não tem efeito
    if validacao.ACOES_UNICAS[msg.tipo] then
        local ok, m = validacao.registrar_acao(j, msg.dados.acao, validacao.estrito(S))
        if not ok then
            return {erro(con, 'acao_' .. m, m == 'repetida' and 'erro.acao_repetida' or 'erro.acao_sem_numero')}
        end
    end
    local _, e = handler(S, con, msg.dados, agora, saidas, j)
    if e then saidas[#saidas + 1] = e end
    return saidas
end

-- a conexão caiu (ou o jogador saiu)
function desconectar(S, con, agora)
    local saidas = {}
    local j = jogador_da_conexao(S, con)
    S.conexoes[con] = nil
    if S.taxas then S.taxas[con] = nil end
    if not j then return saidas end
    if S.fase == 'lobby' then
        S.jogadores[j.id] = nil
        for i, id in ipairs(S.ordem) do if id == j.id then table.remove(S.ordem, i) break end end
        aviso(saidas, M('aviso.saiu', {nome = j.nome}))
    else
        j.conectado, j.ia = false, true
        aviso(saidas, M('aviso.desconectou', {nome = j.nome}))
        if regras.pausa_por_ausencia(S.regras) and #conectados(S) < min_jogadores(S) then
            aviso(saidas, M('aviso.jogadores_insuficientes'))
        end
    end
    difusao_sala(S, saidas)
    return saidas
end

-- conexões sem mensagens há muito tempo
function expiradas(S, agora)
    local lista = {}
    for con, id in pairs(S.conexoes) do
        local j = S.jogadores[id]
        if j and j.ultima_msg and agora - j.ultima_msg > P.TIMEOUT_SEGUNDOS then lista[#lista + 1] = con end
    end
    return lista
end

-- cópia para gravar no save do host (sem conexões; todos desconectados ao restaurar)
function para_salvar(S)
    local js = {}
    for id, j in pairs(S.jogadores) do
        js[#js + 1] = {id = id, nome = j.nome, token = j.token, reino = j.reino, host = j.host, tick = j.tick,
                       fortaleza = j.fortaleza, token_md5 = j.token_md5, ultima_acao = j.ultima_acao}
    end
    return {fase = S.fase, mundo_id = S.mundo_id, sala_id = S.sala_id, geracao = S.geracao, versao_mod = S.versao_mod, ordem = S.ordem, jogadores = js,
            proximo_id = S.proximo_id, janelas = S.janelas, territorios = S.territorios, mundo = S.mundo,
            diplo = diplo.para_salvar(S.diplo), regras = S.regras, est = partida.para_salvar(S.est)}
end

function restaurar(dados, config)
    local S = nova(config)
    if type(dados) ~= 'table' then return S end
    S.fase = dados.fase or 'lobby'
    S.mundo_id = dados.mundo_id or S.mundo_id
    S.sala_id = dados.sala_id or S.sala_id
    S.geracao = tonumber(dados.geracao) or 0
    S.proximo_id = dados.proximo_id or 1
    S.janelas = dados.janelas
    S.territorios = dados.territorios or S.territorios
    S.mundo = dados.mundo
    S.diplo = diplo.normalizar(dados.diplo)
    if dados.regras then S.regras = regras.normalizar(dados.regras, S.reinos_validos) end
    S.est = partida.normalizar(dados.est)
    for _, j in ipairs(dados.jogadores or {}) do
        j.conectado, j.pronto = false, false
        j.ia = S.fase ~= 'lobby'
        S.jogadores[j.id] = j
    end
    for _, id in ipairs(dados.ordem or {}) do
        if S.jogadores[id] then S.ordem[#S.ordem + 1] = id end
    end
    if S.fase == 'lobby' then
        -- no lobby, quem não está conectado sai da sala
        S.jogadores, S.ordem = {}, {}
    end
    return S
end

-------------------------------------------------------------------------------
-- Migração de host (MP-07, v0.16)
-------------------------------------------------------------------------------

-- cópia que o host manda aos clientes: igual ao save, mas os tokens só como hash e sem o log de decisões da IA
-- (só o host vê). Quem assumir a sala sobe a partida a partir dela.
function copia_para_clientes(S)
    local c = para_salvar(S)
    for _, j in ipairs(c.jogadores) do
        if j.token and S.hash then j.token_md5 = S.hash(j.token) end
        j.token = nil
    end
    if type(c.est) == 'table' then
        local est = {}
        for k, v in pairs(c.est) do est[k] = v end
        est.log = nil
        c.est = est
    end
    return c
end

-- quem assume: a sala volta da cópia com a geração seguinte; o novo host é o dono de `minha_hash` (hash do token
-- dele); o mundo compartilhado passa a ser a pasta local dele (os arquivos são os mesmos). Retorna S | nil, motivo
function assumir(copia, config, minha_hash, pasta_mundo)
    if type(copia) ~= 'table' or (copia.fase ~= 'jogo' and copia.fase ~= 'fim') then return nil, 'erro.sem_copia' end
    local eu
    for _, j in ipairs(copia.jogadores or {}) do if j.token_md5 and j.token_md5 == minha_hash then eu = j end end
    if not eu then return nil, 'erro.copia_sem_voce' end
    local S = restaurar(copia, config)
    S.geracao = (tonumber(copia.geracao) or 0) + 1
    S.substituida = nil
    for _, j in pairs(S.jogadores) do j.host = j.token_md5 ~= nil and j.token_md5 == minha_hash end
    if S.mundo and pasta_mundo then
        local m = {}
        for k, v in pairs(S.mundo) do m[k] = v end
        m.pasta = pasta_mundo
        S.mundo = m
    end
    return S
end

-- sucessor sugerido se o host cair: o primeiro humano da ordem de entrada que não é o host
function sucessor(copia)
    local por_id = {}
    for _, j in ipairs((copia or {}).jogadores or {}) do por_id[j.id] = j end
    for _, id in ipairs((copia or {}).ordem or {}) do
        local j = por_id[id]
        if j and not j.host and j.reino then return j end
    end
end
