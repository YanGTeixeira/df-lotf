--@ module = true
-- Orquestra o multiplayer dentro do DF:
--  * host: roda o servidor da sala (lógica em sala.lua) e também se conecta a ele como cliente local;
--  * cliente: conecta, envia o relógio a cada segundo e obedece à sincronia (pausa quando bloqueado);
--  * mundo compartilhado: o host escolhe uma pasta de mundo e os clientes baixam uma cópia (mundo.lua).
-- Tudo é conduzido por um timer de quadros, que roda com o jogo pausado e também na tela de título.
--
-- A sala funciona desde a tela de título (este arquivo fica em scripts_modinstalled) e continua ligada
-- ao carregar/sair de uma fortaleza. Como o DFHack usa cópias diferentes do mod na tela de título
-- (mods/) e dentro do mundo (data/installed_mods/), o estado em memória fica em package.loaded,
-- compartilhado pelas duas cópias.

local P = reqscript('internal/terra-media/protocolo')
local sala = reqscript('internal/terra-media/sala')
local rede = reqscript('internal/terra-media/rede')
local mundo = reqscript('internal/terra-media/mundo')
local adaptador = reqscript('internal/terra-media/df_adaptador')
local reinos = reqscript('internal/terra-media/reinos')
local texto = reqscript('internal/terra-media/texto')
local idioma = reqscript('internal/terra-media/idioma')
local regras_mod = reqscript('internal/terra-media/regras')
local guerra = reqscript('internal/terra-media/guerra')
local simulacao = reqscript('internal/terra-media/simulacao')
local tecnologias = reqscript('internal/terra-media/tecnologias')
local batalha_df = reqscript('internal/terra-media/batalha_df')
local convite = reqscript('internal/terra-media/convite')
local validacao = reqscript('internal/terra-media/validacao')

-- mensagens (chave + parâmetros); `M` neste arquivo é o estado do multiplayer
local Msg = idioma.M
local function R(id) return '@reino.' .. tostring(id) end

ARQUIVO_JOGADOR = 'jogador.json'   -- config deste jogador (papel, endereço, token)
ARQUIVO_SALA = 'sala.json'         -- estado da sala (só no host)
ARQUIVO_COPIA = 'sala_copia.json'  -- v0.16: cópia da sala que o host manda (clientes; para assumir se ele cair)
ARQUIVO_SALA_ANTIGA = 'sala_antiga.json'   -- sala de um host que passou a jogar na sala assumida por outro
ARQUIVO_UPNP = 'upnp.json'         -- resultado de rede/abrir_porta.ps1
ARQUIVO_TUNEL = 'tunel.json'       -- resultado de rede/tunel.ps1
INTERVALO_COPIA = 20.0          -- host: cópia da sala para os clientes (partida em rede)
MIGRAR_APOS = 60.0              -- cliente: host sumido por isso (com cópia) = oferecer "assumir a sala"
INTERVALO_ARQUIVOS_REDE = 2.0   -- host esperando o resultado do script de UPnP / túnel
INTERVALO_RELOGIO = 1.0
INTERVALO_RECONEXAO = 10.0      -- dobra a cada falha, até INTERVALO_RECONEXAO_MAX
INTERVALO_RECONEXAO_MAX = 120.0
MAX_FALHAS_AUTO = 5             -- depois disso só reconecta pelo botão (connect() trava o jogo)
INTERVALO_SALVAR = 5.0
INTERVALO_DIFUSAO = 5.0
INTERVALO_PROGRESSO = 1.0
INTERVALO_MERCADO = 60.0        -- envia o resumo de mercadorias desta fortaleza
CHAVE_EVENTOS = 'terra-media/eventos-aplicados'   -- no save da fortaleza: ids de eventos já aplicados
CHAVE_FORA = 'terra-media/soldados-fora'           -- no save da fortaleza: unidades que estão num exército
CHAVE_INVASOES = 'terra-media/invasoes'            -- no save da fortaleza: batalhas no DF em curso (v0.12)
INTERVALO_INVASAO = 600         -- ticks do DF entre medições da batalha (meio dia)
INTERVALO_REENVIO = 10.0        -- segundos entre reenvios de um resultado ainda não confirmado
MAX_EVENTOS_LEMBRADOS = 300
LACUNA_SEGUNDOS = 3.0           -- intervalo entre quadros acima disso = o DF ficou travado (carregando)
MAX_LOG = 60

local RT = package.loaded['terra-media/multiplayer-rt'] or {geracao = 0}
package.loaded['terra-media/multiplayer-rt'] = RT

M = RT.M

local function definir_M(novo)
    RT.M = novo
    M = novo
end

local function controle()
    if not adaptador.jogo_carregado() then return nil end
    local ok, c = pcall(reqscript, 'terra-media')
    return ok and c or nil
end

local function caminho(arquivo) return adaptador.pasta_estado() .. arquivo end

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
        -- mundo compartilhado (cliente)
        mundo_versao = nil, dl = nil, parte_pendente = nil, ultimo_progresso = 0, mundo_local = nil,
        -- comércio
        ultimo_mercado = -1e9, mercados = {},
        -- partida (placar, histórico, log da IA)
        historico = nil, log_ia = nil, fase_anterior = nil,
        log = {}, ultimo_erro = nil,
        -- v0.16: internet (convite, cópia da sala, migração)
        copia = nil, ultima_copia = -1e9, desconectado_desde = nil, aviso_host_caiu = false, sala_migrada = nil,
        espera_rede = nil, ultima_leitura_rede = 0, ip_req = nil, ip_publico = nil, ip_local = nil, estado_alcance = nil,
    }
end

local function gerar_token()
    local t = {}
    for i = 1, 24 do t[i] = string.char(97 + math.random(0, 25)) end
    return table.concat(t)
end

-- msg: mensagem {k, p} (traduzida na hora de mostrar) ou texto livre (ex.: conversa)
local function registrar(msg, cor)
    if not M then return end
    table.insert(M.log, {msg = msg, cor = cor or COLOR_WHITE})
    while #M.log > MAX_LOG do table.remove(M.log, 1) end
end

-- troca ids de reino ("gondor") pelos nomes ("Gondor") em textos antigos (saves anteriores à v0.5)
function com_nomes(msg)
    msg = tostring(msg)
    for _, id in ipairs(reinos.ORDEM) do
        msg = msg:gsub('%f[%w_]' .. id .. '%f[^%w_]', reinos.REINOS[id].nome)
    end
    return msg
end

local function anunciar(msg, cor)
    if not idioma.eh_mensagem(msg) then msg = com_nomes(msg) end
    registrar(msg, cor)
    adaptador.anunciar(texto.t(idioma.L('sala.prefixo_anuncio') .. idioma.ler(msg)), cor)
end

local function salvar_config()
    adaptador.gravar_json(caminho(ARQUIVO_JOGADOR), M.config)
end

local function offline() return M and M.config and M.config.modo == 'offline' end
-- v0.16: partida pela internet (a sala confere carga, pagamentos e tropas)
local function modo_estrito()
    local r = M and M.snapshot and M.snapshot.regras
    return r and r.modo == 'internet'
end

-------------------------------------------------------------------------------
-- Servidor (host)
-------------------------------------------------------------------------------

local function config_sala()
    local fs, base = adaptador.sistema_arquivos(), adaptador.pasta_saves()
    return {
        mundo_id = adaptador.id_mundo(), versao_mod = P.VERSAO_MOD, segredo_host = M.config.segredo,
        reinos_validos = reinos.ORDEM, gerar_token = gerar_token, regras = M.config.regras,
        sala_id = M.config.sala_id, hash = adaptador.hash, limitar_taxa = not offline(),
        manifesto = function(pasta)
            if not mundo.nome_seguro(pasta) then return nil, Msg('erro.nome_pasta') end
            return mundo.manifesto(fs, base, pasta)
        end,
        ler_parte = function(m, indice, offset) return mundo.ler_parte(fs, base, m, indice, offset) end,
    }
end

local function salvar_sala()
    adaptador.gravar_json(caminho(ARQUIVO_SALA), sala.para_salvar(M.S))
    M.sala_suja = false
end

local function servidor_enviar(saidas)
    for _, s in ipairs(saidas) do
        local linha = P.codificar(s.tipo, s.dados)
        if s.para == 'todos' then
            for con in pairs(M.S.conexoes) do M.servidor:enviar(con, linha) end
        else
            M.servidor:enviar(s.para, linha)
            if s.blob then M.servidor:enviar_blob(s.para, s.blob) end
        end
        if s.tipo == 'sala' then M.sala_suja = true end
    end
end

local function servidor_passo(agora)
    local srv = M.servidor
    srv:aceitar()
    for con, c in pairs(srv.conexoes) do
        for _, item in ipairs(c:receber()) do
            if type(item) == 'string' then
                local msg, err = P.decodificar(item)
                if msg then
                    servidor_enviar(sala.processar(M.S, con, msg, agora))
                else
                    srv:enviar(con, P.codificar('erro', {codigo = 'mensagem_invalida', mensagem = err}))
                end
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
        salvar_sala()
        M.ultimo_salvar = agora
    end
    -- v0.16 (MP-07): a cópia da sala vai para os clientes; se o host cair, um deles assume a partir dela
    if M.S.fase ~= 'lobby' and not offline() and agora - M.ultima_copia >= INTERVALO_COPIA then
        M.ultima_copia = agora
        servidor_enviar({{para = 'todos', tipo = 'copia_sala', dados = sala.copia_para_clientes(M.S)}})
    end
end


local function iniciar_servidor(porta)
    local ok, srv
    if offline() then
        ok, srv = true, rede.ServidorLocal{}          -- sem rede: nenhuma porta é aberta
    else
        ok, srv = pcall(rede.Servidor, {porta = porta})
    end
    if not ok then return false, Msg('erro.abrir_porta', {porta = porta, erro = tostring(srv)}) end
    M.servidor = srv
    M.S = sala.restaurar(adaptador.ler_json(caminho(ARQUIVO_SALA)), config_sala())
    return true
end

-------------------------------------------------------------------------------
-- Cliente
-------------------------------------------------------------------------------

local function cliente_enviar(tipo, dados)
    if not (M and M.con and M.con.viva) then return false end
    if validacao.ACOES_UNICAS[tipo] and type(dados) == 'table' then
        -- v0.16 (MP-09): número crescente por jogador; a sala recusa uma ação repetida
        M.config.acao_n = (tonumber(M.config.acao_n) or 0) + 1
        dados.acao = M.config.acao_n
        salvar_config()
    end
    M.seq = M.seq + 1
    return M.con:enviar(P.codificar(tipo, dados, M.seq))
end

local function meu_jogador()
    if not (M.snapshot and M.meu_id) then return nil end
    for _, j in ipairs(M.snapshot.jogadores) do
        if j.id == M.meu_id then return j end
    end
end

local function mundo_id_local()
    return adaptador.jogo_carregado() and adaptador.id_mundo() or nil
end

local function enviar_ola()
    local f = adaptador.info_fortaleza_opcional()
    cliente_enviar('ola', {
        nome = texto.limpar_utf8(M.config.nome or ''), token = M.config.token, segredo = M.config.segredo,
        versao_mod = P.VERSAO_MOD, mundo_id = mundo_id_local(), geracao = M.config.geracao,
        fortaleza = f and {site_id = f.site_id, nome = f.site_nome, raca = f.raca} or nil,
    })
end

local function aplicar_sincronia(sinc)
    M.sincronia = sinc
    local motivo = sinc.bloqueado and sinc.motivo or nil
    if motivo ~= M.bloqueado_anunciado then
        if motivo == 'adiantado' then
            anunciar(Msg('sinc.aviso_adiantado', {n = sinc.janela_dias or '?',
                quem = sinc.esperando or '@geral.outro_reino'}), COLOR_YELLOW)
        elseif motivo == 'aguardando_jogadores' then
            anunciar(Msg('sinc.aviso_jogadores'), COLOR_YELLOW)
        elseif motivo == 'aguardando_embarque' then
            anunciar(Msg('sinc.aviso_embarque', {quem = sinc.esperando or '@geral.um_jogador'}), COLOR_YELLOW)
        elseif motivo == nil and M.bloqueado_anunciado then
            anunciar(Msg('sinc.aviso_liberado'), COLOR_LIGHTGREEN)
        end
        M.bloqueado_anunciado = motivo
    end
end

-- mundo compartilhado ---------------------------------------------------------

local function informar_mundo(estado, progresso)
    cliente_enviar('estado_mundo', {estado = estado, progresso = progresso})
end

-- a sala anunciou um mundo (novo ou o mesmo): pede o manifesto se ainda não tratamos esta versão
local function verificar_mundo_da_sala()
    local m = M.snapshot and M.snapshot.mundo
    if not m or M.mundo_versao == m.versao then return end
    M.mundo_versao, M.dl, M.parte_pendente, M.mundo_local = m.versao, nil, nil, nil
    if M.papel == 'host' and not RT.forcar_download then
        M.mundo_local = m.pasta          -- o mundo da sala é uma pasta deste computador
        informar_mundo('ok', 1)
        return
    end
    cliente_enviar('pedir_manifesto', {})
end

local function iniciar_download(m)
    if not mundo.manifesto_valido(m) then
        informar_mundo('erro')
        anunciar(Msg('mundo.invalido_host'), COLOR_LIGHTRED)
        return
    end
    local fs, base = adaptador.sistema_arquivos(), adaptador.pasta_saves()
    local pasta, ja_tem = mundo.destino(fs, base, m, RT.forcar_download)
    if ja_tem then
        M.mundo_local = pasta
        M.config.mundo_local = pasta
        salvar_config()
        informar_mundo('ok', 1)
        registrar(Msg('mundo.ja_tem', {pasta = pasta}), COLOR_LIGHTGREEN)
        return
    end
    M.dl = mundo.novo_download(fs, base, m, pasta)
    informar_mundo('baixando', 0)
    anunciar(Msg('mundo.baixando', {mb = math.ceil(m.total / 1048576), pasta = pasta}), COLOR_LIGHTCYAN)
end

local function download_passo(agora)
    local dl = M.dl
    if not dl or dl.concluido then return end
    for _, p in ipairs(mundo.proximos_pedidos(dl)) do
        cliente_enviar('pedir_parte', {arquivo = p.arquivo, offset = p.offset, versao = M.mundo_versao})
    end
    if agora - M.ultimo_progresso >= INTERVALO_PROGRESSO then
        M.ultimo_progresso = agora
        informar_mundo('baixando', mundo.progresso(dl))
    end
end

local function receber_blob(bytes)
    local d = M.parte_pendente
    M.parte_pendente = nil
    local dl = M.dl
    if not (d and dl) then return end
    local fim = mundo.receber_parte(dl, d, bytes)
    if dl.erro then
        anunciar(Msg('mundo.erro_download', {erro = dl.erro}), COLOR_LIGHTRED)
        informar_mundo('erro')
        M.dl, M.mundo_versao = nil, nil    -- tenta de novo na próxima atualização da sala
    elseif fim then
        M.mundo_local, M.dl = dl.pasta, nil
        M.config.mundo_local = dl.pasta
        salvar_config()
        informar_mundo('ok', 1)
        -- a lista de mundos do DF é recarregada pelo início direto (passa por "Criar novo mundo"): sem reiniciar
        anunciar(Msg('mundo.baixado', {pasta = dl.pasta}), COLOR_LIGHTGREEN)
    end
end

-- eventos com data (caravanas, devoluções) -------------------------------------

-- guerra (v0.9) ------------------------------------------------------------------

local function soldados_fora()
    return adaptador.ler_dados(CHAVE_FORA, {ids = {}}) or {ids = {}}
end

local function marcar_fora(ids, fora)
    local reg = soldados_fora()
    local conjunto = {}
    for _, id in ipairs(reg.ids) do conjunto[id] = true end
    for _, id in ipairs(ids) do conjunto[id] = fora or nil end
    reg.ids = {}
    for id in pairs(conjunto) do reg.ids[#reg.ids + 1] = id end
    table.sort(reg.ids)
    adaptador.salvar_dados(CHAVE_FORA, reg)
end

-- sobras de suprimento voltam como comida/bebida do catálogo
local function devolver_suprimentos(sobras)
    local itens = simulacao.itens_de_renda({alimentos = sobras.alimentos or 0, bebida = sobras.bebida or 0}, {})
    return adaptador.criar_itens(itens)
end

EVENTO_GUERRA = {}
function EVENTO_GUERRA.retorno(ev)
    local vivos = adaptador.devolver_unidades(ev.vivos or {})
    local mortos, no_df = {}, {}
    for _, m in ipairs(ev.mortos or {}) do
        -- v0.12: quem caiu na batalha dentro do DF do inimigo volta sem o equipamento (ficou no campo de lá)
        table.insert(m.motivo == 'batalha_df' and no_df or mortos, m.uid)
    end
    local corpos = adaptador.devolver_unidades(mortos, true) + adaptador.devolver_unidades(no_df, true, true)
    local todos = {}
    for _, id in ipairs(ev.vivos or {}) do todos[#todos + 1] = id end
    for _, id in ipairs(mortos) do todos[#todos + 1] = id end
    for _, id in ipairs(no_df) do todos[#todos + 1] = id end
    marcar_fora(todos, false)
    local n = adaptador.criar_itens(ev.itens or {})
    devolver_suprimentos(ev.sobras or {})
    if ev.recusado then
        anunciar(Msg('evento.exercito_recusado', {n = vivos}), COLOR_YELLOW)
    else
        anunciar(Msg('evento.exercito_chegou', {n = vivos, mortos = corpos, itens = n}), COLOR_LIGHTGREEN)
    end
end
function EVENTO_GUERRA.baixas(ev)
    local k = adaptador.matar_defensores(tonumber(ev.n) or 0)
    anunciar(Msg('evento.baixas', {de = R(ev.de), n = k}), COLOR_LIGHTRED)
end
function EVENTO_GUERRA.saque(ev)
    local itens = adaptador.retirar_mercadorias(ev.linhas or {}, texto.para_utf8) or {}
    cliente_enviar('saque_entregue', {exercito = ev.exercito, itens = itens, de = ev.de})
    anunciar(Msg('evento.saqueado', {de = R(ev.de), n = #itens}), COLOR_LIGHTRED)
end
function EVENTO_GUERRA.saque_chegou(ev)
    local n = adaptador.criar_itens(ev.itens or {})
    anunciar(Msg('evento.saque_chegou', {de = R(ev.de), n = n}), COLOR_LIGHTGREEN)
end

-- evento aleatório ou histórico (v0.10, PRO-07): o efeito acontece de verdade na fortaleza
function EVENTO_GUERRA.acontecimento(ev)
    local criados = #(ev.itens or {}) > 0 and adaptador.criar_itens(ev.itens) or 0
    local perdidos = ev.perda and adaptador.perder_itens(ev.perda.cat, tonumber(ev.perda.frac) or 0) or 0
    local mortos = (tonumber(ev.mortos) or 0) > 0 and adaptador.matar_defensores(tonumber(ev.mortos)) or 0
    local doentes = (tonumber(ev.doenca) or 0) > 0 and adaptador.adoecer(tonumber(ev.doenca)) or 0
    local migrantes = ev.migrantes and adaptador.chamar_migrantes() or false
    if type(ev.humor) == 'table' then
        adaptador.afetar_humor(tonumber(ev.humor.estresse) or 0, ev.humor.pensamento, ev.humor.emocao,
                               tonumber(ev.humor.fracao) or 1)
    end
    local ruim = mortos > 0 or perdidos > 0 or doentes > 0
    if ev.msg then anunciar(ev.msg, ruim and COLOR_LIGHTRED or COLOR_LIGHTCYAN) end
    if criados > 0 or perdidos > 0 or mortos > 0 or doentes > 0 or migrantes then
        anunciar(Msg('evento.acontecimento_efeito', {itens = criados, perdidos = perdidos, mortos = mortos,
                                                     doentes = doentes,
                                                     migrantes = migrantes and '@evento.migrantes_chegando' or ''}),
                 COLOR_GREY)
    end
end

-- tecnologia concluída (v0.11, PRO-03): receitas liberadas no DF e treino dos especialistas
function EVENTO_GUERRA.tecnologia(ev)
    local t = tecnologias.obter(ev.tec)
    if not t then return end
    sincronizar_receitas(true)
    local treinados = t.habilidade and adaptador.treinar(t.habilidade.grupo, t.habilidade.niveis) or 0
    anunciar(Msg('tec.aviso.concluida', {tec = '@tec.' .. t.id .. '.nome', receitas = #(t.receitas or {}),
                                         treinados = treinados}), COLOR_LIGHTGREEN)
end

-- artefato chegou (concedido por tecnologia ou herdado de um reino derrotado): a peça obra-prima aparece (v0.13)
function EVENTO_GUERRA.artefato(ev)
    adaptador.criar_itens(ev.itens or {})
    anunciar(Msg('artefato.aviso.chegou', {artefato = '@artefato.' .. tostring(ev.artefato) .. '.nome'}), COLOR_LIGHTGREEN)
end
-- artefato perdido (saque da capital, derrota): a peça sai da fortaleza
function EVENTO_GUERRA.perder_artefato(ev)
    adaptador.remover_artefato(ev.artefato)
    anunciar(Msg('artefato.aviso.perdido', {artefato = '@artefato.' .. tostring(ev.artefato) .. '.nome', reino = R(ev.de)}),
             COLOR_LIGHTRED)
end

-- Guerra II (v0.12): batalha dentro do DF ----------------------------------------
-- O exército inimigo chegou à nossa fortaleza: os soldados dele viram invasores no mapa (GUE-07). A cada meio dia
-- os invasores fora de combate marcham até a fortaleza e a batalha é medida (batalha_df.avaliar). No fim, os
-- sobreviventes deixam o mapa e o resultado vai para a sala (reenviado até ela confirmar).

local function invasoes()
    local r = adaptador.ler_dados(CHAVE_INVASOES, nil) or {}
    r.lista, r.pendentes = r.lista or {}, r.pendentes or {}
    return r
end

local function uids_de(inv)
    local l = {}
    for _, u in ipairs(inv.unidades or {}) do l[#l + 1] = u.uid end
    return l
end

local function enviar_resultado(reg, resultado)
    reg.pendentes[#reg.pendentes + 1] = resultado
    RT.reenvio = nil
end

function EVENTO_GUERRA.invasao(ev)
    local inv = type(ev.invasao) == 'table' and ev.invasao or {}
    local reg = invasoes()
    for _, i in ipairs(reg.lista) do if i.exercito == ev.exercito then return end end
    for _, s in ipairs(inv.tropas or {}) do
        if s.tipo then s.titulo = texto.t(idioma.L('tropa.' .. s.tipo .. '.nome')) end
    end
    local unidades = adaptador.jogo_carregado() and adaptador.criar_invasores(inv) or {}
    if #unidades == 0 then
        -- não deu para criar ninguém (sem borda alcançável, raça ausente): a sala resolve como batalha estratégica
        enviar_resultado(reg, {exercito = ev.exercito, falhou = true})
        adaptador.salvar_dados(CHAVE_INVASOES, reg)
        anunciar(Msg('evento.invasao_falhou', {de = R(ev.de)}), COLOR_YELLOW)
        return
    end
    local def = adaptador.defensores_no_mapa()
    reg.lista[#reg.lista + 1] = {exercito = ev.exercito, de = ev.de, objetivo = inv.objetivo, recuo = inv.recuo,
        limite = inv.limite, tick0 = adaptador.tick_absoluto(), unidades = unidades, defensores = def}
    adaptador.salvar_dados(CHAVE_INVASOES, reg)
    adaptador.guiar_invasores(uids_de(reg.lista[#reg.lista]))
    anunciar(Msg(inv.objetivo == 'sitiar' and 'evento.cerco_df' or 'evento.invasao_df',
                 {de = R(ev.de), n = #unidades, dias = inv.limite or batalha_df.LIMITE_DIAS}), COLOR_LIGHTRED)
    adaptador.pausar()
end

-- a sala encerrou a batalha antes (paz, alvo perdido, plano B): os invasores que restam vão embora
function EVENTO_GUERRA.fim_invasao(ev)
    local reg = invasoes()
    for i = #reg.lista, 1, -1 do
        local inv = reg.lista[i]
        if inv.exercito == ev.exercito then
            local n = adaptador.retirar_invasores(uids_de(inv))
            table.remove(reg.lista, i)
            anunciar(Msg('evento.invasao_encerrada', {de = R(ev.de), n = n}), COLOR_YELLOW)
        end
    end
    adaptador.salvar_dados(CHAVE_INVASOES, reg)
end

-- GUE-10 no DF: a capital foi devastada
function EVENTO_GUERRA.destruicao(ev)
    local k = adaptador.destruir_estruturas(tonumber(ev.n) or 0)
    anunciar(Msg('evento.destruicao', {de = R(ev.de), n = k}), COLOR_LIGHTRED)
end

-- mede as batalhas em curso; termina as que acabaram
local function invasao_passo(agora)
    if not adaptador.jogo_carregado() then return end
    if RT.ultima_invasao and agora - RT.ultima_invasao < 1 then return end
    RT.ultima_invasao = agora
    local reg = invasoes()
    if #reg.lista == 0 and #reg.pendentes == 0 then return end
    local mudou = false
    local tick = adaptador.tick_absoluto()
    for i = #reg.lista, 1, -1 do
        local inv = reg.lista[i]
        if tick - (inv.ultimo or 0) >= INTERVALO_INVASAO then
            inv.ultimo, mudou = tick, true
            local uids = uids_de(inv)
            adaptador.guiar_invasores(uids)
            local est = adaptador.estado_invasores(uids)
            local dias = math.max(0, (tick - (inv.tick0 or tick)) / adaptador.TICKS_POR_DIA)
            local dm = adaptador.contar_mortos(inv.defensores)
            local r = batalha_df.avaliar({n = #uids, vivos = #est.vivos, dias = dias, defensores = #inv.defensores,
                                          defensores_mortos = dm, recuo = inv.recuo, limite = inv.limite})
            if r then
                local k_de = {}
                for _, u in ipairs(inv.unidades) do k_de[u.uid] = u.k end
                local mortos = {}
                for _, uid in ipairs(est.mortos) do mortos[#mortos + 1] = k_de[uid] end
                local sairam = adaptador.retirar_invasores(uids)
                enviar_resultado(reg, {exercito = inv.exercito, vitoria = r.vitoria, motivo = r.motivo, mortos = mortos,
                                       perdas_d = dm, defensores = #inv.defensores, n = #uids, dias = math.floor(dias)})
                table.remove(reg.lista, i)
                anunciar(Msg(r.vitoria and 'evento.invasao_perdida' or 'evento.invasao_vencida',
                             {de = R(inv.de), mortos = #mortos, perdas = dm, sairam = sairam,
                              motivo = '@batalha_df.motivo.' .. r.motivo}),
                         r.vitoria and COLOR_LIGHTRED or COLOR_LIGHTGREEN)
            end
        end
    end
    if #reg.pendentes > 0 and (not RT.reenvio or agora - RT.reenvio >= INTERVALO_REENVIO) then
        RT.reenvio = agora
        for _, res in ipairs(reg.pendentes) do cliente_enviar('resultado_batalha', res) end
    end
    if mudou then adaptador.salvar_dados(CHAVE_INVASOES, reg) end
end

-- a sala recebeu o resultado: para de reenviar
function confirmar_resultado(d)
    if not adaptador.jogo_carregado() then return end
    local reg = invasoes()
    for i = #reg.pendentes, 1, -1 do
        if reg.pendentes[i].exercito == d.exercito then table.remove(reg.pendentes, i) end
    end
    adaptador.salvar_dados(CHAVE_INVASOES, reg)
end

-- batalhas em curso nesta fortaleza (para o painel): {{de, vivos, total, dias, limite}}
function batalhas_em_curso()
    if not adaptador.jogo_carregado() then return {} end
    local l = {}
    local tick = adaptador.tick_absoluto()
    for _, inv in ipairs(invasoes().lista) do
        local uids = uids_de(inv)
        l[#l + 1] = {de = inv.de, vivos = #adaptador.estado_invasores(uids).vivos, total = #uids,
                     dias = math.floor((tick - (inv.tick0 or tick)) / adaptador.TICKS_POR_DIA), limite = inv.limite}
    end
    return l
end

-- receitas do DF que dependem de tecnologia (P-04): bloqueadas enquanto o reino não as pesquisou, numa partida
-- com tecnologias. Fora de partida (ou sem a regra) tudo volta ao normal. forcar: refaz mesmo sem mudança
function sincronizar_receitas(forcar)
    M = RT.M
    if not adaptador.jogo_carregado() then return end
    local snap = M and M.snapshot
    local eu = M and meu_jogador()
    local bloqueadas = {}
    local p = snap and snap.partida
    if snap and (snap.fase == 'jogo' or snap.fase == 'fim') and p and p.tecnologias ~= false and eu and eu.reino then
        local t = (p.tec or {})[eu.reino] or {}
        if snap.fase == 'jogo' then bloqueadas = tecnologias.receitas_bloqueadas(t.feitas or {}) end
    end
    local assinatura = {}
    for r in pairs(bloqueadas) do assinatura[#assinatura + 1] = r end
    table.sort(assinatura)
    local a = table.concat(assinatura, ',')
    if not forcar and RT.receitas_assinatura == a then return end
    RT.receitas_assinatura = a
    pcall(adaptador.definir_receitas, bloqueadas)
end

-- partida acabou ou saímos da sala: todos os soldados que estavam fora voltam para casa
function recuperar_soldados()
    if not adaptador.jogo_carregado() then return 0 end
    local reg = soldados_fora()
    if #reg.ids == 0 then return 0 end
    local n = adaptador.devolver_unidades(reg.ids)
    adaptador.salvar_dados(CHAVE_FORA, {ids = {}})
    if n > 0 then anunciar(Msg('evento.soldados_voltaram', {n = n}), COLOR_LIGHTGREEN) end
    return n
end

local function eventos_aplicados()
    return adaptador.ler_dados(CHAVE_EVENTOS, {ids = {}}) or {ids = {}}
end

local function aplicar_evento(ev, registro)
    local ja = false
    for _, id in ipairs(registro.ids) do if id == ev.id then ja = true break end end
    if not ja and ev.tipo == 'parcela' then
        -- parcela de um acordo comercial: retira da fortaleza e manda a caravana sozinho
        local itens = adaptador.retirar_mercadorias(ev.linhas or {}, texto.para_utf8)
        if itens and cliente_enviar('enviar_caravana', {para = ev.destino, itens = itens, acordo = ev.acordo}) then
            anunciar(Msg('evento.parcela_enviada', {reino = R(ev.destino), n = #itens}), COLOR_LIGHTGREEN)
        else
            if itens then adaptador.criar_itens(itens) end
            cliente_enviar('acordo_falhou', {id = ev.acordo})
            anunciar(Msg('evento.parcela_falhou', {reino = R(ev.destino)}), COLOR_LIGHTRED)
        end
        table.insert(registro.ids, ev.id)
        adaptador.salvar_dados(CHAVE_EVENTOS, registro)
    elseif not ja and EVENTO_GUERRA[ev.tipo] then
        EVENTO_GUERRA[ev.tipo](ev)
        table.insert(registro.ids, ev.id)
        while #registro.ids > MAX_EVENTOS_LEMBRADOS do table.remove(registro.ids, 1) end
        adaptador.salvar_dados(CHAVE_EVENTOS, registro)
    elseif not ja then
        local n = adaptador.criar_itens(ev.itens or {})
        if ev.tipo == 'caravana' then
            anunciar(Msg('evento.caravana', {de = R(ev.de), n = n}), COLOR_LIGHTGREEN)
        elseif ev.tipo == 'renda' then
            anunciar(Msg('evento.renda', {n = n}), COLOR_LIGHTGREEN)
        elseif ev.tipo == 'devolucao' then
            local motivo = tostring(ev.motivo or 'desconhecido'):gsub(' ', '_')   -- saves antigos usavam espaços
            anunciar(Msg('evento.devolucao', {motivo = '@devolucao.' .. motivo, n = n}), COLOR_YELLOW)
        end
        table.insert(registro.ids, ev.id)
        while #registro.ids > MAX_EVENTOS_LEMBRADOS do table.remove(registro.ids, 1) end
        adaptador.salvar_dados(CHAVE_EVENTOS, registro)
    end
    cliente_enviar('evento_ok', {id = ev.id})
end

local function mercado_passo(agora)
    if not adaptador.jogo_carregado() or not (M.snapshot and M.snapshot.fase == 'jogo') then return end
    if agora - M.ultimo_mercado < INTERVALO_MERCADO then return end
    M.ultimo_mercado = agora
    local grupos = {}
    for i, g in ipairs(adaptador.listar_mercadorias()) do
        if i > 80 then break end
        grupos[i] = {chave = g.chave, nome = texto.para_utf8(g.nome), quantidade = g.quantidade, valor = g.valor,
                     pilhas = g.pilhas}
    end
    cliente_enviar('mercado', {grupos = grupos})
end

-- mensagens do servidor ---------------------------------------------------------

local TRATAR = {}
function TRATAR.bem_vindo(d)
    M.meu_id = d.jogador_id
    M.config.token = d.token
    M.config.geracao = d.sala and d.sala.geracao or M.config.geracao
    M.config.sala_id = d.sala and d.sala.sala_id or M.config.sala_id
    M.config.acao_n = math.max(tonumber(M.config.acao_n) or 0, tonumber(d.ultima_acao) or 0)
    M.desconectado_desde, M.aviso_host_caiu, M.sala_migrada = nil, false, nil
    salvar_config()
    M.snapshot = d.sala
    M.ultimo_erro = nil
    M.mundo_versao = nil   -- reavalia o mundo da sala a cada (re)conexão
    -- se esta fortaleza já tinha um reino escolhido, pede o mesmo na sala
    local eu = meu_jogador()
    local ctl = controle()
    local e = ctl and ctl.obter_estado()
    if d.sala.fase == 'lobby' and eu and not eu.reino and e and e.reino then
        cliente_enviar('escolher_reino', {reino = e.reino})
    end
    verificar_mundo_da_sala()
end
local function abrir_placar()
    pcall(function() dfhack.run_script('terra-media/placar') end)
end

function TRATAR.sala(d)
    local antes = M.snapshot and M.snapshot.fase
    M.snapshot = d
    if d.fase == 'jogo' and antes == 'lobby' and not adaptador.jogo_carregado() then
        -- início direto (v0.8): o mod leva o jogador até a fortaleza do seu reino
        anunciar(Msg('sala.indo_fortaleza'), COLOR_LIGHTCYAN)
        dfhack.timeout(30, 'frames', function()
            local ok, err = ir_para_fortaleza()
            if not ok then anunciar(err, COLOR_YELLOW) end
        end)
    end
    if d.fase == 'fim' and antes == 'jogo' then
        recuperar_soldados()
        local res = d.partida and d.partida.resultado
        local v = res and res.vencedores or {}
        anunciar(Msg('aviso.fim_partida', {reino = R(v[1] or '?'), n = #v}), COLOR_YELLOW)
        if adaptador.jogo_carregado() then abrir_placar() end
    end
    local eu = meu_jogador()
    local ctl = controle()
    if eu and eu.reino and ctl then
        local e = ctl.obter_estado()
        if e and e.reino ~= eu.reino then ctl.escolher_reino(eu.reino) end
    end
    verificar_mundo_da_sala()
    pcall(sincronizar_receitas)
end
function TRATAR.manifesto(d)
    if M.dl and M.dl.m.versao == d.versao then return end   -- manifesto repetido: download já em andamento
    if d.versao ~= M.mundo_versao then return end            -- resposta atrasada de um mundo antigo
    iniciar_download(d)
end
function TRATAR.mundo_parte(d) M.parte_pendente = d end
function TRATAR.sincronia(d) aplicar_sincronia(d) end
function TRATAR.eventos(d)
    -- só aplica com a fortaleza aberta; sem confirmação o servidor reenvia depois
    if not adaptador.jogo_carregado() then return end
    local registro = eventos_aplicados()
    -- outra partida (sala nova): os ids recomeçam, então os já aplicados não valem mais
    if d.partida and registro.partida ~= d.partida then registro = {ids = {}, partida = d.partida} end
    for _, ev in ipairs(d.lista or {}) do aplicar_evento(ev, registro) end
end
function TRATAR.mercado(d) M.mercados[d.reino] = d.grupos or {} end
-- v0.16 (MP-07): cópia da sala (guardada em arquivo: sobrevive a reiniciar o DF)
function TRATAR.copia_sala(d)
    if M.papel ~= 'cliente' then return end
    M.copia = d
    M.config.geracao = d.geracao or M.config.geracao
    adaptador.gravar_json(caminho(ARQUIVO_COPIA), d)
end
function TRATAR.historico(d) M.historico = d.historico or {} end
function TRATAR.log_ia(d) M.log_ia = d.log or {} end
function TRATAR.relatorios(d) M.relatorios = d.lista or {} end
function TRATAR.exercito_formado(d)
    anunciar(Msg('evento.exercito_partiu', {n = d.dias or 0}), COLOR_LIGHTCYAN)
end
function TRATAR.resultado_ok(d) confirmar_resultado(d) end
function TRATAR.aviso(d) anunciar(d.msg or tostring(d.texto), COLOR_LIGHTCYAN) end
function TRATAR.conversa(d) registrar(('%s: %s'):format(tostring(d.de), tostring(d.texto)), COLOR_WHITE) end
function TRATAR.erro(d)
    M.ultimo_erro = idioma.eh_mensagem(d.mensagem) and d.mensagem or tostring(d.mensagem)
    anunciar(Msg('geral.erro', {erro = M.ultimo_erro}), COLOR_LIGHTRED)
    if d.codigo == 'mundo_mudou' then
        M.dl, M.mundo_versao = nil, nil
    end
    if d.codigo == 'sala_migrada' then M.sala_migrada = true end
    if d.codigo == 'versao_mod' or d.codigo == 'mundo' or d.codigo == 'sala_cheia'
            or d.codigo == 'partida_em_andamento' or d.codigo == 'sala_migrada' then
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
    local con, err
    if offline() then
        if M.servidor then con = M.servidor:conectar() else err = idioma.L('rede.sem_sala_local') end
    else
        con, err = rede.conectar(endereco, M.config.porta)
    end
    if not con then
        M.falhas = (M.falhas or 0) + 1
        M.ultimo_erro = Msg('rede.falha_conectar', {endereco = endereco, porta = M.config.porta, erro = tostring(err)})
        registrar(M.ultimo_erro, COLOR_LIGHTRED)
        if M.falhas >= MAX_FALHAS_AUTO then
            M.config.auto = false
            anunciar(Msg('rede.host_inalcancavel'), COLOR_LIGHTRED)
        end
        return
    end
    M.falhas = 0
    M.con, M.conectado, M.ultima_msg, M.seq = con, true, agora, 0
    M.dl, M.parte_pendente = nil, nil
    registrar(Msg('rede.conectado', {endereco = endereco, porta = M.config.porta}), COLOR_LIGHTGREEN)
    enviar_ola()
end

-- v0.16 (MP-07): o host sumiu e temos a cópia da partida: avisa uma vez que dá para assumir a sala
function host_caiu(agora)
    M = RT.M
    if not (M and M.papel == 'cliente' and M.copia and M.desconectado_desde) then return false end
    if M.copia.fase ~= 'jogo' and M.copia.fase ~= 'fim' then return false end
    return (agora or adaptador.agora()) - M.desconectado_desde >= MIGRAR_APOS
end

function avisar_host_caiu(agora)
    if M.aviso_host_caiu or not host_caiu(agora) then return end
    M.aviso_host_caiu = true
    local s = sala.sucessor(M.copia)
    anunciar(Msg('migracao.host_caiu', {quem = s and s.nome or '?'}), COLOR_YELLOW)
end

local function cliente_passo(agora)
    if M.con and M.con.viva then
        for _, item in ipairs(M.con:receber()) do
            M.ultima_msg = agora
            if type(item) == 'table' then
                receber_blob(item.blob)
            else
                local msg = P.decodificar(item)
                if msg and TRATAR[msg.tipo] then TRATAR[msg.tipo](msg.dados) end
            end
        end
        if agora - M.ultima_msg > P.TIMEOUT_SEGUNDOS then
            registrar(Msg('rede.sem_resposta'), COLOR_LIGHTRED)
            M.con:fechar()
        end
    end
    if M.con and not M.con.viva then
        M.con, M.conectado = nil, false
        M.desconectado_desde = M.desconectado_desde or agora
        M.dl, M.parte_pendente, M.mundo_versao = nil, nil, nil
        anunciar(Msg('rede.conexao_perdida'), COLOR_LIGHTRED)
        -- sem conexão com a sala não há sincronia: fica bloqueado
        aplicar_sincronia({bloqueado = true, motivo = 'desconectado'})
    end
    if not M.con then
        M.desconectado_desde = M.desconectado_desde or agora
        avisar_host_caiu(agora)
        local espera = math.min(INTERVALO_RECONEXAO_MAX, INTERVALO_RECONEXAO * 2 ^ math.max(0, (M.falhas or 0) - 1))
        if (M.falhas or 0) == 0 then espera = 0 end
        if M.config.auto ~= false and agora - M.ultima_tentativa >= espera then
            tentar_conectar(agora)
        end
        return
    end
    verificar_mundo_da_sala()
    download_passo(agora)
    mercado_passo(agora)
    invasao_passo(agora)
    if agora - M.ultimo_relogio >= INTERVALO_RELOGIO then
        M.ultimo_relogio = agora
        cliente_enviar('relogio', {tick = adaptador.tick_absoluto(), pausado = adaptador.pausado(),
                                   mundo_id = mundo_id_local()})
    end
end

-------------------------------------------------------------------------------
-- Laço principal
-------------------------------------------------------------------------------

-- cada ligar() inicia uma "geração" do laço; laços antigos param sozinhos
local function passo(minha_geracao)
    M = RT.M
    if not M or not M.ativo or minha_geracao ~= RT.geracao then return end
    local agora = adaptador.agora()
    local ok, err = pcall(function()
        if RT.ultimo_passo and agora - RT.ultimo_passo > LACUNA_SEGUNDOS then
            -- o DF ficou travado (carregando/salvando um mundo): ninguém deve cair por timeout
            if M.S then sala.renovar(M.S, agora) end
            M.ultima_msg = agora
        end
        RT.ultimo_passo = agora
        if M.servidor then servidor_passo(agora) end
        cliente_passo(agora)
        alcance_passo(agora)
        if M.sincronia and M.sincronia.bloqueado and not adaptador.pausado() then
            adaptador.pausar()
        end
    end)
    if not ok then
        dfhack.printerr('terra-media multiplayer: ' .. tostring(err))
        registrar(Msg('geral.erro_interno', {erro = tostring(err)}), COLOR_LIGHTRED)
    end
    dfhack.timeout(1, 'frames', function() passo(minha_geracao) end)
end

local function ligar()
    M.ativo = true
    M.ultima_tentativa = -1e9
    RT.geracao = RT.geracao + 1
    RT.ultimo_passo = nil
    local g = RT.geracao
    dfhack.timeout(1, 'frames', function() passo(g) end)
end

-------------------------------------------------------------------------------
-- API pública (usada pela interface e pelo script de controle)
-------------------------------------------------------------------------------

-- garante que a sala salva (se houver) está ligada; pode ser chamada várias vezes.
-- Se já estiver ligada, reinicia o laço com o código desta cópia do script (o laço antigo para sozinho).
function carregar()
    M = RT.M
    if M and M.ativo then
        ligar()
        return
    end
    definir_M(novo_estado())
    M.config = adaptador.ler_json(caminho(ARQUIVO_JOGADOR)) or {}
    M.papel = M.config.papel
    if not M.papel then return end
    if M.papel == 'cliente' then
        local c = adaptador.ler_json(caminho(ARQUIVO_COPIA))
        if type(c) == 'table' and c.fase then M.copia = c end
    end
    if M.papel == 'host' then
        local ok, err = iniciar_servidor(M.config.porta)
        if not ok then anunciar(err, COLOR_LIGHTRED) M.ultimo_erro = err return end
    end
    ligar()
end

function desligar()
    M = RT.M
    if not M then return end
    M.ativo = false
    RT.geracao = RT.geracao + 1
    if M.con then M.con:fechar() end
    if M.servidor then
        if M.S then salvar_sala() end
        M.servidor:fechar()
    end
    M.con, M.servidor = nil, nil
end

local function ja_em_sala()
    M = RT.M
    return M and M.papel
end

-- regras: tabela de regras.lua (o modo 'offline' cria a sala sem rede)
function criar_sala(porta, nome, regras)
    if ja_em_sala() then return false, Msg('erro.ja_em_sala') end
    definir_M(novo_estado())
    regras = regras_mod.normalizar(regras or regras_mod.padrao('lan'), reinos.ORDEM)
    M.config = {papel = 'host', porta = porta or P.PORTA_PADRAO, nome = nome, segredo = gerar_token(), auto = true,
                modo = regras.modo, regras = regras, sala_id = gerar_token(), geracao = 0}
    M.papel = 'host'
    adaptador.gravar_json(caminho(ARQUIVO_SALA), {})   -- sala nova
    local ok, err = iniciar_servidor(M.config.porta)
    if not ok then definir_M(nil) return false, err end
    salvar_config()
    ligar()
    return true
end

function entrar(endereco, porta, nome)
    if ja_em_sala() then return false, Msg('erro.ja_em_sala') end
    definir_M(novo_estado())
    M.config = {papel = 'cliente', endereco = endereco, porta = porta or P.PORTA_PADRAO, nome = nome, auto = true}
    M.papel = 'cliente'
    salvar_config()
    ligar()
    return true
end

function sair()
    M = RT.M
    if not M then return end
    recuperar_soldados()
    M.snapshot = nil
    pcall(sincronizar_receitas)       -- sem partida: todas as receitas voltam
    cliente_enviar('sair', {})
    local era_host = M.papel == 'host'
    desligar()
    adaptador.gravar_json(caminho(ARQUIVO_JOGADOR), {})
    if era_host then adaptador.gravar_json(caminho(ARQUIVO_SALA), {}) end
    adaptador.apagar(caminho(ARQUIVO_COPIA))
    definir_M(nil)
end

local function enviar(tipo, dados) M = RT.M return cliente_enviar(tipo, dados) end
function escolher_reino(id) return enviar('escolher_reino', {reino = id}) end
function marcar_pronto(valor) return enviar('pronto', {valor = valor}) end
function iniciar_partida() return enviar('iniciar', {}) end
function conversar(msg) return enviar('conversa', {texto = texto.limpar_utf8(msg)}) end
function definir_mundo(pasta) return enviar('definir_mundo', {pasta = pasta}) end
function definir_regras(r) return enviar('definir_regras', {regras = r}) end
function pedir_historico() return enviar('pedir_historico', {}) end
function pedir_log_ia() return enviar('pedir_log_ia', {}) end
function historico() M = RT.M return M and M.historico end
function log_ia() M = RT.M return M and M.log_ia end
function pedir_relatorios() return enviar('pedir_relatorios', {}) end
function relatorios() M = RT.M return M and M.relatorios end

-- monta e manda um exército (GUE-01, GUE-02). o = {alvo, destino, objetivo, postura, recuo, uids, fator_suprimento}
-- Os soldados e os suprimentos saem da fortaleza ANTES do pedido; se a sala recusar, voltam pelo evento 'retorno'.
-- Retorna true | false, mensagem
function formar_exercito(o)
    M = RT.M
    if not (M and M.con and M.con.viva and M.snapshot and M.snapshot.fase == 'jogo') then
        return false, Msg('erro.sem_sala')
    end
    if not adaptador.jogo_carregado() then return false, Msg('erro.carregue_fortaleza') end
    local eu = meu_jogador()
    if not (eu and eu.reino) then return false, Msg('erro.sem_reino') end
    local por_id = {}
    for _, d in ipairs(adaptador.listar_soldados()) do por_id[d.id] = d end
    local uids = {}
    for _, id in ipairs(o.uids or {}) do if por_id[id] then uids[#uids + 1] = id end end
    if #uids == 0 then return false, Msg('erro.guerra.sem_tropas') end
    if #uids >= adaptador.adultos_no_mapa() then return false, Msg('erro.guerra.fortaleza_vazia') end
    if modo_estrito() then
        local ctl = controle()
        if ctl then pcall(ctl.atualizar_censo) end     -- v0.16: a sala confere tropas e suprimentos com o censo
    end
    local snap = M.snapshot
    local dia = (snap.partida and snap.partida.dia) or 0
    local precisa = guerra.suprimentos_necessarios(eu.reino, #uids, o.destino, snap.diplomacia or {},
                                                   snap.territorios, dia)
    if not precisa then return false, Msg('erro.guerra.sem_rota') end
    local fator = tonumber(o.fator_suprimento) or 1
    local sup = adaptador.retirar_suprimentos({alimentos = precisa.alimentos * fator, bebida = precisa.bebida * fator})
    local sairam = adaptador.tirar_unidades(uids)
    marcar_fora(sairam, true)
    local tropas = {}
    for _, id in ipairs(sairam) do
        local d = por_id[id]
        tropas[#tropas + 1] = {uid = id, forca = guerra.forca_soldado(d), nome = texto.para_utf8(d.nome),
                               kit = d.kit, hab = d.hab}
    end
    local ok = cliente_enviar('formar_exercito', {alvo = o.alvo, destino = o.destino, objetivo = o.objetivo,
        postura = o.postura, recuo = o.recuo, tropas = tropas, suprimentos = sup, estrutura = o.estrutura})
    if not ok then
        -- sem conexão: desfaz na hora
        adaptador.devolver_unidades(sairam)
        marcar_fora(sairam, false)
        devolver_suprimentos(sup)
        return false, Msg('erro.sem_conexao')
    end
    return true
end
function cancelar_acordo(id) return enviar('cancelar_acordo', {id = id}) end

-- tecnologias e expansão (v0.11) ---------------------------------------------------

local function exige_partida()
    M = RT.M
    if not (M and M.con and M.con.viva and M.snapshot and M.snapshot.fase == 'jogo') then
        return Msg('erro.sem_sala')
    end
    if not adaptador.jogo_carregado() then return Msg('erro.carregue_fortaleza') end
    local eu = meu_jogador()
    if not (eu and eu.reino) then return Msg('erro.sem_reino') end
end

-- paga um custo {cat = q} com itens da fortaleza e manda a mensagem; se não der, os itens voltam
local function pagar_e_enviar(tipo, dados, custo)
    -- v0.16: censo atualizado antes de os itens saírem (a sala confere o pagamento contra ele no modo estrito)
    if modo_estrito() and tipo ~= 'pesquisar' then
        local ctl = controle()
        if ctl then pcall(ctl.atualizar_censo) end
    end
    local itens, falta = adaptador.retirar_por_categoria(custo, texto.para_utf8)
    if not itens then return false, Msg('tec.motivo.recurso', {recurso = '@recurso.' .. tostring(falta)}) end
    dados.itens = itens
    if not cliente_enviar(tipo, dados) then
        adaptador.criar_itens(itens)
        return false, Msg('erro.sem_conexao')
    end
    return true
end

-- começa uma pesquisa: os recursos saem da fortaleza agora (se a sala recusar, voltam como devolução)
function pesquisar(tec)
    local e = exige_partida()
    if e then return false, e end
    local p = M.snapshot.partida or {}
    local eu = meu_jogador()
    local estado = (p.tec or {})[eu.reino] or {feitas = {}}
    local ctl = controle()
    local censo_atual = ctl and ctl.atualizar_censo() or {}
    local ok, motivo = tecnologias.pode_pesquisar(tec, {reino = eu.reino, estado = estado,
        estruturas = adaptador.contar_estruturas(), pop = censo_atual.populacao or {}, rec = censo_atual.recursos})
    if not ok then return false, motivo end
    return pagar_e_enviar('pesquisar', {tec = tec}, tecnologias.custo(tec, estado.esp))
end

function especializar(ramo)
    local e = exige_partida()
    if e then return false, e end
    return enviar('especializar', {ramo = ramo})
end

-- colonos ocupam uma região livre vizinha (IA-07)
function ocupar(regiao, custo)
    local e = exige_partida()
    if e then return false, e end
    return pagar_e_enviar('ocupar', {regiao = regiao}, custo)
end

function recuar_exercito(id) return enviar('recuar_exercito', {id = id}) end

-- reconstrói uma estrutura do mapa (v0.13): os materiais saem da fortaleza agora (recusa = devolução)
function reconstruir(estrutura, custo)
    local e = exige_partida()
    if e then return false, e end
    return pagar_e_enviar('reconstruir', {estrutura = estrutura}, custo)
end

-- resumo do censo desta fortaleza para a sala (IA, placar, histórico)
function informar_censo(resumo)
    M = RT.M
    if not (M and M.snapshot and M.snapshot.fase ~= 'lobby' and resumo) then return false end
    return cliente_enviar('censo', {populacao = resumo.populacao, recursos = resumo.recursos, indices = resumo.indices,
                                    riqueza = resumo.riqueza, abastecimento_dias = resumo.abastecimento_dias,
                                    camas = resumo.camas, arvores = resumo.arvores,
                                    estruturas = resumo.estruturas, artefatos = resumo.artefatos})
end

function reconectar_agora()
    M = RT.M
    if M then M.config.auto = true; M.falhas = 0; M.ultima_tentativa = -1e9 end
end

-- diplomacia e comércio ---------------------------------------------------------

function declarar_guerra(reino) return enviar('declarar_guerra', {reino = reino}) end
function romper_tratado(reino, tratado) return enviar('romper_tratado', {reino = reino, tratado = tratado}) end
function cancelar_proposta(id) return enviar('cancelar_proposta', {id = id}) end
function pedir_mercado(reino) return enviar('pedir_mercado', {reino = reino}) end
function mercado_de(reino) M = RT.M return M and M.mercados[reino] end


-- v0.16 (ECO-06): antes de uma ação com itens, a sala recebe o que a fortaleza tinha dessas chaves (o que ainda
-- está nela + o que acabou de sair); no modo estrito ela confere a carga contra isso
local function declarar_estoque(itens)
    if not (modo_estrito() and itens and #itens > 0 and adaptador.jogo_carregado()) then return end
    local grupos, por_chave = {}, {}
    for _, it in ipairs(itens) do
        local g = por_chave[it.chave]
        if not g then
            g = {chave = it.chave, quantidade = 0, valor = 0, pilhas = 0}
            por_chave[it.chave] = g
            grupos[#grupos + 1] = g
        end
        g.quantidade, g.valor, g.pilhas = g.quantidade + 1, g.valor + (tonumber(it.valor) or 0), g.pilhas + (tonumber(it.pilha) or 1)
    end
    for _, g in ipairs(adaptador.listar_mercadorias()) do
        local x = por_chave[g.chave]
        if x then
            x.quantidade, x.valor, x.pilhas = x.quantidade + g.quantidade, x.valor + g.valor, x.pilhas + (g.pilhas or g.quantidade)
        end
    end
    cliente_enviar('estoque', {grupos = grupos})
end

-- envia uma mensagem que leva itens já retirados da fortaleza; se não der para enviar, devolve os itens
local function enviar_com_itens(tipo, dados, itens)
    M = RT.M
    if M and M.con and M.con.viva then declarar_estoque(itens) end
    local ok = M and M.con and M.con.viva and cliente_enviar(tipo, dados)
    if not ok and itens and #itens > 0 then adaptador.criar_itens(itens) end
    return ok
end

-- tipo: 'paz' | 'alianca' | 'passagem' | 'troca' | 'acordo'
-- troca: oferta = itens retirados, pedido = {{chave, nome, quantidade}}
-- acordo: extra = {entrega = linhas, recebe = linhas, meses = n} (nada sai da fortaleza agora)
function propor(para, tipo, oferta, pedido, extra)
    local dados = {para = para, tipo = tipo, oferta = oferta, pedido = pedido}
    for k, v in pairs(extra or {}) do dados[k] = v end
    return enviar_com_itens('propor', dados, oferta)
end
function responder_proposta(id, aceitar, itens)
    return enviar_com_itens('responder_proposta', {id = id, aceitar = aceitar, itens = itens}, itens)
end
function enviar_caravana(para, itens)
    return enviar_com_itens('enviar_caravana', {para = para, itens = itens}, itens)
end

-- pastas de mundo (recém-gerado) que o host pode compartilhar
function mundos_locais()
    local fs, base = adaptador.sistema_arquivos(), adaptador.pasta_saves()
    return mundo.mundos_disponiveis(fs, base, adaptador.listar_pastas(base))
end

-- só para testes: faz o próprio host baixar o mundo como se fosse um cliente (em outra pasta)
function forcar_download(valor)
    RT.forcar_download = valor and true or nil
    M = RT.M
    if M then M.mundo_versao = nil end
end

-- visão do estado para a interface
-- Início direto (v0.8) ----------------------------------------------------------------------------------

local function fechar_telas_do_mod()
    -- as telas do DFHack por cima impedem o DF de carregar o mundo (NO_LOGIC_SCREENS)
    for _, nome in ipairs({'terra-media/sala', 'terra-media/nova-partida', 'terra-media/placar'}) do
        pcall(function()
            local s = reqscript(nome)
            if s.view then s.view:dismiss() end
        end)
    end
end

-- leva o jogador até a fortaleza do seu reino (título -> mundo da partida -> embarque).
-- Offline sem mundo: gera um mundo novo com o mod e guarda a pasta para a partida.
function ir_para_fortaleza()
    M = RT.M
    if not M or not M.papel then return false, Msg('erro.sem_sala') end
    local eu = meu_jogador()
    if not (eu and eu.reino) then return false, Msg('erro.escolha_reino_antes') end
    if adaptador.jogo_carregado() then return false, Msg('erro.so_fora_fortaleza') end
    local pasta = M.mundo_local
    -- a pasta do mundo offline fica na config salva: sobrevive a reiniciar o DF (senão um mundo novo seria
    -- gerado e a sala o recusaria por ser outro mundo)
    if offline() then pasta = pasta or M.pasta_offline or M.config.pasta_offline end
    if not offline() and not pasta then return false, Msg('erro.mundo_baixando') end
    local inicio = reqscript('terra-media/inicio')
    if inicio.ativo() then return true end
    fechar_telas_do_mod()
    return inicio.comecar{reino = eu.reino, pasta = pasta,
                          ao_concluir = function(p)
                              if offline() and p then
                                  RT.M.pasta_offline = p
                                  RT.M.config.pasta_offline = p
                                  M = RT.M
                                  salvar_config()
                              end
                          end}
end

-- host da rede local: gera um mundo com o mod e o define como mundo da sala
function gerar_mundo_da_sala()
    M = RT.M
    if not M or M.papel ~= 'host' then return false, Msg('erro.so_host_mundo') end
    if adaptador.jogo_carregado() then return false, Msg('erro.so_fora_fortaleza') end
    fechar_telas_do_mod()
    return reqscript('terra-media/inicio').comecar{modo = 'gerar', ao_gerar = function(p)
        if p then definir_mundo(p) end
        pcall(dfhack.run_script, 'terra-media/sala')
    end}
end

function estado()
    M = RT.M
    if not M or not M.papel then return {papel = nil} end
    local eu = meu_jogador()
    return {
        papel = M.papel, conectado = M.con ~= nil and M.con.viva, config = M.config, modo = M.config.modo or 'lan',
        meu_id = M.meu_id, eu = eu, sala = M.snapshot, sincronia = M.sincronia,
        log = M.log, erro = M.ultimo_erro,
        -- só para o host: nil = pode iniciar; mensagem = motivo de não poder (erro também é mensagem)
        motivo_nao_iniciar = M.S and sala.motivo_nao_iniciar(M.S) or nil,
        download = M.dl and {pasta = M.dl.pasta, progresso = mundo.progresso(M.dl)} or nil,
        mundo_local = M.mundo_local,
        -- v0.16
        convite = convite_atual(), alcance = M.config.alcance, estado_alcance = M.estado_alcance,
        ip_publico = M.ip_publico, ip_local = M.ip_local or M.config.ip_local, buscando_ip = M.ip_req ~= nil,
        host_caiu = host_caiu(), copia = M.copia ~= nil, sucessor = M.copia and sala.sucessor(M.copia) or nil,
        sala_migrada = M.sala_migrada or (M.S and M.S.substituida) or false,
        geracao = M.config.geracao or 0,
    }
end

-------------------------------------------------------------------------------
-- Internet (v0.16): alcance do host, código de convite, migração de host
-------------------------------------------------------------------------------

-- convite atual do host: {codigo (ou nil se o endereço não cabe num código), texto (o que mandar aos outros),
-- modo, endereco, porta, privado (endereço de rede local: só serve na mesma rede)}
function convite_atual()
    M = RT.M
    local a = M and M.papel == 'host' and M.config.alcance
    if not (a and a.endereco and a.porta) then return nil end
    local codigo = convite.codificar(a.endereco, a.porta)
    return {codigo = codigo, texto = codigo or (a.endereco .. ':' .. a.porta), modo = a.modo, endereco = a.endereco,
            porta = a.porta, privado = convite.endereco_privado(a.endereco)}
end

-- modo: 'upnp' | 'tunel' | 'manual' | 'lan'
function definir_alcance(modo, endereco, porta)
    M = RT.M
    if not (M and M.papel == 'host') then return false, Msg('erro.so_host') end
    porta = tonumber(porta) or M.config.porta
    if not convite.ler_entrada(tostring(endereco) .. ':' .. tostring(porta)) then
        return false, Msg('convite.endereco_invalido')
    end
    M.config.alcance = {modo = modo, endereco = tostring(endereco):lower(), porta = porta}
    salvar_config()
    local c = convite_atual()
    registrar(Msg('convite.pronto', {codigo = c.texto}), COLOR_LIGHTGREEN)
    return true, c
end

function copiar_convite()
    local c = convite_atual()
    if not c then return false end
    return adaptador.copiar_texto(c.texto)
end

-- prepara o script do Windows (UPnP ou túnel), copia o comando para a área de transferência e passa a esperar o
-- arquivo de resultado. Retorna o comando | nil, erro
local function preparar_script(nome, arquivo, fechar)
    M = RT.M
    if not (M and M.papel == 'host') then return nil, Msg('erro.so_host') end
    local cmd = adaptador.preparar_script_rede(nome, M.config.porta, fechar)
    if not cmd then return nil, Msg('convite.sem_script') end
    adaptador.apagar(caminho(arquivo))
    adaptador.copiar_texto(cmd)
    M.espera_rede = {arquivo = arquivo, desde = adaptador.agora()}
    M.estado_alcance = Msg('convite.esperando_script')
    return cmd
end

function preparar_upnp() return preparar_script('abrir_porta.ps1', ARQUIVO_UPNP) end
function preparar_fechar_upnp() return preparar_script('abrir_porta.ps1', ARQUIVO_UPNP, true) end
function preparar_tunel() return preparar_script('tunel.ps1', ARQUIVO_TUNEL) end

-- endereço colado do túnel ("bore.pub:41234" ou a linha inteira que o bore mostra)
function usar_tunel(txt)
    local h, p = convite.ler_endereco_tunel(txt)
    if not h then return false, Msg('convite.endereco_invalido') end
    return definir_alcance('tunel', h, p)
end

-- descobre o IP público num serviço "qual é o meu IP" (conectar bloqueia ~1 s; a resposta chega depois)
function descobrir_ip()
    M = RT.M
    if not (M and M.papel == 'host') then return false, Msg('erro.so_host') end
    if M.ip_req then return true end
    local con, err = rede.http_get(rede.SERVICO_IP.host, rede.SERVICO_IP.caminho)
    if not con then
        M.estado_alcance = Msg('convite.ip_falhou', {erro = tostring(err)})
        return false, M.estado_alcance
    end
    M.ip_req = {con = con, linhas = {}, desde = adaptador.agora()}
    M.estado_alcance = Msg('convite.buscando_ip')
    return true
end

local function ler_resultado_script(agora)
    local e = M.espera_rede
    if not e or agora - M.ultima_leitura_rede < INTERVALO_ARQUIVOS_REDE then return end
    M.ultima_leitura_rede = agora
    local r = adaptador.ler_json(caminho(e.arquivo))
    if type(r) ~= 'table' then
        if agora - e.desde > 600 then M.espera_rede = nil end
        return
    end
    M.espera_rede = nil
    if r.ip_local then M.ip_local, M.config.ip_local = r.ip_local, r.ip_local end
    if r.ok and e.arquivo == ARQUIVO_UPNP and r.ip_publico then
        definir_alcance('upnp', r.ip_publico, r.porta)
        M.estado_alcance = Msg(convite.endereco_privado(r.ip_publico) and 'convite.upnp_cgnat' or 'convite.upnp_ok',
                               {ip = r.ip_publico, porta = r.porta})
    elseif r.ok and e.arquivo == ARQUIVO_TUNEL and r.endereco then
        definir_alcance('tunel', r.endereco, r.porta)
        M.estado_alcance = Msg('convite.tunel_ok', {endereco = r.endereco, porta = r.porta})
    else
        M.estado_alcance = Msg('convite.script_erro.' .. tostring(r.erro or 'recusado'))
    end
    salvar_config()
    anunciar(M.estado_alcance, r.ok and COLOR_LIGHTGREEN or COLOR_YELLOW)
end

local function ler_ip_publico(agora)
    local q = M.ip_req
    if not q then return end
    for _, l in ipairs(q.con:receber()) do q.linhas[#q.linhas + 1] = l end
    if q.con.viva and agora - q.desde < 10 then return end
    if #(q.con.buf or '') > 0 then q.linhas[#q.linhas + 1] = q.con.buf end
    q.con:fechar()
    M.ip_req = nil
    local ip = rede.corpo_http(q.linhas):match('(%d+%.%d+%.%d+%.%d+)')
    if ip then
        M.ip_publico = ip
        M.estado_alcance = Msg('convite.ip_ok', {ip = ip})
    else
        M.estado_alcance = Msg('convite.ip_falhou', {erro = '?'})
    end
end

function alcance_passo(agora)
    if M.papel ~= 'host' then return end
    ler_resultado_script(agora)
    ler_ip_publico(agora)
end

-- o host caiu: este cliente sobe a sala a partir da cópia (geração seguinte) e passa a ser o host (MP-07)
function assumir_sala(porta)
    M = RT.M
    if not (M and M.papel == 'cliente') then return false, Msg('erro.so_cliente_assume') end
    if not M.copia then return false, Msg('erro.sem_copia') end
    if not M.config.token then return false, Msg('erro.copia_sem_voce') end
    local antes = copyall(M.config)
    M.config.segredo = gerar_token()
    M.config.sala_id = M.copia.sala_id or M.config.sala_id
    local S, err = sala.assumir(M.copia, config_sala(), adaptador.hash(M.config.token), M.mundo_local or M.config.mundo_local)
    if not S then M.config = antes return false, Msg(err) end
    if M.con then M.con:fechar() end
    M.con, M.conectado = nil, false
    M.config.papel, M.config.porta = 'host', tonumber(porta) or P.PORTA_PADRAO
    M.config.modo, M.config.regras = S.regras.modo, S.regras
    M.config.geracao, M.config.alcance, M.config.endereco = S.geracao, nil, nil
    M.config.auto = true
    adaptador.gravar_json(caminho(ARQUIVO_SALA), sala.para_salvar(S))
    M.papel = 'host'
    local ok, e = iniciar_servidor(M.config.porta)
    if not ok then
        M.config, M.papel = antes, 'cliente'
        return false, e
    end
    salvar_config()
    adaptador.apagar(caminho(ARQUIVO_COPIA))
    M.copia, M.falhas, M.ultima_tentativa, M.desconectado_desde = nil, 0, -1e9, nil
    M.aviso_host_caiu, M.sala_migrada = false, nil
    anunciar(Msg('migracao.assumiu', {n = S.geracao}), COLOR_LIGHTGREEN)
    return true
end

-- vai para a sala de outro host mantendo o token (sala assumida por outro jogador, ou o host mudou de endereço).
-- Num antigo host, a sala dele é guardada em sala_antiga.json e ele passa a jogar como cliente.
function seguir_para(entrada)
    M = RT.M
    if not (M and M.papel) then return false, Msg('erro.sem_sala') end
    local endereco, porta = convite.ler_entrada(entrada, P.PORTA_PADRAO)
    if not endereco then return false, Msg('convite.erro.' .. tostring(porta)) end
    if M.servidor then
        salvar_sala()
        adaptador.gravar_json(caminho(ARQUIVO_SALA_ANTIGA), sala.para_salvar(M.S))
        adaptador.gravar_json(caminho(ARQUIVO_SALA), {})
        M.servidor:fechar()
        M.servidor, M.S = nil, nil
    end
    if M.con then M.con:fechar() end
    M.con, M.conectado = nil, false
    M.papel, M.config.papel = 'cliente', 'cliente'
    M.config.endereco, M.config.porta, M.config.alcance = endereco, porta, nil
    M.config.auto, M.falhas, M.ultima_tentativa = true, 0, -1e9
    M.sala_migrada, M.aviso_host_caiu = nil, false
    salvar_config()
    registrar(Msg('migracao.seguindo', {endereco = endereco, porta = porta}), COLOR_LIGHTCYAN)
    return true
end
