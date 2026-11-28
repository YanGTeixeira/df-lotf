-- Testes do mod Terra-média (rodam dentro do DF: `terra-media/testes`)
--[====[
terra-media/testes
==================
Roda os testes automáticos do mod e imprime o resultado.
]====]

local texto = reqscript('internal/terra-media/texto')
local reinos = reqscript('internal/terra-media/reinos')
local censo = reqscript('internal/terra-media/censo')
local estado_mod = reqscript('internal/terra-media/estado')
local mapa = reqscript('internal/terra-media/mapa')

local ok_total, falhas = 0, {}
local function teste(nome, fn)
    local ok, err = pcall(fn)
    if ok then ok_total = ok_total + 1 else falhas[#falhas + 1] = nome .. ': ' .. tostring(err) end
end
local function igual(a, b, msg)
    if a ~= b then error(('%s: esperado %s, obtido %s'):format(msg or '', tostring(b), tostring(a)), 2) end
end
local function bytes(s) local b = {} for i = 1, #s do b[#b + 1] = s:byte(i) end return table.concat(b, ',') end

-- texto ----------------------------------------------------------------------
teste('texto cp437', function()
    igual(bytes(texto.converter('é', 'cp437')), '130')
    igual(texto.converter('ação', 'cp437'), 'a' .. string.char(135) .. 'ao', 'ã cai para a')
    igual(texto.converter('Ração ÁGUA', 'cp437'), 'Ra' .. string.char(135) .. 'ao AGUA')
end)
teste('texto cp850', function()
    igual(texto.converter('ação', 'cp850'), 'a' .. string.char(135, 198) .. 'o')
    igual(bytes(texto.converter('Õ', 'cp850')), '229')
end)
teste('texto ascii intacto', function()
    igual(texto.converter('Erebor 123 [ok]', 'cp850'), 'Erebor 123 [ok]')
end)
teste('numero', function()
    igual(texto.numero(0), '0'); igual(texto.numero(999), '999'); igual(texto.numero(1234), '1.234')
    igual(texto.numero(1234567), '1.234.567'); igual(texto.numero(-4500), '-4.500'); igual(texto.numero(2.6), '3')
end)

-- reinos ---------------------------------------------------------------------
teste('reinos completos', function()
    igual(#reinos.ORDEM, 4)
    for _, id in ipairs(reinos.ORDEM) do
        local r = reinos.obter(id)
        assert(r and r.nome and r.modificadores, 'reino incompleto: ' .. id)
    end
end)
teste('sugestao por raca', function()
    igual(reinos.sugerir_por_raca('DWARF'), 'erebor'); igual(reinos.sugerir_por_raca('HUMAN'), 'gondor')
    igual(reinos.sugerir_por_raca('ELF'), 'lothlorien'); igual(reinos.sugerir_por_raca('GOBLIN'), 'mordor')
    igual(reinos.sugerir_por_raca('KOBOLD'), nil)
end)

-- censo ----------------------------------------------------------------------
local dados = {
    data = {ano = 101, tick = 0},
    unidades = {
        {profissao = 'MINER'}, {profissao = 'MINER'}, {profissao = 'WEAPONSMITH'}, {profissao = 'CARPENTER'},
        {profissao = 'PEASANT'}, {profissao = 'MINER', militar = true}, {profissao = 'CHILD', crianca = true},
        {profissao = 'BROKER', nobre = true},
    },
    itens = {
        {tipo = 'MEAT', qtd = 30}, {tipo = 'DRINK', qtd = 40}, {tipo = 'WOOD', qtd = 10},
        {tipo = 'BOULDER', material = 'GRANITE', qtd = 1}, {tipo = 'BOULDER', material = 'HEMATITE', minerio = true},
        {tipo = 'BAR', material = 'IRON', metal = true, qtd = 3}, {tipo = 'BAR', material = 'COPPER', metal = true},
        {tipo = 'BAR', material = 'MITHRIL', metal = true}, {tipo = 'COIN', material = 'GOLD', qtd = 50},
        {tipo = 'WEAPON'}, {tipo = 'HELM', nivel_armadura = 1}, {tipo = 'SHOES', nivel_armadura = 0, qtd = 2},
        {tipo = 'SHIELD'}, {tipo = 'SEEDS', qtd = 99},
    },
}
teste('censo populacao', function()
    local r = censo.resumir(dados, nil)
    local p = r.populacao
    igual(p.total, 8); igual(p.mineiros, 2); igual(p.metalurgicos, 1); igual(p.artesaos, 1)
    igual(p.trabalhadores, 1); igual(p.soldados, 1, 'militar tem prioridade'); igual(p.criancas, 1); igual(p.nobres, 1)
end)
teste('censo recursos', function()
    local rec = censo.resumir(dados, nil).recursos
    igual(rec.alimentos, 30); igual(rec.bebida, 40); igual(rec.madeira, 10); igual(rec.pedra, 1); igual(rec.minerio, 1)
    igual(rec.ferro, 3); igual(rec.outros_metais, 1); igual(rec.mithril, 1); igual(rec.ouro, 50)
    igual(rec.armas, 1); igual(rec.armaduras, 2, 'elmo + escudo'); igual(rec.roupas, 2, 'sapatos comuns')
end)
teste('censo abastecimento', function()
    -- 8 pessoas: comida 30/(8*0.1)=37.5 ; bebida 40/(8*0.2)=25 -> 25
    igual(censo.resumir(dados, nil).abastecimento_dias, 25)
    igual(censo.resumir({unidades = {}, itens = {}}, nil).abastecimento_dias, nil)
end)
teste('modificadores do reino', function()
    local neutro = censo.resumir(dados, nil).indices
    local erebor = censo.resumir(dados, reinos.obter('erebor')).indices
    local lorien = censo.resumir(dados, reinos.obter('lothlorien')).indices
    assert(erebor.mineracao > neutro.mineracao, 'Erebor deve minerar mais')
    assert(lorien.mineracao < neutro.mineracao, 'Lorien deve minerar menos')
    assert(math.abs(erebor.mineracao - neutro.mineracao * 1.30) < 1e-6)
end)

-- estado ---------------------------------------------------------------------
teste('estado normalizar', function()
    local e = estado_mod.normalizar({reino = 'gondor', campo_antigo = 1})
    igual(e.reino, 'gondor'); igual(e.versao, estado_mod.VERSAO); igual(#e.historico, 0)
    igual(estado_mod.normalizar(nil).reino, nil)
end)
teste('estado historico mensal', function()
    local e = estado_mod.padrao()
    local function res(n) return {data = {}, populacao = {total = n}, recursos = {}, indices = {}} end
    igual(estado_mod.registrar_censo(e, res(10), 0), true)
    igual(estado_mod.registrar_censo(e, res(11), 1200), false, 'um dia depois não grava')
    igual(e.ultimo_censo.populacao.total, 11)
    igual(estado_mod.registrar_censo(e, res(15), estado_mod.TICKS_POR_MES), true)
    igual(estado_mod.variacao(e, 'populacao', 'total'), 5)
    for i = 2, 40 do estado_mod.registrar_censo(e, res(i), estado_mod.TICKS_POR_MES * i) end
    igual(#e.historico, estado_mod.MAX_HISTORICO)
end)

-- protocolo / texto ida e volta -------------------------------------------------
local P = reqscript('internal/terra-media/protocolo')
local sala = reqscript('internal/terra-media/sala')
teste('protocolo ida e volta', function()
    local linha = P.codificar('ola', {nome = 'João', n = 2})
    igual(linha:sub(-1), '\n', 'termina em nova linha')
    igual(select(2, linha:gsub('\n', '')), 1, 'uma linha só')
    local m = P.decodificar(linha:sub(1, -2))
    igual(m.tipo, 'ola'); igual(m.dados.nome, 'João'); igual(m.dados.n, 2)
    igual(P.decodificar('{lixo'), nil)
    igual(P.decodificar('{"v":99,"tipo":"x"}'), nil, 'versão errada')
end)
teste('texto para_utf8', function()
    igual(texto.para_utf8(texto.converter('Ação é ótima', 'cp850'), 'cp850'), 'Ação é ótima')
    igual(texto.para_utf8(texto.converter('é ç', 'cp437'), 'cp437'), 'é ç')
    igual(texto.para_utf8('abc', 'cp437'), 'abc')
end)

teste('limpar_utf8', function()
    igual(texto.limpar_utf8('Olá ação'), 'Olá ação')
    igual(texto.limpar_utf8('a' .. string.char(198) .. 'b'), 'a?b', 'byte CP850 solto')
    igual(texto.limpar_utf8(string.char(0xE2, 0x82)), '??', 'sequência cortada')
end)

-- sala (servidor) ------------------------------------------------------------
local REINOS_IDS = {'erebor', 'gondor', 'lothlorien', 'mordor'}
-- v0.11: testes de partida longa que não são sobre vitória antecipada
local SO_TEMPO = {tempo = true, conquista = false, dominacao = false, economica = false, tecnologica = false}
local function nova_sala()
    local n = 0
    return sala.nova{mundo_id = 'M1', versao_mod = 'v', segredo_host = 'S', reinos_validos = REINOS_IDS,
                     gerar_token = function() n = n + 1 return 'tok' .. n end}
end
local function msg(tipo, dados) return {tipo = tipo, dados = dados or {}} end
local function ola(S, con, nome, extra)
    local d = {nome = nome, versao_mod = 'v', mundo_id = 'M1'}
    for k, v in pairs(extra or {}) do d[k] = v end
    return sala.processar(S, con, msg('ola', d), 0)
end
local function tem(saidas, tipo, codigo)
    for _, x in ipairs(saidas) do
        if x.tipo == tipo and (not codigo or x.dados.codigo == codigo) then return x end
    end
end

teste('sala entrada e host', function()
    local S = nova_sala()
    local r = ola(S, 1, 'Ana', {segredo = 'S'})
    local bv = tem(r, 'bem_vindo'); assert(bv, 'sem bem_vindo')
    igual(bv.dados.jogador_id, 1); igual(bv.dados.token, 'tok1')
    assert(tem(r, 'sala'), 'sem difusão da sala')
    ola(S, 2, '  Bruno\1 ')
    igual(S.jogadores[1].host, true); igual(S.jogadores[2].host, false); igual(S.jogadores[2].nome, 'Bruno')
    ola(S, 3, '')
    igual(S.jogadores[3].nome, 'Jogador 3')
end)
teste('sala rejeita versão e mundo', function()
    local S = nova_sala()
    assert(tem(ola(S, 1, 'A', {versao_mod = 'x'}), 'erro', 'versao_mod'))
    assert(tem(ola(S, 1, 'A', {mundo_id = 'outro'}), 'erro', 'mundo'))
    igual(#sala.conectados(S), 0)
end)
teste('sala cheia', function()
    local S = nova_sala()
    for i = 1, 4 do ola(S, i, 'J' .. i) end
    assert(tem(ola(S, 5, 'J5'), 'erro', 'sala_cheia'))
end)
teste('sala reino único e pronto', function()
    local S = nova_sala()
    ola(S, 1, 'A', {segredo = 'S'}); ola(S, 2, 'B')
    assert(tem(sala.processar(S, 1, msg('pronto', {valor = true}), 0), 'erro', 'sem_reino'))
    sala.processar(S, 1, msg('escolher_reino', {reino = 'erebor'}), 0)
    assert(tem(sala.processar(S, 2, msg('escolher_reino', {reino = 'erebor'}), 0), 'erro', 'reino_ocupado'))
    assert(tem(sala.processar(S, 2, msg('escolher_reino', {reino = 'narnia'}), 0), 'erro', 'reino_invalido'))
    sala.processar(S, 2, msg('escolher_reino', {reino = 'mordor'}), 0)
    igual(S.jogadores[2].reino, 'mordor')
    assert(tem(sala.processar(S, 9, msg('pronto', {valor = true}), 0), 'erro', 'nao_identificado'))
end)
teste('sala iniciar', function()
    local S = nova_sala()
    ola(S, 1, 'A', {segredo = 'S'})
    sala.processar(S, 1, msg('escolher_reino', {reino = 'erebor'}), 0)
    sala.processar(S, 1, msg('pronto', {valor = true}), 0)
    assert(tem(sala.processar(S, 1, msg('iniciar'), 0), 'erro', 'nao_pode_iniciar'), 'precisa de 2')
    ola(S, 2, 'B')
    sala.processar(S, 2, msg('escolher_reino', {reino = 'gondor'}), 0)
    assert(tem(sala.processar(S, 1, msg('iniciar'), 0), 'erro', 'nao_pode_iniciar'), 'B não está pronto')
    sala.processar(S, 2, msg('pronto', {valor = true}), 0)
    assert(tem(sala.processar(S, 2, msg('iniciar'), 0), 'erro', 'nao_host'))
    local r = sala.processar(S, 1, msg('iniciar'), 0)
    igual(S.fase, 'jogo')
    local snap = tem(r, 'sala').dados
    igual(#snap.reinos_ia, 2, 'lothlorien e mordor com IA')
    assert(tem(ola(S, 3, 'C'), 'erro', 'partida_em_andamento'))
end)
local function sala_em_jogo()
    local S = nova_sala()
    ola(S, 1, 'A', {segredo = 'S'}); ola(S, 2, 'B'); ola(S, 3, 'C')
    for i, r in ipairs({'erebor', 'gondor', 'mordor'}) do
        sala.processar(S, i, msg('escolher_reino', {reino = r}), 0)
        sala.processar(S, i, msg('pronto', {valor = true}), 0)
    end
    sala.processar(S, 1, msg('iniciar'), 0)
    return S
end
teste('sincronia 15 dias', function()
    local S = nova_sala()
    ola(S, 1, 'A', {segredo = 'S'})
    igual(tem(sala.processar(S, 1, msg('relogio', {tick = 0}), 0), 'sincronia').dados.motivo, 'lobby')
    S = sala_em_jogo()
    local dia = P.TICKS_POR_DIA
    sala.processar(S, 1, msg('relogio', {tick = 1000 * dia}), 0)
    sala.processar(S, 2, msg('relogio', {tick = 1010 * dia}), 0)
    local r3 = tem(sala.processar(S, 3, msg('relogio', {tick = 1015 * dia}), 0), 'sincronia').dados
    igual(r3.bloqueado, true, '15 dias à frente bloqueia'); igual(r3.motivo, 'adiantado')
    local r2 = tem(sala.processar(S, 2, msg('relogio', {tick = 1010 * dia}), 0), 'sincronia').dados
    igual(r2.bloqueado, false); igual(r2.limite_tick, 1015 * dia)
    -- o mais lento sai: o limite passa a ser do próximo mais lento
    sala.desconectar(S, 1, 0)
    r3 = tem(sala.processar(S, 3, msg('relogio', {tick = 1015 * dia}), 0), 'sincronia').dados
    igual(r3.bloqueado, false, 'sem o jogador 1, C está só 5 dias à frente')
end)
teste('janela por par (guerra)', function()
    local S = sala_em_jogo()   -- A=erebor, B=gondor, C=mordor
    local dia = P.TICKS_POR_DIA
    igual(sala.janela(S, 'gondor', 'mordor'), P.DIAS_SINCRONIA, 'paz = 15 dias')
    sala.definir_janela(S, 'mordor', 'gondor', 3)
    igual(sala.janela(S, 'gondor', 'mordor'), 3, 'par sem ordem')
    sala.processar(S, 1, msg('relogio', {tick = 1000 * dia}), 0)
    sala.processar(S, 2, msg('relogio', {tick = 1005 * dia}), 0)
    local r3 = tem(sala.processar(S, 3, msg('relogio', {tick = 1008 * dia}), 0), 'sincronia').dados
    igual(r3.bloqueado, true, 'mordor 3 dias à frente de gondor em guerra')
    igual(r3.esperando, 'B'); igual(r3.janela_dias, 3)
    local r1 = tem(sala.processar(S, 1, msg('relogio', {tick = 1010 * dia}), 0), 'sincronia').dados
    igual(r1.bloqueado, false, 'erebor em paz: 10 dias de folga não bloqueia')
end)
teste('mapa: regiões e fronteiras', function()
    for _, f in ipairs(mapa.FRONTEIRAS) do
        assert(mapa.regiao(f[1]) and mapa.regiao(f[2]), 'fronteira inválida ' .. f[1] .. '-' .. f[2])
    end
    for _, r in ipairs(mapa.REGIOES) do
        assert(mapa.CUSTO_TERRENO[r.terreno], 'terreno ' .. r.terreno)
        assert(mapa.rota('condado', r.id), 'região isolada ' .. r.id)
    end
    for _, id in ipairs(reinos.ORDEM) do assert(mapa.regiao(mapa.capital(id)), 'capital de ' .. id) end
end)
teste('mapa: tempo de marcha', function()
    local d, cam = mapa.rota('minas_tirith', 'osgiliath')
    igual(#cam, 2); assert(d > 0 and d < 3, 'vizinhos perto: ' .. d)
    igual(mapa.dias_marcha('erebor', 'erebor'), 0)
    local a, b = mapa.dias_entre_reinos('gondor', 'mordor'), mapa.dias_entre_reinos('mordor', 'gondor')
    igual(a, b, 'simétrico')
    assert(mapa.dias_entre_reinos('erebor', 'gondor') > a, 'Erebor mais longe de Gondor que Mordor')
    local j = mapa.janela_guerra('gondor', 'mordor', 15)
    assert(j >= 1 and j <= 15)
end)
teste('mapa: territórios iniciais', function()
    local t = mapa.territorios_iniciais()
    igual(t.erebor, 'erebor'); igual(t.gorgoroth, 'mordor'); igual(t.condado, nil)
    local f = mapa.fronteira_do_reino(t, 'lothlorien')
    assert(#f >= 3, 'Lórien faz fronteira com vizinhos')
    local S = sala_em_jogo()
    igual(S.territorios.minas_tirith, 'gondor', 'territórios ao iniciar')
end)
teste('arte do mapa: marcadores e máscara', function()
    local arte = reqscript('internal/terra-media/mapa_arte')
    igual(#arte.ORDEM_REGIOES, #mapa.REGIOES, 'regiões na máscara')
    for tam, tm in pairs(arte.TAMANHOS) do
        igual(#arte.MASCARAS[tam], tm.h, 'linhas da máscara ' .. tam)
        igual(#arte.MASCARAS[tam][1], tm.w, 'colunas da máscara ' .. tam)
        local usadas = {}
        for _, r in ipairs(mapa.REGIOES) do
            local cx, cy = arte.celula(tam, r.x, r.y)
            local k = cy * tm.w + cx
            if usadas[k] then error(('%s: %s e %s na mesma célula'):format(tam, usadas[k], r.id)) end
            usadas[k] = r.id
            igual(arte.regiao_da_celula(tam, cx, cy), r.id, tam .. ': célula do marcador de ' .. r.id)
        end
    end
    igual(arte.escolher_tamanho(200, 80), 'grande')
    igual(arte.escolher_tamanho(90, 40), 'pequeno')
    igual(arte.regiao_da_celula('grande', 0, 0), nil, 'mar/borda')
end)
teste('embarque sugerido', function()
    local embarque = reqscript('internal/terra-media/embarque')
    local cel = {}
    for x = 0, 9 do for y = 0, 9 do
        cel[#cel + 1] = {x = x, y = y, elevacao = 50, chuva = 50, vegetacao = 50, temperatura = 60, maldade = 20,
                         vulcanismo = 10, selvageria = 30, tipo = 'Grassland'}
    end end
    local function em(x, y) return cel[x * 10 + y + 1] end
    em(7, 2).tipo, em(7, 2).elevacao = 'Mountains', 90          -- montanha a nordeste
    em(8, 7).maldade, em(8, 7).vulcanismo = 95, 80               -- terra maldita a sudeste
    em(5, 5).tipo, em(5, 5).vegetacao = 'Forest', 90             -- floresta no centro
    em(0, 0).tipo = 'Ocean'
    local s = embarque.sugerir({largura = 10, altura = 10, celulas = cel}, reinos.ORDEM)
    -- montanha pura não aceita embarque (P-03): Erebor fica colado nela
    assert(math.abs(s.erebor.x - 7) <= 1 and math.abs(s.erebor.y - 2) <= 1, 'Erebor na borda da montanha')
    assert(not (s.erebor.x == 7 and s.erebor.y == 2), 'Erebor não embarca em montanha pura')
    igual(s.mordor.x .. ',' .. s.mordor.y, '8,7', 'Mordor na terra maldita')
    igual(s.lothlorien.x .. ',' .. s.lothlorien.y, '5,5', 'Lórien na floresta')
    local vistos = {}
    for _, r in pairs(s) do local k = r.x .. ',' .. r.y; assert(not vistos[k], 'repetido'); vistos[k] = true end
end)
-- mundo compartilhado ------------------------------------------------------------
local mundo = reqscript('internal/terra-media/mundo')

-- sistema de arquivos em memória: arquivos[caminho] = conteúdo; pastas[caminho] = true
local function fs_falso(arquivos)
    local fs = {arquivos = arquivos or {}, pastas = {}}
    for c in pairs(fs.arquivos) do fs.pastas[c:match('^(.*)/[^/]*$')] = true end
    function fs.listar(dir)
        local l = {}
        for c in pairs(fs.arquivos) do
            local d, n = c:match('^(.*)/([^/]*)$')
            if d == dir then l[#l + 1] = n end
        end
        table.sort(l)
        return l
    end
    function fs.tamanho(c) return fs.arquivos[c] and #fs.arquivos[c] or nil end
    function fs.existe(c) return fs.arquivos[c] ~= nil or fs.pastas[c] ~= nil end
    function fs.criar_pasta(c) fs.pastas[c] = true return true end
    function fs.renomear(a, b) fs.arquivos[b], fs.arquivos[a] = fs.arquivos[a], nil return true end
    function fs.ler(c, off, n) return fs.arquivos[c] and fs.arquivos[c]:sub(off + 1, off + n) end
    function fs.gravar(c, dados, truncar)
        fs.arquivos[c] = (truncar and '' or (fs.arquivos[c] or '')) .. dados
        return true
    end
    return fs
end

local function mundo_falso()
    local grande = {}
    for i = 1, 5000 do grande[i] = string.char(i % 256) .. 'xyz' end   -- 20 KB binário
    grande = table.concat(grande):rep(4)                                -- 80 KB (3 partes)
    return fs_falso{
        ['save/r1/world.dat'] = 'MUNDO' .. ('\0'):rep(100),
        ['save/r1/unit-1.dat'] = grande,
        ['save/r1/vazio.dat'] = '',
        ['save/r1/dfhack-status.dat'] = 'nao copiar',
        ['save/forte/world.sav'] = 'fortaleza',
    }
end

teste('mundo: manifesto', function()
    local fs = mundo_falso()
    local l = mundo.mundos_disponiveis(fs, 'save/', {'forte', 'r1'})
    igual(#l, 1); igual(l[1], 'r1')
    assert(not mundo.manifesto(fs, 'save/', 'forte'), 'save de fortaleza não pode ser compartilhado')
    local m = mundo.manifesto(fs, 'save/', 'r1')
    igual(#m.arquivos, 3, 'sem arquivos dfhack-*')
    igual(m.arquivos[#m.arquivos].nome, 'world.dat', 'world.dat por último')
    igual(m.total, 105 + 80000)
    assert(mundo.manifesto_valido(m))
    m.arquivos[1].nome = '../../x'
    assert(not mundo.manifesto_valido(m), 'nome com caminho é rejeitado')
    assert(not mundo.nome_seguro('a/b') and not mundo.nome_seguro('..') and mundo.nome_seguro('region 2'))
end)
teste('mundo: download completo', function()
    local fs = mundo_falso()
    local m = mundo.manifesto(fs, 'save/', 'r1')
    local pasta, ja = mundo.destino(fs, 'save/', m)
    igual(ja, true, 'o host já tem')
    igual(pasta, 'r1')
    pasta, ja = mundo.destino(fs, 'save/', m, true)
    igual(pasta, 'r1-tm'); igual(ja, false)
    local dl = mundo.novo_download(fs, 'save/', m, pasta)
    local voltas = 0
    while not dl.concluido and voltas < 100 do
        voltas = voltas + 1
        local pedidos = mundo.proximos_pedidos(dl)
        assert(#pedidos <= mundo.JANELA_PEDIDOS)
        for _, p in ipairs(pedidos) do
            local bytes = mundo.ler_parte(fs, 'save/', m, p.arquivo, p.offset)
            mundo.receber_parte(dl, p, bytes)
            assert(not dl.erro, reqscript('internal/terra-media/idioma').ler(dl.erro))
            -- world.dat só aparece no fim (o DF não lista o mundo incompleto)
            if not dl.concluido then assert(not fs.existe('save/r1-tm/world.dat')) end
        end
    end
    assert(dl.concluido, 'download não terminou')
    igual(mundo.progresso(dl), 1)
    for _, a in ipairs(m.arquivos) do
        igual(fs.arquivos['save/r1-tm/' .. a.nome], fs.arquivos['save/r1/' .. a.nome], a.nome)
    end
    local p2, ja2 = mundo.destino(fs, 'save/', m, true)
    igual(p2, 'r1-tm'); igual(ja2, true, 'cópia completa é reconhecida')
    -- outra pasta com o mesmo nome, mas de outro mundo: não sobrescreve
    fs.arquivos['save/r1-tm/world.dat'] = 'outro'
    igual((mundo.destino(fs, 'save/', m, true)), 'r1-tm2')
end)
teste('mundo: trecho fora de ordem', function()
    local fs = mundo_falso()
    local m = mundo.manifesto(fs, 'save/', 'r1')
    local dl = mundo.novo_download(fs, 'save/', m, 'x')
    local p = mundo.proximos_pedidos(dl)
    mundo.receber_parte(dl, p[2], mundo.ler_parte(fs, 'save/', m, p[2].arquivo, p[2].offset))
    assert(dl.erro, 'deveria acusar ordem errada')
    assert(not mundo.ler_parte(fs, 'save/', m, 99, 0), 'índice inválido')
    assert(not mundo.ler_parte(fs, 'save/', m, 1, -5), 'offset inválido')
end)
teste('sala: mundo compartilhado', function()
    local fs = mundo_falso()
    local n = 0
    local S = sala.nova{versao_mod = 'v', segredo_host = 'S', reinos_validos = REINOS_IDS,
                        gerar_token = function() n = n + 1 return 'tok' .. n end,
                        manifesto = function(p) return mundo.manifesto(fs, 'save/', p) end,
                        ler_parte = function(m, i, o) return mundo.ler_parte(fs, 'save/', m, i, o) end}
    ola(S, 1, 'A', {segredo = 'S', mundo_id = nil}); ola(S, 2, 'B')
    assert(tem(sala.processar(S, 2, msg('definir_mundo', {pasta = 'r1'}), 0), 'erro', 'nao_host'))
    assert(tem(sala.processar(S, 1, msg('definir_mundo', {pasta = 'forte'}), 0), 'erro', 'mundo_invalido'))
    local r = sala.processar(S, 1, msg('definir_mundo', {pasta = 'r1'}), 0)
    local snap = tem(r, 'sala').dados
    igual(snap.mundo.pasta, 'r1'); igual(snap.mundo.versao, 1)
    igual(S.jogadores[1].mundo_estado, 'ok', 'host já tem o mundo')
    local man = tem(sala.processar(S, 2, msg('pedir_manifesto', {}), 0), 'manifesto').dados
    igual(#man.arquivos, 3)
    local parte = tem(sala.processar(S, 2, msg('pedir_parte', {arquivo = 1, offset = 0, versao = 1}), 0), 'mundo_parte')
    igual(#parte.blob, mundo.TAMANHO_PARTE)
    assert(tem(sala.processar(S, 2, msg('pedir_parte', {arquivo = 1, offset = 0, versao = 7}), 0), 'erro', 'mundo_mudou'))
    -- não inicia enquanto B não tiver o mundo
    for i, rr in ipairs({'erebor', 'gondor'}) do
        sala.processar(S, i, msg('escolher_reino', {reino = rr}), 0)
        sala.processar(S, i, msg('pronto', {valor = true}), 0)
    end
    igual(sala.motivo_nao_iniciar(S).k, 'motivo.sem_mundo', 'precisa do mundo')
    sala.processar(S, 2, msg('estado_mundo', {estado = 'baixando', progresso = 0.5}), 0)
    igual(S.jogadores[2].mundo_progresso, 50)
    sala.processar(S, 2, msg('estado_mundo', {estado = 'ok'}), 0)
    igual(sala.motivo_nao_iniciar(S), nil)
    -- o primeiro a entrar numa fortaleza fixa o mundo; outro mundo é recusado
    sala.processar(S, 1, msg('iniciar'), 0)
    sala.processar(S, 1, msg('relogio', {tick = 10, mundo_id = 'W1'}), 0)
    igual(S.mundo_id, 'W1')
    assert(tem(sala.processar(S, 2, msg('relogio', {tick = 10, mundo_id = 'W2'}), 0), 'erro', 'mundo'))
    -- quem ainda não embarcou segura o tempo dos outros
    local s1 = tem(sala.processar(S, 1, msg('relogio', {tick = 10}), 0), 'sincronia').dados
    igual(s1.motivo, 'aguardando_embarque'); igual(s1.esperando, 'B')
end)
teste('sala: renovar após travamento', function()
    local S = nova_sala()
    ola(S, 1, 'A'); ola(S, 2, 'B')
    sala.renovar(S, 1000)
    igual(#sala.expiradas(S, 1000 + P.TIMEOUT_SEGUNDOS - 1), 0)
end)
-- diplomacia e comércio -----------------------------------------------------------
local diplo = reqscript('internal/terra-media/diplomacia')

local function item(chave, valor) return {chave = chave, tipo = 'BAR', material = 'INORGANIC:IRON', valor = valor or 10,
                                           nome = chave} end
local function itens(chave, n, valor)
    local l = {}
    for i = 1, n do l[i] = item(chave, valor) end
    return l
end

teste('diplomacia: guerra, paz e reputação', function()
    local D = diplo.nova()
    igual(diplo.relacao(D, 'gondor', 'mordor').estado, 'paz')
    assert(diplo.declarar_guerra(D, 'mordor', 'gondor'))
    assert(diplo.em_guerra(D, 'gondor', 'mordor'), 'guerra vale para o par')
    igual(diplo.reputacao(D, 'mordor'), 45)
    assert(not diplo.declarar_guerra(D, 'mordor', 'gondor'), 'já em guerra')
    assert(not diplo.propor(D, 'gondor', 'mordor', 'alianca'), 'aliança exige paz')
    local p = assert(diplo.propor(D, 'gondor', 'mordor', 'paz'))
    assert(not diplo.propor(D, 'gondor', 'mordor', 'paz'), 'proposta repetida')
    assert(not diplo.responder(D, p.id, 'erebor', true), 'só o destinatário responde')
    assert(diplo.responder(D, p.id, 'mordor', true))
    igual(diplo.relacao(D, 'gondor', 'mordor').estado, 'paz')
    -- trair um aliado custa caro
    local a = assert(diplo.propor(D, 'erebor', 'gondor', 'alianca'))
    diplo.responder(D, a.id, 'gondor', true)
    assert(diplo.aliados(D, 'gondor', 'erebor') and diplo.tem_passagem(D, 'gondor', 'erebor'))
    diplo.declarar_guerra(D, 'erebor', 'gondor')
    igual(diplo.reputacao(D, 'erebor'), 25)
    assert(not diplo.aliados(D, 'erebor', 'gondor'), 'guerra desfaz a aliança')
    -- IA
    local ia = reqscript('internal/terra-media/ia')
    local regras = reqscript('internal/terra-media/regras')
    local dif, agr = regras.parametros_ia(regras.padrao())
    local prm = {dif = dif, agr = agr}
    igual((ia.avaliar_proposta({diplo = D}, {tipo = 'alianca', de = 'erebor'}, prm)), false, 'reputação baixa')
    igual((ia.avaliar_proposta({diplo = D}, {tipo = 'passagem', de = 'gondor'}, prm)), true)
    igual((ia.avaliar_proposta({diplo = D}, {tipo = 'troca', de = 'gondor'}, prm)), false, 'sem modelo não negocia')
end)
teste('diplomacia: caravana, rota e chegada', function()
    local D = diplo.nova()
    local terr = mapa.territorios_iniciais()
    local d_livre = diplo.rota_caravana(D, terr, 'erebor', 'gondor')
    diplo.declarar_guerra(D, 'lothlorien', 'erebor')
    local d_desvio, caminho = diplo.rota_caravana(D, terr, 'erebor', 'gondor')
    for _, r in ipairs(caminho) do assert(r ~= 'lothlorien', 'caravana não cruza terra inimiga') end
    assert(d_desvio > d_livre, 'o desvio é mais longo')
    local dia = diplo.TICKS_POR_DIA
    local ev = assert(diplo.enviar_caravana(D, terr, 'erebor', 'gondor', itens('BAR::INORGANIC:IRON', 3), 1000 * dia))
    assert(diplo.em_transito(D, 'gondor', 'erebor'))
    igual(#diplo.eventos_para(D, 'gondor', 1000 * dia), 0, 'ainda não chegou')
    igual(#diplo.eventos_para(D, 'gondor', ev.chegada_tick), 1, 'chega na data')
    igual(#diplo.eventos_para(D, 'gondor', ev.chegada_tick + 50 * dia), 1, 'destino adiantado recebe "agora"')
    diplo.confirmar_evento(D, ev.id)
    assert(not diplo.em_transito(D, 'gondor', 'erebor'))
    -- para quem está em guerra, a carga volta
    local nada, err, dev = diplo.enviar_caravana(D, terr, 'erebor', 'lothlorien', itens('X', 2), 0)
    assert(not nada and err and dev, 'recusada com devolução')
    igual(dev.para, 'erebor'); igual(#diplo.eventos_para(D, 'erebor', 0), 1, 'devolução é imediata')
end)
teste('diplomacia: troca', function()
    local D = diplo.nova()
    local terr = mapa.territorios_iniciais()
    local pedido = {{chave = 'MADEIRA', nome = 'madeira', quantidade = 4}}
    local p = assert(diplo.propor(D, 'erebor', 'gondor', 'troca', {oferta = itens('OURO', 2, 100), pedido = pedido}))
    local r, err, dev = diplo.responder(D, p.id, 'gondor', true, {itens = itens('MADEIRA', 3)}, terr, {})
    assert(not r and dev, 'carga insuficiente volta para quem respondeu')
    igual(dev.para, 'gondor')
    assert(D.propostas[p.id], 'a proposta continua de pé')
    r = assert(diplo.responder(D, p.id, 'gondor', true, {itens = itens('MADEIRA', 4)}, terr,
        {erebor = 10, gondor = 20}))
    igual(#r.eventos, 2, 'duas caravanas')
    igual(r.eventos[1].para, 'gondor'); igual(r.eventos[2].para, 'erebor')
    igual(r.eventos[2].partida_tick, 20, 'cada perna parte na data do seu remetente')
    igual(diplo.reputacao(D, 'erebor'), 52)
    -- recusa devolve a oferta
    local p2 = assert(diplo.propor(D, 'erebor', 'gondor', 'troca', {oferta = itens('OURO', 1), pedido = pedido}))
    r = diplo.responder(D, p2.id, 'gondor', false)
    igual(r.eventos[1].tipo, 'devolucao'); igual(r.eventos[1].para, 'erebor')
    local pub = diplo.publico(D)
    igual(#pub.caravanas, 2); igual(pub.caravanas[1].itens, 2)
end)
teste('diplomacia: salvar e restaurar', function()
    local D = diplo.nova()
    diplo.enviar_caravana(D, mapa.territorios_iniciais(), 'erebor', 'gondor', itens('A', 1), 0)
    diplo.propor(D, 'erebor', 'gondor', 'passagem')
    local json = require('json')
    local R = diplo.normalizar(json.decode(json.encode(diplo.para_salvar(D), {pretty = false})))
    igual(#diplo.eventos_para(R, 'gondor', 10 ^ 9), 1)
    local id = diplo.eventos_para(R, 'gondor', 10 ^ 9)[1].id
    assert(R.eventos[id], 'eventos indexados por número depois do JSON')
    assert(next(R.propostas), 'propostas restauradas')
    assert(diplo.responder(R, select(1, next(R.propostas)), 'gondor', true))
end)
teste('sala: diplomacia e eventos', function()
    local S = sala_em_jogo()   -- 1 = erebor, 2 = gondor, 3 = mordor; lothlorien é da IA
    local dia = P.TICKS_POR_DIA
    for i = 1, 3 do sala.processar(S, i, msg('relogio', {tick = 1000 * dia}), 0) end
    assert(sala.reino_da_ia(S, 'lothlorien') and not sala.reino_da_ia(S, 'gondor'))
    -- proposta à IA: passagem aceita, aliança recusada (reputação 50 < 70)
    sala.processar(S, 1, msg('propor', {para = 'lothlorien', tipo = 'passagem'}), 0)
    sala.processar(S, 1, msg('propor', {para = 'lothlorien', tipo = 'alianca'}), 0)
    assert(diplo.tem_passagem(S.diplo, 'erebor', 'lothlorien'))
    assert(not diplo.aliados(S.diplo, 'erebor', 'lothlorien'))
    -- caravana entre jogadores: aviso dos batedores, janela menor e chegada na data
    local r = sala.processar(S, 3, msg('enviar_caravana', {para = 'gondor', itens = itens('BAR', 2)}), 0)
    local av = tem(r, 'aviso'); assert(av and av.para == 2, 'batedores avisam Gondor')
    assert(sala.janela(S, 'mordor', 'gondor') < P.DIAS_SINCRONIA, 'caravana em trânsito encurta a janela')
    igual(sala.janela(S, 'erebor', 'gondor'), P.DIAS_SINCRONIA, 'outros pares não mudam')
    local ev = select(2, next(S.diplo.eventos))
    r = sala.processar(S, 2, msg('relogio', {tick = 1000 * dia}), 0)
    assert(not tem(r, 'eventos'), 'ainda não chegou')
    r = sala.processar(S, 2, msg('relogio', {tick = ev.chegada_tick}), 0)
    local evs = tem(r, 'eventos'); assert(evs, 'chegou'); igual(evs.dados.lista[1].id, ev.id)
    r = sala.processar(S, 2, msg('relogio', {tick = ev.chegada_tick}), 1)
    assert(not tem(r, 'eventos'), 'não reenvia logo em seguida')
    r = sala.processar(S, 2, msg('relogio', {tick = ev.chegada_tick}), 1 + sala.REENVIO_EVENTOS_SEGUNDOS)
    assert(tem(r, 'eventos'), 'reenvia sem confirmação')
    sala.processar(S, 1, msg('evento_ok', {id = ev.id}), 0)
    assert(S.diplo.eventos[ev.id], 'só o destino confirma')
    sala.processar(S, 2, msg('evento_ok', {id = ev.id}), 0)
    assert(not S.diplo.eventos[ev.id], 'confirmado')
    igual(sala.janela(S, 'mordor', 'gondor'), P.DIAS_SINCRONIA, 'sem caravana volta ao normal')
    -- guerra encurta a janela e aparece no snapshot
    r = sala.processar(S, 3, msg('declarar_guerra', {reino = 'gondor'}), 0)
    igual(sala.janela(S, 'gondor', 'mordor'), mapa.janela_guerra('gondor', 'mordor', P.DIAS_SINCRONIA))
    local snap = tem(r, 'sala').dados
    igual(diplo.relacao_publica(snap.diplomacia, 'gondor', 'mordor').estado, 'guerra')
    -- mercado
    sala.processar(S, 2, msg('mercado', {grupos = {{chave = 'BAR', nome = 'barra', quantidade = 3, valor = 30}}}), 0)
    local m = tem(sala.processar(S, 1, msg('pedir_mercado', {reino = 'gondor'}), 0), 'mercado')
    igual(m.dados.grupos[1].quantidade, 3)
end)
teste('ausência: IA e pausa', function()
    local S = sala_em_jogo()
    local r = sala.desconectar(S, 3, 0)
    igual(S.jogadores[3].ia, true); igual(S.jogadores[3].conectado, false)
    assert(tem(r, 'aviso'))
    sala.desconectar(S, 2, 0)
    local s1 = tem(sala.processar(S, 1, msg('relogio', {tick = 0}), 0), 'sincronia').dados
    igual(s1.motivo, 'aguardando_jogadores', 'só 1 conectado pausa')
    -- volta com o token
    local bv = tem(ola(S, 7, 'B', {token = 'tok2'}), 'bem_vindo')
    igual(bv.dados.jogador_id, 2); igual(S.jogadores[2].ia, false); igual(S.conexoes[7], 2)
end)
teste('lobby: sair libera o reino', function()
    local S = nova_sala()
    ola(S, 1, 'A'); sala.processar(S, 1, msg('escolher_reino', {reino = 'erebor'}), 0)
    sala.desconectar(S, 1, 0)
    igual(#S.ordem, 0); igual(#sala.reinos_livres(S), 4)
end)
teste('timeout de conexão', function()
    local S = nova_sala()
    ola(S, 1, 'A'); ola(S, 2, 'B')
    sala.processar(S, 2, msg('relogio', {tick = 0}), 10)
    local exp = sala.expiradas(S, 10 + P.TIMEOUT_SEGUNDOS - 5)
    igual(#exp, 1); igual(exp[1], 1)
end)
teste('salvar e restaurar sala', function()
    local S = sala_em_jogo()
    sala.processar(S, 2, msg('relogio', {tick = 500}), 0)
    local json = require('json')
    local dados = json.decode(json.encode(sala.para_salvar(S), {pretty = false}))
    local R = sala.restaurar(dados, {mundo_id = 'M1', versao_mod = 'v', reinos_validos = REINOS_IDS,
                                     gerar_token = function() return 'x' end})
    igual(R.fase, 'jogo'); igual(#R.ordem, 3); igual(R.jogadores[2].tick, 500)
    igual(R.jogadores[2].conectado, false); igual(R.jogadores[2].ia, true)
    local bv = tem(sala.processar(R, 1, msg('ola', {nome = 'B', versao_mod = 'v', mundo_id = 'M1', token = 'tok2'}), 0), 'bem_vindo')
    igual(bv.dados.jogador_id, 2, 'reconecta após restaurar')
    igual(R.territorios.erebor, 'erebor', 'territórios restaurados')
end)

-- integração (só com fortaleza carregada) -------------------------------------
local adaptador = reqscript('internal/terra-media/df_adaptador')
if adaptador.jogo_carregado() then
    teste('adaptador coleta', function()
        local b = adaptador.coletar()
        assert(#b.unidades > 0, 'sem cidadãos')
        assert(#b.itens > 0, 'sem itens')
        assert(b.fortaleza.site_id >= 0)
        local r = censo.resumir(b, nil)
        igual(r.populacao.total, #b.unidades)
    end)
    teste('mundo: download com arquivos reais', function()
        local fs, base = adaptador.sistema_arquivos(), adaptador.pasta_saves()
        local pastas = mundo.mundos_disponiveis(fs, base, adaptador.listar_pastas(base))
        if #pastas == 0 then return end
        local m = assert(mundo.manifesto(fs, base, pastas[1]))
        local destino = '.terra-media-teste'
        local dl = mundo.novo_download(fs, base, m, destino)
        while not dl.concluido and not dl.erro do
            for _, p in ipairs(mundo.proximos_pedidos(dl)) do
                mundo.receber_parte(dl, p, mundo.ler_parte(fs, base, m, p.arquivo, p.offset))
            end
        end
        assert(not dl.erro, reqscript('internal/terra-media/idioma').ler(dl.erro))
        for _, a in ipairs(m.arquivos) do
            local orig = fs.ler(base .. m.pasta .. '/' .. a.nome, 0, a.tamanho)
            local copia = fs.ler(base .. destino .. '/' .. a.nome, 0, a.tamanho)
            assert(orig == copia, 'conteúdo diferente: ' .. a.nome)
            os.remove(base .. destino .. '/' .. a.nome)
        end
        os.remove(base .. destino .. '/.terra-media')
        dfhack.filesystem.rmdir(base .. destino)
    end)
    teste('catálogo da IA: itens de verdade (criar, chave, valor, retirar)', function()
        local sim = reqscript('internal/terra-media/simulacao')
        local antes = adaptador.contar_mercadorias()
        local itens, cats = {}, {}
        for cat in pairs(sim.CATALOGO) do itens[#itens + 1] = sim.item_de(cat) cats[#cats + 1] = cat end
        igual(adaptador.criar_itens(itens), #itens, 'todos criados (com recipiente e material de reserva)')
        local depois = adaptador.contar_mercadorias()
        local selecao = {}
        for _, cat in ipairs(cats) do
            local ch = sim.CATALOGO[cat].chave
            igual((depois[ch] or 0) - (antes[ch] or 0), 1, cat .. ': chave do catálogo = chave do item real')
            selecao[#selecao + 1] = {chave = ch, quantidade = 1}
        end
        local tirados = assert(adaptador.retirar_mercadorias(selecao))
        igual(#tirados, #cats)
        for _, it in ipairs(tirados) do
            local cat = sim.CHAVES[it.chave]
            igual((sim.classificar(it)), cat, it.chave)
            -- por unidade: a fortaleza pode ter pilhas (ex.: 10 barras do complemento de Erebor)
            local ref = sim.item_de(cat)
            local esperado = ref.valor / math.max(1, ref.pilha or 1)
            local unit = it.valor / math.max(1, it.pilha or 1)
            assert(unit >= esperado * 0.5 and unit <= esperado * 2,
                   ('%s: valor no DF %s longe do VALOR %s'):format(cat, unit, esperado))
        end
    end)
    teste('persistencia ida e volta', function()
        adaptador.salvar_dados('terra-media/teste', {a = 1, b = {c = 'ção'}})
        local v = adaptador.ler_dados('terra-media/teste')
        igual(v.a, 1); igual(v.b.c, 'ção')
        dfhack.persistent.deleteSiteData('terra-media/teste')
    end)
end


-------------------------------------------------------------------------------
-- v0.7: regras, simulação, IA, placar, offline, acordos
-------------------------------------------------------------------------------
local regras = reqscript('internal/terra-media/regras')
local simulacao = reqscript('internal/terra-media/simulacao')
local ia = reqscript('internal/terra-media/ia')
local pontuacao = reqscript('internal/terra-media/pontuacao')
local partida = reqscript('internal/terra-media/partida')
local rede = reqscript('internal/terra-media/rede')

-- nenhum número inválido (negativo, NaN, infinito) no modelo
local function modelo_valido(m, nome)
    local function ok(v, k)
        assert(type(v) == 'number' and v == v and v >= 0 and v < 1e12, ('%s: %s inválido (%s)'):format(nome, k, tostring(v)))
    end
    for k, v in pairs(m.rec) do ok(v, 'rec.' .. k) end
    for k, v in pairs(m.pop) do ok(v, 'pop.' .. k) assert(v == math.floor(v), nome .. ': pop fracionária ' .. k) end
    ok(m.tesouro, 'tesouro')
    assert(m.pop.total <= simulacao.POP_MAX, nome .. ': passou do teto de população')
end

teste('regras: padrão e validação', function()
    local r = regras.padrao('offline')
    igual(r.modo, 'offline'); igual(r.max_jogadores, 1); igual(#r.reinos, 4); igual(r.anos, 5)
    igual(regras.min_jogadores(r), 1); igual(regras.pausa_por_ausencia(r), false)
    local l = regras.normalizar({modo = 'lan', anos = 99, dificuldade = 'impossivel', reinos = {'mordor', 'erebor', 'x'},
                                 max_jogadores = 9, pesos = {riqueza = 500}})
    igual(l.modo, 'lan'); igual(l.anos, 5, 'duração inválida volta ao padrão'); igual(l.dificuldade, 'normal')
    igual(#l.reinos, 2); igual(l.reinos[1], 'erebor', 'ordem oficial'); igual(l.max_jogadores, 2, 'limitado aos reinos')
    igual(l.pesos.riqueza, regras.PESOS_PADRAO.riqueza, 'peso fora da faixa ignorado')
    igual(#regras.normalizar({reinos = {'gondor'}}).reinos, 4, 'menos de 2 reinos: padrão')
    igual(regras.min_jogadores(l), 2); igual(regras.pausa_por_ausencia(l), true)
    igual(regras.proximo(regras.DURACOES, 10), 1); igual(regras.proximo(regras.DURACOES, 5), 7)
    igual(regras.duracao_ticks({anos = 2}), 2 * 403200)
end)

teste('simulação: reino da IA por 10 anos sem valores inválidos', function()
    local terr = mapa.territorios_iniciais()
    for _, id in ipairs(reinos.ORDEM) do
        local m = simulacao.novo_ia(id)
        local renda = simulacao.renda_territorio(id, terr)
        local migrantes = 0
        for d = 1, 10 * simulacao.DIAS_POR_ANO do
            m.foco = ia.foco_desejado(m, regras.AGRESSIVIDADE.normal)
            simulacao.reorganizar(m, 1)
            for _, o in ipairs(simulacao.passo_dia(m, {eficiencia = 0.95, renda = renda})) do
                if o.tipo == 'migrantes' then migrantes = migrantes + o.n end
            end
            if d % 336 == 0 then modelo_valido(m, id .. ' ano ' .. d // 336) end
        end
        assert(m.pop.total > 20, id .. ': a IA cresce (' .. m.pop.total .. ')')
        assert(migrantes > 0, id .. ': recebeu migrantes')
        assert(m.rec.ferro + m.rec.armas + m.rec.armaduras > 0, id .. ': produz metal')
        assert(simulacao.riqueza(m) > 1000, id .. ': acumula riqueza')
    end
end)

teste('simulação: paridade humano x IA e consumo', function()
    -- humano com os mesmos números que uma IA produz exatamente o mesmo (ECO-03)
    local ia_m = simulacao.novo_ia('gondor')
    local resumo = simulacao.resumo(ia_m)
    local hum = simulacao.de_censo('gondor', resumo)
    hum.foco = ia_m.foco
    local a, b = simulacao.producao(ia_m, 1), simulacao.producao(hum, 1)
    for k, v in pairs(a.ganho) do igual(math.floor(v * 1000), math.floor((b.ganho[k] or 0) * 1000), 'ganho ' .. k) end
    -- índices pela mesma fórmula do censo
    local r1 = simulacao.resumo(ia_m)
    local r2 = censo.calcular_indices(ia_m.pop, ia_m.rec, reinos.obter('gondor'))
    igual(math.floor(r1.indices.economia), math.floor(r2.economia))
    -- sem comida nem bebida: fome e mortes, nunca negativo
    local f = simulacao.novo_ia('erebor')
    f.rec.alimentos, f.rec.bebida = 0, 0
    f.pop.trabalhadores = 0
    local antes = f.pop.total
    for _ = 1, 60 do simulacao.passo_dia(f, {}) end
    modelo_valido(f, 'fome')
    assert(f.pop.total < antes, 'a fome mata')
    -- v0.17: orcs/goblins não comem nem bebem — sem estoque, ninguém morre de fome
    local o = simulacao.novo_ia('mordor')
    o.rec.alimentos, o.rec.bebida = 0, 0
    o.pop.trabalhadores = 0
    local antes_o = o.pop.total
    for _ = 1, 60 do simulacao.passo_dia(o, {}) end
    igual(o.fome, 0, 'Mordor não passa fome')
    assert(o.pop.total >= antes_o, 'ninguém morre de fome em Mordor')
    igual(simulacao.abastecimento(o), censo.DIAS_SEM_FOME)
    -- território: só regiões além da capital rendem (v0.17: Lothlórien começa com o Vale do Anduin)
    local terr = mapa.territorios_iniciais()
    igual(next(simulacao.renda_territorio('lothlorien', {lothlorien = 'lothlorien'})), nil, 'só a capital: sem renda')
    assert((simulacao.renda_territorio('lothlorien', terr).alimentos or 0) > 0, 'o Vale do Anduin rende')
    assert((simulacao.renda_territorio('gondor', terr).alimentos or 0) > 0, 'planícies de Gondor dão comida')
end)

teste('simulação: mercadorias de verdade (retirar e receber)', function()
    local m = simulacao.novo_ia('erebor')
    m.rec.ferro, m.rec.bebida = 30, 500
    local merc = simulacao.mercado(m)
    local ferro
    for _, g in ipairs(merc) do if g.categoria == 'ferro' then ferro = g end end
    assert(ferro and ferro.quantidade == 30 and ferro.chave == 'BAR::INORGANIC:IRON')
    assert(not simulacao.retirar(m, {{chave = ferro.chave, quantidade = 31}}), 'não tira além do estoque')
    local itens = assert(simulacao.retirar(m, {{chave = ferro.chave, quantidade = 5}}))
    igual(#itens, 5); igual(m.rec.ferro, 25); igual(itens[1].tipo, 'BAR'); igual(itens[1].material, 'INORGANIC:IRON')
    -- bebida vai em barril, com o conteúdo
    local beb = assert(simulacao.retirar(m, {{chave = simulacao.CATALOGO.bebida.chave, quantidade = 1}}))
    igual(beb[1].tipo, 'BARREL'); igual(beb[1].conteudo[1].tipo, 'DRINK')
    -- outro reino recebe e soma às mesmas categorias
    local g = simulacao.novo_ia('gondor')
    local f0, b0 = g.rec.ferro, g.rec.bebida
    simulacao.receber(g, itens); simulacao.receber(g, beb)
    igual(g.rec.ferro, f0 + 5); igual(g.rec.bebida, b0 + 10)
    -- itens de um humano (serializados pelo adaptador) também são classificados
    igual((simulacao.classificar({tipo = 'BOULDER', material = 'INORGANIC:HEMATITE'})), 'minerio')
    igual((simulacao.classificar({tipo = 'BOULDER', material = 'INORGANIC:GRANITE'})), 'pedra')
    igual((simulacao.classificar({tipo = 'BAR', material = 'INORGANIC:STEEL'})), 'ferro')
    igual((simulacao.classificar({tipo = 'HELM', material = 'INORGANIC:IRON'})), 'armaduras')
    igual((simulacao.classificar({tipo = 'PANTS', material = 'PLANT:GRASS_TAIL_PIG:THREAD'})), 'roupas')
    local t0 = g.tesouro
    simulacao.receber(g, {{tipo = 'FIGURINE', material = 'INORGANIC:GOLD', valor = 300}})
    igual(g.tesouro, t0 + 300, 'o que não é categoria vira riqueza')
    -- renda mensal: frações guardadas para o mês seguinte
    local acum = {}
    igual(#simulacao.itens_de_renda({ferro = 0.6}, acum), 0)
    igual(#simulacao.itens_de_renda({ferro = 0.6}, acum), 1)
    assert(math.abs(acum.ferro - 0.2) < 1e-9)
    -- chave -> categoria (usada pela IA para ler mercados humanos)
    igual(ia.categoria_da_chave('BAR::INORGANIC:IRON'), 'ferro')
    igual(ia.categoria_da_chave('DRINK::PLANT:MUSHROOM_HELMET_PLUMP:DRINK@BARREL'), 'bebida')
    igual(ia.categoria_da_chave('WOOD::PLANT:OAK:WOOD'), 'madeira')
end)

teste('pontuação: normalização, pesos e empates', function()
    local function r(pop, riq, mil) return {resumo = {populacao = {total = pop}, riqueza = riq, indices = {militar = mil, economia = 10}}} end
    local por = {erebor = r(50, 1000, 10), gondor = r(50, 1000, 10), mordor = r(10, 100, 50)}
    por.erebor.territorios, por.gondor.territorios, por.mordor.territorios = 2, 2, 3
    local rk = pontuacao.calcular(por, regras.PESOS_PADRAO)
    igual(#rk, 3)
    igual(rk[1].posicao, 1); igual(rk[2].posicao, 1, 'empate'); igual(rk[3].posicao, 3)
    igual(rk[1].categorias.populacao, 100); igual(rk[3].categorias.militar, 100)
    local v = pontuacao.vencedores(rk)
    igual(#v, 2)
    for _, l in ipairs(rk) do assert(l.total >= 0 and l.total <= 100) end
    -- todos zerados: ninguém quebra (nada a dividir), todos empatados
    local vazio = {resumo = {populacao = {total = 0}, riqueza = 0, indices = {}}}
    local z = pontuacao.calcular({erebor = vazio, gondor = vazio})
    igual(z[1].total, 0); igual(z[2].posicao, 1)
end)

teste('IA: mundos sintéticos (troca, paz, passagem)', function()
    local dif, agr = regras.parametros_ia(regras.padrao())
    local prm = {dif = dif, agr = agr}
    local D = diplo.nova()
    -- Erebor com fome; Gondor (IA) tem comida no mercado
    local eu = simulacao.novo_ia('erebor')
    eu.rec.alimentos, eu.rec.ferro = 1, 60
    local gondor = simulacao.novo_ia('gondor')
    gondor.rec.alimentos = 2000
    local visao = {eu = 'erebor', dia = 10, modelo = eu, diplo = diplo.publico(D),
                   reinos = {erebor = {}, gondor = {}}, mercados = {gondor = simulacao.mercado(gondor)},
                   territorios = mapa.territorios_iniciais()}
    local acoes, log = ia.decidir(visao, {}, prm)
    igual(#acoes, 1, 'uma ação por reavaliação')
    local a = acoes[1]
    igual(a.tipo, 'propor'); igual(a.dados.tipo, 'troca'); igual(a.dados.para, 'gondor')
    igual(ia.categoria_da_chave(a.dados.pedido[1].chave), 'alimentos')
    assert(#a.dados.oferta_selecao > 0, 'oferece as sobras')
    igual(a.motivo.k, 'ia.motivo.falta')
    -- não repete antes da próxima reavaliação
    local mem = {proxima = 100}
    igual(#ia.decidir(visao, mem, prm), 0)
    -- avaliação: oferta boa aceita, ruim recusada, sem estoque recusada
    local pedido = {{chave = simulacao.CATALOGO.alimentos.chave, quantidade = 4}}
    local bom = {tipo = 'troca', de = 'erebor', oferta = itens('BAR::INORGANIC:IRON', 10, 30), pedido = pedido}
    local ruim = {tipo = 'troca', de = 'erebor', oferta = itens('BAR::INORGANIC:IRON', 1, 1), pedido = pedido}
    igual((ia.avaliar_proposta({modelo = gondor, diplo = D}, bom, prm)), true)
    igual((ia.avaliar_proposta({modelo = gondor, diplo = D}, ruim, prm)), false)
    local demais = {tipo = 'troca', de = 'erebor', oferta = bom.oferta,
                    pedido = {{chave = simulacao.CATALOGO.mithril.chave, quantidade = 1}}}
    local ok, motivo = ia.avaliar_proposta({modelo = gondor, diplo = D}, demais, prm)
    igual(ok, false); igual(motivo.k, 'ia.motivo.sem_estoque')
    -- em guerra, um reino pacífico propõe a paz
    diplo.declarar_guerra(D, 'mordor', 'erebor')
    local _, agr_p = regras.parametros_ia({agressividade = 'pacifica'})
    local cheio = simulacao.novo_ia('erebor')
    local v2 = {eu = 'erebor', dia = 5, modelo = cheio, diplo = diplo.publico(D), reinos = {erebor = {}, mordor = {}},
                mercados = {}, territorios = mapa.territorios_iniciais()}
    local a2 = ia.decidir(v2, {}, {dif = dif, agr = agr_p})
    igual(a2[1] and a2[1].dados.tipo, 'paz')
    -- sem faltas e em paz: passagem com o vizinho
    local v3 = {eu = 'gondor', dia = 5, modelo = simulacao.novo_ia('gondor'), diplo = diplo.publico(diplo.nova()),
                reinos = {gondor = {}, mordor = {}}, mercados = {}, territorios = mapa.territorios_iniciais()}
    v3.modelo.rec.alimentos, v3.modelo.rec.bebida = 2000, 2000
    local a3 = ia.decidir(v3, {}, prm)
    igual(a3[1] and a3[1].dados.tipo, 'passagem'); igual(a3[1].alvo, 'mordor')
    -- recusa lembrada: não insiste
    local mem3 = {}
    ia.lembrar_recusa(mem3, 'mordor', 'passagem', 5)
    igual(#ia.decidir(v3, mem3, prm), 0)
end)

teste('rede: conexão em memória (offline)', function()
    local srv = rede.ServidorLocal{}
    local cli = srv:conectar()
    local ids = srv:aceitar()
    igual(#ids, 1)
    assert(cli:enviar(P.codificar('ola', {nome = 'A'})))
    local recebido = srv.conexoes[ids[1]]:receber()
    igual(#recebido, 1); igual(P.decodificar(recebido[1]).dados.nome, 'A')
    srv:enviar(ids[1], P.codificar('sala', {}))
    srv:enviar_blob(ids[1], 'abc')
    local r = cli:receber()
    igual(#r, 2); igual(r[2].blob, 'abc')
    srv:fechar_conexao(ids[1])
    cli:receber()
    igual(cli.viva, false, 'fechar derruba a outra ponta')
end)

-- sala offline com 1 humano (Gondor) e IAs
local function sala_offline(extra)
    local r = regras.padrao('offline')
    for k, v in pairs(extra or {}) do r[k] = v end
    local S = sala.nova{mundo_id = 'M1', versao_mod = 'v', segredo_host = 'S', reinos_validos = REINOS_IDS,
                        gerar_token = function() return 'tk' end, regras = r}
    ola(S, 1, 'Ana', {segredo = 'S'})
    sala.processar(S, 1, msg('escolher_reino', {reino = 'gondor'}), 0)
    return S
end

teste('sala offline: 1 jogador, sem pronto, sem pausa', function()
    local S = sala_offline()
    assert(tem(ola(S, 2, 'Bia'), 'erro', 'sala_cheia'), 'offline aceita 1 jogador')
    igual(sala.motivo_nao_iniciar(S), nil, 'offline não precisa de "pronto"')
    sala.processar(S, 1, msg('iniciar'), 0)
    igual(S.fase, 'jogo')
    igual(#sala.reinos_livres(S), 3)
    igual(S.est.id, 'tk', 'a partida ganha um id (a fortaleza zera os eventos aplicados de outra partida)')
    local ev = diplo.novo_evento(S.diplo, {tipo = 'renda', de = 'gondor', para = 'gondor', chegada_tick = 0, itens = {}})
    local saidas = {}
    local j1 = S.jogadores[S.ordem[1]]
    j1.tick = j1.tick or 0
    sala.entregar_eventos(S, 1, j1, 0, saidas)
    igual(saidas[1] and saidas[1].dados.partida, 'tk', 'eventos levam o id da partida')
    S.diplo.eventos[ev.id] = nil
    local dia = P.TICKS_POR_DIA
    local r = sala.processar(S, 1, msg('relogio', {tick = 100 * dia}), 0)
    igual(tem(r, 'sincronia').dados.bloqueado, false, 'offline nunca pausa por falta de jogadores')
    igual(S.est.inicio_tick, 100 * dia, 'a contagem começa quando o jogador está na fortaleza')
    for k = 1, 4 do sala.processar(S, 1, msg('relogio', {tick = (100 + k * 5) * dia}), 0) end
    igual(S.est.dia, 20, 'a IA anda no relógio do jogador')
    for _, id in ipairs(sala.reinos_livres(S)) do modelo_valido(S.est.modelos[id], id) end
    -- regras no snapshot (visíveis no lobby e na partida)
    igual(sala.snapshot(S).regras.modo, 'offline')
    -- reino fora das regras não pode ser escolhido nem vira IA
    local S2 = sala_offline({reinos = {'gondor', 'mordor'}})
    igual(#sala.reinos_livres(S2), 1)
    assert(tem(sala.processar(S2, 1, msg('escolher_reino', {reino = 'erebor'}), 0), 'erro', 'reino_invalido'))
    -- ausência: desconectar no offline não avisa "jogadores insuficientes"
    local saidas = sala.desconectar(S, 1, 0)
    for _, x in ipairs(saidas) do
        if x.tipo == 'aviso' then assert(x.dados.msg.k ~= 'aviso.jogadores_insuficientes') end
    end
end)

teste('sala: humano negocia com a IA pela mesma API', function()
    local S = sala_offline()
    sala.processar(S, 1, msg('iniciar'), 0)
    sala.processar(S, 1, msg('relogio', {tick = 50 * P.TICKS_POR_DIA}), 0)
    local m = S.est.modelos.erebor
    m.rec.ferro = 40
    -- mercado da IA publicado como o de um jogador
    local merc = tem(sala.processar(S, 1, msg('pedir_mercado', {reino = 'erebor'}), 0), 'mercado').dados.grupos
    local linha
    for _, g in ipairs(merc) do if g.categoria == 'ferro' then linha = g end end
    assert(linha, 'Erebor vende ferro')
    -- troca boa: aceita, caravanas nos dois sentidos, ferro sai do estoque da IA
    local oferta = {}
    for i = 1, 8 do oferta[i] = {chave = 'ARMOR:ITEM_ARMOR_MAIL_SHIRT:INORGANIC:BRONZE', tipo = 'ARMOR',
                                 material = 'INORGANIC:BRONZE', valor = 150} end
    sala.processar(S, 1, msg('propor', {para = 'erebor', tipo = 'troca', oferta = oferta,
                                         pedido = {{chave = linha.chave, quantidade = 5}}}), 0)
    igual(m.rec.ferro, 35, 'a IA entregou 5 barras')
    local ida, volta = 0, 0
    for _, ev in pairs(S.diplo.eventos) do
        if ev.tipo == 'caravana' and ev.para == 'erebor' then ida = ida + 1 end
        if ev.tipo == 'caravana' and ev.para == 'gondor' then volta = volta + 1 end
    end
    igual(ida, 1); igual(volta, 1)
    -- troca ruim: recusada com motivo, oferta devolvida
    local r = sala.processar(S, 1, msg('propor', {para = 'erebor', tipo = 'troca',
        oferta = {{chave = 'BOULDER::INORGANIC:GRANITE', tipo = 'BOULDER', material = 'INORGANIC:GRANITE', valor = 1}},
        pedido = {{chave = linha.chave, quantidade = 20}}}), 0)
    local explicou = false
    for _, x in ipairs(r) do
        if x.tipo == 'aviso' and x.para == 1 and x.dados.msg.k == 'aviso.ia_responde' then explicou = true end
    end
    assert(explicou, 'a IA explica a recusa a quem propôs')
    local devolvida = false
    for _, ev in pairs(S.diplo.eventos) do if ev.tipo == 'devolucao' and ev.para == 'gondor' then devolvida = true end end
    assert(devolvida, 'oferta recusada volta')
    -- caravana chega à IA quando o relógio alcança: os itens entram no estoque
    local ev
    for _, e in pairs(S.diplo.eventos) do if e.tipo == 'caravana' and e.para == 'erebor' then ev = e end end
    local arm0 = m.rec.armaduras
    sala.processar(S, 1, msg('relogio', {tick = ev.chegada_tick + 1}), 0)
    local ganho = m.rec.armaduras - arm0      -- + o que a forja da IA fez enquanto a caravana viajava
    assert(ganho >= 8 and ganho < 10, 'cotas de bronze viraram armaduras no estoque da IA: ' .. ganho)
    -- log das decisões (IA-12)
    local log = tem(sala.processar(S, 1, msg('pedir_log_ia'), 0), 'log_ia').dados.log
    local achou = false
    for _, l in ipairs(log) do if l.acao == 'aceitou.troca' and l.reino == 'erebor' then achou = true end end
    assert(achou, 'decisão registrada com motivo')
end)

teste('IA responde à diplomacia do humano ausente (IA-11)', function()
    local r = regras.padrao('lan')
    local S = sala.nova{mundo_id = 'M1', versao_mod = 'v', segredo_host = 'S', reinos_validos = REINOS_IDS,
                        gerar_token = function() return 'tk' end, regras = r}
    ola(S, 1, 'Ana', {segredo = 'S'}); ola(S, 2, 'Bia')
    sala.processar(S, 1, msg('escolher_reino', {reino = 'gondor'}), 0)
    sala.processar(S, 2, msg('escolher_reino', {reino = 'erebor'}), 0)
    sala.processar(S, 1, msg('pronto', {valor = true}), 0)
    sala.processar(S, 2, msg('pronto', {valor = true}), 0)
    sala.processar(S, 1, msg('iniciar'), 0)
    igual(S.fase, 'jogo', tostring(sala.motivo_nao_iniciar(S)))
    local dia = P.TICKS_POR_DIA
    sala.processar(S, 1, msg('relogio', {tick = 100 * dia}), 0)
    sala.processar(S, 2, msg('relogio', {tick = 100 * dia}), 0)
    sala.processar(S, 1, msg('relogio', {tick = 101 * dia}), 0)
    sala.desconectar(S, 2, 0)
    assert(partida.ausente(S, 'erebor'), 'Bia está ausente')
    sala.processar(S, 1, msg('propor', {para = 'erebor', tipo = 'passagem'}), 0)
    local r = sala.processar(S, 1, msg('propor', {para = 'erebor', tipo = 'troca',
        oferta = {{chave = 'WOOD::PLANT:OAK:WOOD', tipo = 'WOOD', material = 'PLANT:OAK:WOOD', valor = 3}},
        pedido = {{chave = 'BAR::INORGANIC:IRON', quantidade = 1}}}), 0)
    igual(tem(r, 'erro'), nil, 'troca válida')
    for k = 2, 4 do sala.processar(S, 1, msg('relogio', {tick = (100 + k) * dia}), 0) end
    assert(diplo.tem_passagem(S.diplo, 'gondor', 'erebor'), 'a IA aceitou a passagem pelo ausente')
    local troca_pendente = false
    for _, p in pairs(S.diplo.propostas) do if p.tipo == 'troca' and p.para == 'erebor' then troca_pendente = true end end
    assert(troca_pendente, 'troca (itens) fica para o dono decidir quando voltar')
    igual(S.est.modelos.erebor, nil, 'o reino continua humano (a economia dele não é simulada)')
end)

teste('acordos comerciais: parcelas, fim e quebra', function()
    -- entre duas IAs, com a sala de verdade
    local S = sala_offline()
    sala.processar(S, 1, msg('iniciar'), 0)
    sala.processar(S, 1, msg('relogio', {tick = 10 * P.TICKS_POR_DIA}), 0)
    local er, mo = S.est.modelos.erebor, S.est.modelos.mordor
    er.rec.ferro, mo.rec.alimentos = 100, 3000
    for _, mem in pairs(S.est.memorias) do mem.proxima = 1e9 end   -- sem iniciativa: reputação determinística
    local p = assert(diplo.propor(S.diplo, 'erebor', 'mordor', 'acordo', {
        entrega = {{chave = simulacao.CATALOGO.ferro.chave, quantidade = 3}},
        recebe = {{chave = simulacao.CATALOGO.alimentos.chave, quantidade = 2}}, meses = 3}))
    assert(diplo.responder(S.diplo, p.id, 'mordor', true))
    local ac = select(2, next(S.diplo.acordos))
    igual(ac.restantes, 3)
    local rep0 = diplo.reputacao(S.diplo, 'erebor')
    local tick = 10 * P.TICKS_POR_DIA
    for _ = 1, 4 * 28 // 5 + 2 do
        tick = tick + 5 * P.TICKS_POR_DIA
        sala.processar(S, 1, msg('relogio', {tick = tick}), 0)
    end
    igual(next(S.diplo.acordos), nil, 'acordo cumprido termina')
    igual(diplo.reputacao(S.diplo, 'erebor'), rep0 + diplo.REP.acordo_cumprido)
    -- humano que não manda a parcela quebra o acordo e perde reputação
    local p2 = assert(diplo.propor(S.diplo, 'gondor', 'erebor', 'acordo', {
        entrega = {{chave = 'BAR::INORGANIC:SILVER', quantidade = 1}},
        recebe = {{chave = simulacao.CATALOGO.ferro.chave, quantidade = 1}}, meses = 6}))
    assert(diplo.responder(S.diplo, p2.id, 'erebor', true))
    local id2 = select(1, next(S.diplo.acordos))
    local repg = diplo.reputacao(S.diplo, 'gondor')
    local parcela
    for _ = 1, 2 * 28 // 5 + 2 do
        tick = tick + 5 * P.TICKS_POR_DIA
        local r = sala.processar(S, 1, msg('relogio', {tick = tick}), 0)
        local evs = tem(r, 'eventos')
        for _, ev in ipairs(evs and evs.dados.lista or {}) do if ev.tipo == 'parcela' then parcela = ev end end
    end
    assert(parcela and parcela.acordo == id2 and parcela.destino == 'erebor', 'o cliente recebe o pedido da parcela')
    igual(S.diplo.acordos[id2], nil, 'parcela não enviada quebra o acordo')
    igual(diplo.reputacao(S.diplo, 'gondor'), repg + diplo.REP.acordo_quebrado)
end)

teste('simulação longa: 10 anos só com IAs', function()
    local S = sala.nova{mundo_id = 'M1', versao_mod = 'v', reinos_validos = REINOS_IDS,
                        gerar_token = function() return 'tk' end, regras = regras.normalizar({modo = 'lan', anos = 10, condicoes = SO_TEMPO})}
    S.fase = 'jogo'
    S.territorios = partida.territorios_iniciais(S)
    local exec = sala.executor(S, 0, {})
    local tick = 0
    partida.avancar(S, exec, tick)
    local dias = 10 * simulacao.DIAS_POR_ANO
    tick = dias * P.TICKS_POR_DIA
    local n = 0
    while S.fase == 'jogo' and n < dias do
        partida.avancar(S, exec, tick, 50)
        n = n + 50
    end
    igual(S.fase, 'fim', 'acaba pelo tempo')
    for _, id in ipairs(REINOS_IDS) do modelo_valido(S.est.modelos[id], id) end
    local rk = S.est.resultado.ranking
    igual(#rk, 4)
    igual(#S.est.historico.erebor, 10 * 12, 'um registro por mês')
    local propostas, trocas = 0, 0
    for _, l in ipairs(S.est.log) do
        if tostring(l.acao):find('^propor') then propostas = propostas + 1 end
        if l.acao == 'aceitou.troca' then trocas = trocas + 1 end
    end
    assert(propostas > 0, 'as IAs negociam entre si')
    print(('    10 anos: %d propostas/registros, trocas aceitas %d, vencedor %s (%.1f), pop %d/%d/%d/%d'):format(
        propostas, trocas, rk[1].reino, rk[1].total, S.est.modelos.erebor.pop.total, S.est.modelos.gondor.pop.total,
        S.est.modelos.lothlorien.pop.total, S.est.modelos.mordor.pop.total))
end)

teste('partida offline completa (acelerada)', function()
    local S = sala_offline({anos = 1})
    sala.processar(S, 1, msg('iniciar'), 0)
    local tick, dia = 1000 * P.TICKS_POR_DIA, P.TICKS_POR_DIA
    local fim_msg, renda
    for _ = 1, 400 do
        tick = tick + 1 * dia
        sala.processar(S, 1, msg('censo', {populacao = {total = 30, trabalhadores = 15, soldados = 5},
                                          recursos = {alimentos = 300, ferro = 20}, indices = {militar = 80, economia = 200},
                                          riqueza = 40000}), 0)
        local r = sala.processar(S, 1, msg('relogio', {tick = tick}), 0)
        for _, x in ipairs(r) do
            if x.tipo == 'aviso' and x.dados.msg.k == 'aviso.fim_partida' then fim_msg = x end
            if x.tipo == 'eventos' then
                for _, ev in ipairs(x.dados.lista) do
                    if ev.tipo == 'renda' and not renda then
                        renda = ev
                        sala.processar(S, 1, msg('evento_ok', {id = ev.id}), 0)
                    end
                end
            end
        end
        if S.fase == 'fim' then break end
    end
    igual(S.fase, 'fim')
    assert(fim_msg, 'todos são avisados do fim')
    assert(renda and #renda.itens > 0, 'as regiões de Gondor rendem itens de verdade')
    local snap = sala.snapshot(S)
    igual(#snap.partida.resultado.ranking, 4)
    local tem_gondor = false
    for _, l in ipairs(snap.partida.resultado.ranking) do if l.reino == 'gondor' then tem_gondor = true end end
    assert(tem_gondor, 'o humano está no ranking')
    -- depois do fim o tempo fica livre
    igual(tem(sala.processar(S, 1, msg('relogio', {tick = tick + dia}), 0), 'sincronia').dados.bloqueado, false)
    -- salvar e restaurar mantém regras, modelos e resultado
    local json = require('json')
    local S2 = sala.restaurar(json.decode(json.encode(sala.para_salvar(S))),
        {mundo_id = 'M1', versao_mod = 'v', reinos_validos = REINOS_IDS, gerar_token = function() return 'x' end})
    igual(S2.regras.modo, 'offline'); igual(S2.fase, 'fim')
    igual(S2.est.modelos.erebor.pop.total, S.est.modelos.erebor.pop.total)
    igual(#S2.est.resultado.ranking, 4)
end)

-- guerra (v0.9) ------------------------------------------------------------------
local guerra = reqscript('internal/terra-media/guerra')

-- defesa fixa (para testar o exército sem depender de censo)
local function defesa_fixa(n, forca, mult)
    return function() return {n = n, soldados = n, civis = 0, forca_media = forca, mult = mult or 1} end
end
local function tropas(n, forca)
    local t = {}
    for i = 1, n do t[i] = {uid = 1000 + i, forca = forca or 15} end
    return t
end
-- roda o exército até acabar; devolve todos os acontecimentos
local function rodar(Gu, ex, ctx, max)
    local todos = {}
    for d = 1, max or 400 do
        ctx.dia = (ctx.dia or 0) + 1
        for _, a in ipairs(guerra.passo_dia(Gu, ex, ctx)) do todos[#todos + 1] = a end
        if ex.fase == 'fim' then break end
    end
    return todos
end
local function achar(lista, tipo)
    for _, a in ipairs(lista) do if a.tipo == tipo then return a end end
end

teste('guerra: força do soldado e defesa da região', function()
    igual(guerra.forca_soldado({}), 10, 'sem treino e sem equipamento')
    igual(guerra.forca_soldado({habilidade = 10, arma = true, armadura = 4}), 31.2)
    igual(guerra.forca_soldado({habilidade = 10, arma = true, armadura = 4, ferido = true}), 15.6)
    local resumo = {populacao = {total = 20, soldados = 8, criancas = 2}, recursos = {armas = 8, armaduras = 0}}
    local cap = guerra.defesa_da_regiao('erebor', resumo, 'erebor')
    igual(cap.soldados, 8); igual(cap.civis, 10, 'civis adultos defendem a capital'); assert(cap.capital)
    assert(math.abs(cap.mult - 1.4 * 1.5) < 1e-9, 'montanha + fortificação')
    local vale = guerra.defesa_da_regiao('erebor', resumo, 'valle')
    igual(vale.soldados, 2, 'só parte da guarnição defende outra região'); igual(vale.civis, 0)
end)

teste('guerra: formar valida e a passagem decide a rota (GUE-14)', function()
    local Gu, D = guerra.nova(), diplo.nova()
    local T = {minas_tirith = 'gondor', rohan = 'lothlorien', isengard = 'erebor', erebor = 'erebor'}
    local ctx = {diplo = D, territorios = T, dia = 0}
    local dados = {alvo = 'erebor', destino = 'isengard', objetivo = 'saquear', tropas = tropas(5)}
    local ex, err = guerra.formar(Gu, ctx, 'gondor', dados)
    igual(ex, nil); igual(err.k, 'erro.guerra.sem_guerra', 'só contra quem está em guerra')
    diplo.declarar_guerra(D, 'gondor', 'erebor')
    igual(select(2, guerra.formar(Gu, ctx, 'gondor', {alvo = 'erebor', destino = 'rohan', objetivo = 'saquear',
        tropas = tropas(5)})).k, 'erro.guerra.destino_invalido', 'destino tem de ser do alvo')
    igual(select(2, guerra.formar(Gu, ctx, 'gondor', {alvo = 'erebor', destino = 'isengard', objetivo = 'x',
        tropas = tropas(5)})).k, 'erro.guerra.objetivo_invalido')
    igual(select(2, guerra.formar(Gu, ctx, 'gondor', {alvo = 'erebor', destino = 'isengard', objetivo = 'saquear',
        tropas = {}})).k, 'erro.guerra.sem_tropas')
    ex = guerra.formar(Gu, ctx, 'gondor', dados)
    assert(ex, 'exército formado')
    for _, r in ipairs(ex.rota) do assert(r ~= 'rohan', 'sem passagem não atravessa Lórien') end
    local sem = ex.dias_ida
    D.relacoes = D.relacoes   -- passagem com Lórien
    local r = diplo.relacao(D, 'gondor', 'lothlorien'); r.passagem = true
    D.relacoes['gondor|lothlorien'] = r
    local ex2 = guerra.formar(Gu, ctx, 'gondor', dados)
    local passou = false
    for _, x in ipairs(ex2.rota) do if x == 'rohan' then passou = true end end
    assert(passou, 'com passagem a rota corta por Rohan'); assert(ex2.dias_ida < sem, 'e fica mais curta')
    -- inverno deixa a marcha mais lenta
    local inverno = guerra.formar(Gu, {diplo = D, territorios = T, dia = 3 * guerra.DIAS_POR_ESTACAO}, 'gondor', dados)
    assert(inverno.dias_ida > ex2.dias_ida, 'inverno é mais lento')
end)

teste('guerra: marcha, batalha, conquista, saque e volta', function()
    local Gu, D = guerra.nova(), diplo.nova()
    diplo.declarar_guerra(D, 'gondor', 'mordor')
    local T = {minas_tirith = 'gondor', osgiliath = 'gondor', ithilien = 'gondor', minas_morgul = 'mordor',
               gorgoroth = 'mordor'}
    local ctx = {diplo = D, territorios = T, dia = 0, defesa = defesa_fixa(2, 10)}
    local ex = guerra.formar(Gu, ctx, 'gondor', {alvo = 'mordor', destino = 'minas_morgul', objetivo = 'conquistar',
        tropas = tropas(30, 20), suprimentos = {alimentos = 500, bebida = 500}})
    local todos = rodar(Gu, ex, ctx)
    local b = achar(todos, 'batalha')
    assert(b and b.res.vitoria, 'vence a guarnição fraca')
    assert(achar(todos, 'saquear'), 'conquista também saqueia')
    local c = achar(todos, 'conquista')
    assert(c, 'conquistou'); igual(T.minas_morgul, 'gondor', 'a região mudou de dono')
    igual(c.capital, false); igual(Gu.derrotados.mordor, nil, 'Mordor ainda tem a capital')
    assert(achar(todos, 'voltou'), 'o exército voltou')
    igual(ex.fase, 'fim')
    igual(#ex.tropas + #ex.mortos, 30, 'ninguém some da conta')
    assert(ex.suprimentos.alimentos < 500, 'comeu na marcha (ECO-10)')
    local rel = guerra.relatorio(ex)
    igual(rel.partiu, 30); igual(rel.voltaram, #ex.tropas); assert(rel.batalha.vitoria)
    -- a mesma semente dá o mesmo resultado
    local Gu2, T2 = guerra.nova(), {minas_tirith = 'gondor', osgiliath = 'gondor', ithilien = 'gondor',
                                    minas_morgul = 'mordor', gorgoroth = 'mordor'}
    local ctx2 = {diplo = D, territorios = T2, dia = 0, defesa = defesa_fixa(2, 10)}
    local exb = guerra.formar(Gu2, ctx2, 'gondor', {alvo = 'mordor', destino = 'minas_morgul', objetivo = 'conquistar',
        tropas = tropas(30, 20), suprimentos = {alimentos = 500, bebida = 500}})
    rodar(Gu2, exb, ctx2)
    igual(#exb.tropas, #ex.tropas, 'determinístico')
end)

teste('guerra: derrota recua e não conquista', function()
    local Gu, D = guerra.nova(), diplo.nova()
    diplo.declarar_guerra(D, 'gondor', 'mordor')
    local T = {minas_tirith = 'gondor', minas_morgul = 'mordor', gorgoroth = 'mordor'}
    local ctx = {diplo = D, territorios = T, dia = 0, defesa = defesa_fixa(40, 20, 1.4)}
    local ex = guerra.formar(Gu, ctx, 'gondor', {alvo = 'mordor', destino = 'minas_morgul', objetivo = 'conquistar',
        recuo = 0.25, tropas = tropas(10, 10), suprimentos = {alimentos = 500, bebida = 500}})
    local todos = rodar(Gu, ex, ctx)
    local b = achar(todos, 'batalha')
    assert(b and not b.res.vitoria, 'perde para a guarnição forte')
    assert(b.res.perdas_a >= 3, 'recua depois de perder 25%')
    igual(achar(todos, 'conquista'), nil); igual(T.minas_morgul, 'mordor')
    assert(#ex.tropas > 0, 'sobreviventes voltam')
end)

teste('guerra: capital tomada elimina o reino e conquista total (VIT-02)', function()
    local Gu, D = guerra.nova(), diplo.nova()
    diplo.declarar_guerra(D, 'gondor', 'mordor')
    local T = {minas_tirith = 'gondor', gorgoroth = 'mordor', morannon = 'mordor', minas_morgul = 'mordor'}
    local ctx = {diplo = D, territorios = T, dia = 0, defesa = defesa_fixa(0, 0)}
    local ex = guerra.formar(Gu, ctx, 'gondor', {alvo = 'mordor', destino = 'gorgoroth', objetivo = 'conquistar',
        tropas = tropas(10), suprimentos = {alimentos = 500, bebida = 500}})
    local todos = rodar(Gu, ex, ctx)
    assert(achar(todos, 'batalha').res.sem_defesa, 'capital sem defensores')
    local el = achar(todos, 'eliminado')
    assert(el, 'Mordor eliminado'); igual(el.reino, 'mordor')
    igual(T.morannon, 'gondor', 'o conquistador fica com as regiões do derrotado')
    igual(guerra.vencedor_por_conquista(Gu, {'gondor', 'mordor'}), 'gondor')
    igual(guerra.vencedor_por_conquista(Gu, {'gondor', 'mordor', 'erebor'}), nil)
    igual(select(2, guerra.formar(Gu, ctx, 'mordor', {alvo = 'gondor', destino = 'minas_tirith',
        objetivo = 'saquear', tropas = tropas(3)})).k, 'erro.guerra.derrotado')
    assert(diplo.reputacao(D, 'gondor') < diplo.REPUTACAO_INICIAL, 'tomar capital custa reputação')
end)

teste('guerra: sem comida o exército passa fome e deserta; Mordor não come', function()
    local Gu, D = guerra.nova(), diplo.nova()
    diplo.declarar_guerra(D, 'gondor', 'mordor')
    local T = {minas_tirith = 'gondor', gorgoroth = 'mordor'}
    local ctx = {diplo = D, territorios = T, dia = 0, defesa = defesa_fixa(50, 30, 2)}
    local ex = guerra.formar(Gu, ctx, 'gondor', {alvo = 'mordor', destino = 'gorgoroth', objetivo = 'saquear',
        tropas = tropas(40), suprimentos = {alimentos = 0, bebida = 0}})
    local a = guerra.passo_dia(Gu, ex, ctx)
    assert(achar(a, 'evento') and a[1].msg.k == 'guerra.evento.fome', 'avisa a fome')
    for _ = 1, 10 do guerra.passo_dia(Gu, ex, ctx) end
    local fome = 0
    for _, m in ipairs(ex.mortos) do if m.motivo == 'fome' then fome = fome + 1 end end
    assert(fome > 0, 'desertores por fome')
    local exm = guerra.formar(Gu, ctx, 'mordor', {alvo = 'gondor', destino = 'minas_tirith', objetivo = 'saquear',
        tropas = tropas(5)})
    guerra.passo_dia(Gu, exm, ctx)
    igual(exm.fome, 0, 'orcs marcham sem suprimentos')
    local n = guerra.suprimentos_necessarios('gondor', 10, 'gorgoroth', D, T, 0)
    assert(n.alimentos > 0 and n.dias > n.ida, 'ida e volta')
end)

teste('guerra: escolher saque pela capacidade', function()
    local linhas = guerra.escolher_saque({
        {chave = 'A', quantidade = 10, valor = 1000},    -- 100 cada
        {chave = 'B', quantidade = 100, valor = 300},    -- 3 cada
        {chave = 'C', quantidade = 2, valor = 0},
    }, 650)
    igual(#linhas, 2); igual(linhas[1].chave, 'A'); igual(linhas[1].quantidade, 6)
    igual(linhas[2].chave, 'B'); igual(linhas[2].quantidade, 16)
end)

teste('sala: exército humano contra a IA, com baixas e volta (GUE-01..11)', function()
    local S = sala_offline({reinos = {'gondor', 'mordor'}})
    sala.processar(S, 1, msg('iniciar'), 0)
    local dia = P.TICKS_POR_DIA
    local tick = 100 * dia
    sala.processar(S, 1, msg('relogio', {tick = tick}), 0)
    sala.processar(S, 1, msg('censo', {populacao = {total = 20, soldados = 6}, recursos = {}, indices = {}}), 0)
    local m = S.est.modelos.mordor
    m.pop.soldados = 1
    -- sem guerra: recusado, e as unidades voltam pelo evento de retorno
    local r = sala.processar(S, 1, msg('formar_exercito', {alvo = 'mordor', destino = 'morannon', objetivo = 'saquear',
        tropas = {{uid = 7, forca = 20}}, suprimentos = {alimentos = 10, bebida = 10}}), 0)
    assert(tem(r, 'erro'), 'sem guerra declarada')
    local ret
    for _, ev in pairs(S.diplo.eventos) do if ev.tipo == 'retorno' and ev.recusado then ret = ev end end
    assert(ret and ret.vivos[1] == 7 and ret.sobras.alimentos == 10, 'unidades e suprimentos voltam')
    S.diplo.eventos[ret.id] = nil
    sala.processar(S, 1, msg('declarar_guerra', {reino = 'mordor'}), 0)
    local t = {}
    for i = 1, 12 do t[i] = {uid = 100 + i, forca = 25, nome = 'S' .. i} end
    r = sala.processar(S, 1, msg('formar_exercito', {alvo = 'mordor', destino = 'morannon', objetivo = 'conquistar',
        tropas = t, suprimentos = {alimentos = 400, bebida = 400}, ref = 'x1'}), 0)
    local f = tem(r, 'exercito_formado')
    assert(f and f.dados.ref == 'x1', 'confirmação para o cliente')
    igual(#sala.snapshot(S).partida.guerra.exercitos, 1, 'exército aparece no snapshot (mapa)')
    local retorno, conquistou
    for _ = 1, 120 do
        tick = tick + dia
        r = sala.processar(S, 1, msg('relogio', {tick = tick}), 0)
        for _, x in ipairs(r) do
            if x.tipo == 'eventos' then
                for _, ev in ipairs(x.dados.lista) do
                    if ev.tipo == 'retorno' then retorno = ev end
                    sala.processar(S, 1, msg('evento_ok', {id = ev.id}), 0)
                end
            end
            if x.tipo == 'aviso' and x.dados.msg.k == 'guerra.noticia.conquista' then conquistou = true end
        end
        if retorno then break end
    end
    assert(conquistou, 'Morannon conquistado'); igual(S.territorios.morannon, 'gondor')
    assert(retorno, 'o exército voltou à fortaleza')
    igual(#retorno.vivos + #retorno.mortos, 12, 'cada soldado volta vivo ou morto')
    local rel = sala.processar(S, 1, msg('pedir_relatorios', {}), 0)
    igual(#tem(rel, 'relatorios').dados.lista, 1, 'relatório da campanha')
end)

teste('sala: IA em guerra ataca quando vale a pena', function()
    local S = sala_offline({reinos = {'gondor', 'erebor'}, agressividade = 'agressiva'})
    sala.processar(S, 1, msg('iniciar'), 0)
    local dia = P.TICKS_POR_DIA
    local tick = 100 * dia
    sala.processar(S, 1, msg('relogio', {tick = tick}), 0)
    sala.processar(S, 1, msg('censo', {populacao = {total = 7, soldados = 0, trabalhadores = 7}, recursos = {}, indices = {}}), 0)
    local m = S.est.modelos.erebor
    m.pop.soldados, m.rec.alimentos, m.rec.bebida, m.rec.armas = 30, 3000, 3000, 30
    sala.processar(S, 1, msg('declarar_guerra', {reino = 'erebor'}), 0)
    local formou
    for _ = 1, 60 do
        tick = tick + dia
        sala.processar(S, 1, msg('relogio', {tick = tick}), 0)
        for _, ex in pairs(S.est.guerra.exercitos) do if ex.reino == 'erebor' then formou = ex end end
        if formou then break end
    end
    assert(formou, 'Erebor mandou um exército')
    igual(formou.alvo, 'gondor')
    assert(m.pop.soldados < 30, 'os soldados saíram do modelo')
    assert(formou.equip and formou.equip.armas > 0, 'levaram as armas')
end)

teste('sala: conquista total encerra a partida (VIT-02) e o save guarda a guerra', function()
    local S = sala_offline({reinos = {'gondor', 'mordor'}})
    sala.processar(S, 1, msg('iniciar'), 0)
    local dia = P.TICKS_POR_DIA
    local tick = 100 * dia
    sala.processar(S, 1, msg('relogio', {tick = tick}), 0)
    local m = S.est.modelos.mordor
    m.pop.soldados, m.pop.trabalhadores, m.pop.mineiros, m.pop.metalurgicos, m.pop.artesaos = 0, 0, 0, 0, 0
    m.pop.total = 0
    sala.processar(S, 1, msg('declarar_guerra', {reino = 'mordor'}), 0)
    local t = {}
    for i = 1, 8 do t[i] = {uid = i, forca = 20} end
    sala.processar(S, 1, msg('formar_exercito', {alvo = 'mordor', destino = 'gorgoroth', objetivo = 'conquistar',
        tropas = t, suprimentos = {alimentos = 400, bebida = 400}}), 0)
    -- save no meio da marcha
    local json = require('json')
    local S2 = sala.restaurar(json.decode(json.encode(sala.para_salvar(S))),
        {mundo_id = 'M1', versao_mod = 'v', reinos_validos = REINOS_IDS, gerar_token = function() return 'x' end})
    local n = 0
    for _ in pairs(S2.est.guerra.exercitos) do n = n + 1 end
    igual(n, 1, 'exército sobrevive ao save')
    local fim
    for _ = 1, 120 do
        tick = tick + dia
        for _, x in ipairs(sala.processar(S, 1, msg('relogio', {tick = tick}), 0)) do
            if x.tipo == 'aviso' and x.dados.msg.k == 'aviso.fim_conquista' then fim = x end
        end
        if S.fase == 'fim' then break end
    end
    igual(S.fase, 'fim'); assert(fim, 'todos são avisados')
    igual(S.est.resultado.motivo, 'conquista'); igual(S.est.resultado.vencedores[1], 'gondor')
end)

-- Guerra II (v0.12): batalha dentro do DF e tropas próprias --------------------------
local tropas_mod = reqscript('internal/terra-media/tropas')
local batalha_df = reqscript('internal/terra-media/batalha_df')
local tecs_mod = reqscript('internal/terra-media/tecnologias')

teste('tropas: linha e elite por reino, liberada pela tecnologia (RAC-10)', function()
    for _, r in ipairs({'erebor', 'gondor', 'lothlorien', 'mordor'}) do
        local lin = tropas_mod.linha(r)
        assert(lin and not lin.elite and #lin.kit > 0, r .. ': tropa de linha com kit')
        local el
        for _, t in ipairs(tropas_mod.tipos(r)) do if t.elite then el = t end end
        assert(el and el.tecnologia, r .. ': tem elite')
        local tec = tecs_mod.obter(el.tecnologia)
        assert(tec and tec.raca == r, r .. ': a elite depende de uma tecnologia do próprio povo')
        assert(#tropas_mod.RACAS[r] > 0)
    end
    local t = {}
    for i = 1, 10 do t[i] = {uid = i, forca = 10 + i} end
    local sem = tropas_mod.classificar('gondor', t, {})
    for _, s in ipairs(sem) do igual(s.tipo, 'soldado', 'sem tecnologia: todos de linha') end
    local com = tropas_mod.classificar('gondor', t, {guarda_da_cidadela = 30})
    local n_elite = 0
    for i, s in ipairs(com) do
        if s.tipo == 'guarda_da_cidadela' then
            n_elite = n_elite + 1
            assert(t[i].forca >= 18, 'os mais fortes viram elite')
            assert(math.abs(s.forca - t[i].forca * 1.15) < 0.11, 'bônus de força da elite')
        end
    end
    igual(n_elite, 3, '30% viram elite')
    igual(t[10].tipo, nil, 'classificar não mexe na lista original')
    -- kit: o real ganha do kit do tipo; habilidade da IA cresce com a força
    local real = {{tipo = 'WEAPON', sub = 'ITEM_WEAPON_MACE', mat = 'INORGANIC:COPPER', modo = 'arma'}}
    igual(tropas_mod.kit('gondor', {kit = real}), real)
    igual(tropas_mod.kit('gondor', {tipo = 'soldado'})[1].sub, 'ITEM_WEAPON_SPEAR')
    igual(tropas_mod.habilidade('erebor', {hab = {token = 'AXE', nivel = 25}}).nivel, 20)
    assert(tropas_mod.habilidade('mordor', {tipo = 'orc', forca = 30}).nivel >
           tropas_mod.habilidade('mordor', {tipo = 'orc', forca = 10}).nivel)
end)

teste('batalha no DF: montar, avaliar e validar o resultado (GUE-07)', function()
    local ex = {id = 4, reino = 'mordor', alvo = 'gondor', objetivo = 'saquear', recuo = 0.5, tropas = {}}
    for i = 1, batalha_df.MAX_INVASORES + 5 do ex.tropas[i] = {uid = i, forca = 12, tipo = 'orc'} end
    local inv = batalha_df.montar(ex, tropas_mod)
    igual(#inv.tropas, batalha_df.MAX_INVASORES, 'teto de unidades no DF'); igual(inv.acampamento, 5)
    igual(inv.limite, batalha_df.LIMITE_DIAS); igual(inv.racas[1], 'ORC')
    local ks = {}
    for _, s in ipairs(inv.tropas) do assert(not ks[s.k], 'chave única') ks[s.k] = true; assert(#s.kit > 0) end
    ex.objetivo = 'sitiar'
    igual(batalha_df.montar(ex, tropas_mod).limite, batalha_df.DIAS_CERCO_DF, 'o cerco dura mais')
    -- avaliar
    local base = {n = 10, vivos = 10, dias = 1, defensores = 10, defensores_mortos = 0, recuo = 0.5, limite = 7}
    igual(batalha_df.avaliar(base), nil, 'continua')
    local function com(mud) local e = {} for k, v in pairs(base) do e[k] = v end for k, v in pairs(mud) do e[k] = v end return e end
    igual(batalha_df.avaliar(com({vivos = 0})).motivo, 'aniquilados')
    local r = batalha_df.avaliar(com({vivos = 5}))
    assert(r and not r.vitoria and r.motivo == 'recuo', 'recua ao perder metade')
    r = batalha_df.avaliar(com({defensores_mortos = 7}))
    assert(r and r.vitoria and r.motivo == 'defesa_quebrada')
    r = batalha_df.avaliar(com({dias = 7}))
    assert(r and r.vitoria and r.motivo == 'tempo', 'segurou o campo até o fim')
    igual(batalha_df.avaliar(com({n = 0})).motivo, 'sem_invasores')
    -- validar: chaves desconhecidas e repetidas saem; motivo inválido recusa
    local v = batalha_df.validar_resultado(ex, {motivo = 'recuo', mortos = {1, 1, 2, 999}, perdas_d = 3})
    igual(#v.mortos, 2); igual(v.vitoria, false); igual(v.perdas_d, 3)
    igual(batalha_df.validar_resultado(ex, {motivo = 'x'}), nil)
end)

local function ate_fase(Gu, ex, ctx, fase, max)
    local todos = {}
    for _ = 1, max or 200 do
        ctx.dia = ctx.dia + 1
        for _, a in ipairs(guerra.passo_dia(Gu, ex, ctx)) do todos[#todos + 1] = a end
        if ex.fase == fase or ex.fase == 'fim' then break end
    end
    return todos
end

teste('guerra: na capital de um humano a batalha é no DF; resultado e plano B (GUE-07, GUE-08)', function()
    local Gu, D = guerra.nova(), diplo.nova()
    diplo.declarar_guerra(D, 'mordor', 'gondor')
    local cap = mapa.capital('gondor')
    local T = {[cap] = 'gondor', gorgoroth = 'mordor', osgiliath = 'gondor'}
    local no_df = true
    local ctx = {diplo = D, territorios = T, dia = 0, defesa = defesa_fixa(5, 10),
                 batalha_df = function() return no_df end}
    local ex = guerra.formar(Gu, ctx, 'mordor', {alvo = 'gondor', destino = cap, objetivo = 'conquistar',
        tropas = tropas(10, 20)})
    local a = ate_fase(Gu, ex, ctx, 'batalha_df')
    igual(ex.fase, 'batalha_df', 'espera a batalha no DF')
    assert(achar(a, 'invasao'), 'manda a invasão ao defensor')
    igual(achar(a, 'batalha'), nil, 'sem batalha estratégica')
    igual(guerra.posicao(ex), cap)
    for _ = 1, 3 do igual(#guerra.passo_dia(Gu, ex, ctx), 0, 'espera sem fazer nada') end
    local mortos = {ex.tropas[1].k, ex.tropas[2].k, ex.tropas[3].k}
    local r = batalha_df.validar_resultado(ex, {vitoria = true, motivo = 'defesa_quebrada', mortos = mortos,
                                                perdas_d = 6, defensores = 8, dias = 3})
    local s = guerra.resultado_df(Gu, ex, ctx, r)
    local b = achar(s, 'batalha')
    assert(b and b.no_df and b.res.vitoria and b.res.perdas_a == 3 and b.res.perdas_d == 6, 'baixas medidas no DF')
    igual(#ex.tropas, 7)
    for _, m in ipairs(ex.mortos) do igual(m.motivo, 'batalha_df') end
    assert(achar(s, 'conquista') and achar(s, 'eliminado'), 'a capital caiu')
    igual(ex.fase, 'volta')
    igual(guerra.resultado_df(Gu, ex, ctx, r), nil, 'resultado repetido é ignorado')
    -- plano B: sem resultado no prazo, batalha estratégica
    local Gu2, T2 = guerra.nova(), {[cap] = 'gondor', gorgoroth = 'mordor'}
    local ctx2 = {diplo = D, territorios = T2, dia = 0, defesa = defesa_fixa(2, 10), batalha_df = function() return true end}
    local ex2 = guerra.formar(Gu2, ctx2, 'mordor', {alvo = 'gondor', destino = cap, objetivo = 'saquear', tropas = tropas(10, 20)})
    ate_fase(Gu2, ex2, ctx2, 'batalha_df')
    local todos = ate_fase(Gu2, ex2, ctx2, 'volta', batalha_df.espera_max('saquear') + 2)
    assert(achar(todos, 'fim_invasao'), 'os invasores saem do mapa do defensor')
    local bb = achar(todos, 'batalha')
    assert(bb and not bb.no_df, 'decidida no mapa estratégico')
    -- cerco no DF: resistir até o fim derruba a capital sem a fase de cerco estratégico
    local Gu3, T3 = guerra.nova(), {[cap] = 'gondor', gorgoroth = 'mordor'}
    local ctx3 = {diplo = D, territorios = T3, dia = 0, defesa = defesa_fixa(2, 10), batalha_df = function() return true end}
    local ex3 = guerra.formar(Gu3, ctx3, 'mordor', {alvo = 'gondor', destino = cap, objetivo = 'sitiar', tropas = tropas(10, 20)})
    ate_fase(Gu3, ex3, ctx3, 'batalha_df')
    local s3 = guerra.resultado_df(Gu3, ex3, ctx3, batalha_df.validar_resultado(ex3, {vitoria = true, motivo = 'tempo'}))
    assert(achar(s3, 'conquista'), 'cerco resistiu: capital tomada'); igual(T3[cap], 'mordor')
    -- aliados guarnecendo a capital lutam antes, diante dos muros
    local Gu4, T4 = guerra.nova(), {[cap] = 'gondor', gorgoroth = 'mordor'}
    local ctx4 = {diplo = D, territorios = T4, dia = 0, defesa = defesa_fixa(2, 10), batalha_df = function() return true end,
                  reforcos_df = function() return {n = 60, forca_media = 40, mult = 1, reforcos = {}} end}
    local ex4 = guerra.formar(Gu4, ctx4, 'mordor', {alvo = 'gondor', destino = cap, objetivo = 'saquear', tropas = tropas(10, 20)})
    local a4 = ate_fase(Gu4, ex4, ctx4, 'batalha_df')
    local p = achar(a4, 'batalha')
    assert(p and p.previa and not p.res.vitoria, 'os reforços venceram')
    igual(achar(a4, 'invasao'), nil, 'o inimigo nem chega à fortaleza')
    no_df = false
end)

teste('sala: exército da IA vira invasão no DF do humano e o resultado volta (GUE-07)', function()
    local S = sala_offline({reinos = {'gondor', 'mordor'}})
    sala.processar(S, 1, msg('iniciar'), 0)
    local dia = P.TICKS_POR_DIA
    local tick = 100 * dia
    sala.processar(S, 1, msg('relogio', {tick = tick}), 0)
    sala.processar(S, 1, msg('censo', {populacao = {total = 20, soldados = 6}, recursos = {}, indices = {}}), 0)
    sala.processar(S, 1, msg('declarar_guerra', {reino = 'mordor'}), 0)
    S.est.tec.mordor.feitas.forja_negra = 1
    local cap = mapa.capital('gondor')
    local t = {}
    for i = 1, 10 do t[i] = {forca = 10 + i} end
    local saidas = {}
    sala.acao_ia(S, 'mordor', 'formar_exercito', {alvo = 'gondor', destino = cap, objetivo = 'saquear', tropas = t}, 0, saidas)
    local ex
    for _, e in pairs(S.est.guerra.exercitos) do ex = e end
    assert(ex, 'exército da IA formado')
    local elite = 0
    for _, s in ipairs(ex.tropas) do if s.tipo == 'uruk_hai' then elite = elite + 1 end end
    igual(elite, 3, 'Mordor com Forja Negra leva uruk-hai')
    local inv
    for _ = 1, 80 do
        tick = tick + dia
        for _, x in ipairs(sala.processar(S, 1, msg('relogio', {tick = tick}), 0)) do
            if x.tipo == 'eventos' then
                for _, ev in ipairs(x.dados.lista) do
                    if ev.tipo == 'invasao' then inv = ev end
                    igual(ev.tipo == 'baixas', false, 'sem baixas estratégicas')
                    sala.processar(S, 1, msg('evento_ok', {id = ev.id}), 0)
                end
            end
        end
        if inv then break end
    end
    assert(inv, 'o humano recebeu a invasão'); igual(ex.fase, 'batalha_df')
    igual(#inv.invasao.tropas, 10); igual(inv.invasao.reino, 'mordor')
    local k1 = inv.invasao.tropas[1].k
    -- outro reino não pode mandar o resultado
    local r = sala.processar(S, 1, msg('resultado_batalha', {exercito = ex.id, vitoria = false, motivo = 'aniquilados',
        mortos = {k1}, perdas_d = 2, defensores = 14}), 0)
    assert(tem(r, 'resultado_ok'), 'confirmação para parar de reenviar')
    local fim = false
    for _, x in ipairs(r) do if x.tipo == 'aviso' and x.dados.msg.k == 'guerra.noticia.derrota_df' then fim = true end end
    assert(fim, 'notícia da derrota no DF')
    igual(ex.fase, 'volta'); igual(#ex.mortos, 1)
    igual(S.est.censos.gondor.populacao.total, 18, 'o censo já conta os mortos de lá')
    local rel = guerra.relatorios_de(S.est.guerra, 'gondor')
    assert(rel[#rel].defesa and rel[#rel].no_df and rel[#rel].vitoria, 'relatório da defesa no DF')
    -- repetido: confirmado de novo, sem efeito
    local r2 = sala.processar(S, 1, msg('resultado_batalha', {exercito = ex.id, vitoria = true, motivo = 'tempo'}), 0)
    assert(tem(r2, 'resultado_ok')); igual(ex.fase, 'volta')
    -- regra desligada: só estratégica
    S.regras.batalha_df = false
    igual(partida.batalha_no_df(S, {objetivo = 'saquear', destino = cap, alvo = 'gondor'}), false)
end)

-- localização ------------------------------------------------------------------
local idioma = reqscript('internal/terra-media/idioma')
teste('diplomacia: ultimato, tributo, vassalagem, cessão e chamado (DIP-05..07)', function()
    local T = mapa.territorios_iniciais()
    local linhas = {{chave = simulacao.CATALOGO.ferro.chave, quantidade = 5}}
    -- ultimato recusado: guerra sem custo para quem exigiu
    local D = diplo.nova()
    local rep0 = diplo.reputacao(D, 'mordor')
    local p = assert(diplo.propor(D, 'mordor', 'gondor', 'ultimato', {exige = 'regiao', regiao = 'ithilien'}, 0, T))
    igual(p.regiao, 'ithilien')
    local res = assert(diplo.responder(D, p.id, 'gondor', false, nil, T))
    assert(diplo.em_guerra(D, 'mordor', 'gondor'), 'recusou: guerra')
    igual(diplo.reputacao(D, 'mordor'), rep0, 'guerra anunciada não custa reputação')
    igual(res.guerra.a, 'mordor')
    -- ultimato aceito: a região muda de dono (pela partida)
    D = diplo.nova()
    p = assert(diplo.propor(D, 'mordor', 'gondor', 'ultimato', {exige = 'regiao', regiao = 'ithilien'}, 0, T))
    res = assert(diplo.responder(D, p.id, 'gondor', true, nil, T))
    igual(res.cessao.regiao, 'ithilien'); igual(res.cessao.de, 'gondor'); igual(res.cessao.para, 'mordor')
    assert(not diplo.em_guerra(D, 'mordor', 'gondor'))
    -- validações
    igual(select(2, diplo.propor(D, 'mordor', 'gondor', 'ultimato', {exige = 'regiao', regiao = 'minas_tirith'}, 0, T)).k,
          'erro.cessao_capital')
    igual(select(2, diplo.propor(D, 'mordor', 'gondor', 'ultimato', {exige = 'regiao', regiao = 'gorgoroth'}, 0, T)).k,
          'erro.regiao_nao_e_do_reino')
    igual(select(2, diplo.propor(D, 'mordor', 'gondor', 'ultimato', {exige = 'tributo', linhas = linhas, meses = 5}, 0, T)).k,
          'erro.acordo_meses')
    -- tributo em guerra: aceito vira paz + acordo de mão única
    D = diplo.nova()
    diplo.declarar_guerra(D, 'gondor', 'mordor')
    igual(select(2, diplo.propor(D, 'gondor', 'mordor', 'alianca', {}, 0, T)).k, 'erro.faca_paz')
    p = assert(diplo.propor(D, 'gondor', 'mordor', 'tributo', {paga = 'gondor', linhas = linhas, meses = 3}, 0, T))
    res = assert(diplo.responder(D, p.id, 'mordor', true, nil, T))
    assert(not diplo.em_guerra(D, 'gondor', 'mordor'), 'tributo traz a paz')
    igual(res.acordo.de, 'gondor'); igual(res.acordo.restantes, 3); igual(#res.acordo.recebe, 0)
    igual(diplo.parte_de(res.acordo, 'mordor'), res.acordo.recebe, 'quem recebe não manda nada')
    -- vassalagem: sem prazo; parar de pagar acaba com ela e custa reputação
    D = diplo.nova()
    diplo.declarar_guerra(D, 'gondor', 'mordor')
    p = assert(diplo.propor(D, 'mordor', 'gondor', 'vassalagem', {vassalo = 'gondor', linhas = linhas}, 0, T))
    res = assert(diplo.responder(D, p.id, 'gondor', true, nil, T))
    igual(diplo.suserano_de(D, 'gondor'), 'mordor')
    assert(diplo.tem_passagem(D, 'gondor', 'mordor'), 'vassalagem abre passagem')
    igual(diplo.mes_cumprido(D, res.acordo.id), nil); assert(D.acordos[res.acordo.id], 'vassalagem não termina sozinha')
    local Gu = guerra.nova()
    igual(guerra.vencedor_por_conquista(Gu, {'gondor', 'mordor'}, function(r) return diplo.suserano_de(D, r) end),
          'mordor', 'vassalo conta como submetido')
    local repg = diplo.reputacao(D, 'gondor')
    diplo.quebrar_acordo(D, res.acordo.id, 'gondor')
    igual(diplo.suserano_de(D, 'gondor'), nil)
    igual(diplo.reputacao(D, 'gondor'), repg + diplo.REP.vassalo_rebelde)
    -- cessão oferecida em guerra
    D = diplo.nova()
    diplo.declarar_guerra(D, 'gondor', 'mordor')
    p = assert(diplo.propor(D, 'gondor', 'mordor', 'cessao', {cedente = 'gondor', regiao = 'osgiliath'}, 0, T))
    res = assert(diplo.responder(D, p.id, 'mordor', true, nil, T))
    igual(res.cessao.para, 'mordor'); assert(not diplo.em_guerra(D, 'gondor', 'mordor'))
    -- chamado de aliado: recusar custa reputação; aceitar entra na guerra sem custo
    D = diplo.nova()
    p = assert(diplo.propor(D, 'gondor', 'erebor', 'alianca', {}, 0, T))
    assert(diplo.responder(D, p.id, 'erebor', true, nil, T))
    igual(select(2, diplo.propor(D, 'gondor', 'erebor', 'chamado', {inimigo = 'mordor'}, 0, T)).k, 'erro.chamado_sem_guerra')
    diplo.declarar_guerra(D, 'gondor', 'mordor')
    igual(select(2, diplo.propor(D, 'gondor', 'lothlorien', 'chamado', {inimigo = 'mordor'}, 0, T)).k,
          'erro.chamado_sem_alianca')
    local repe = diplo.reputacao(D, 'erebor')
    p = assert(diplo.propor(D, 'gondor', 'erebor', 'chamado', {inimigo = 'mordor'}, 0, T))
    assert(diplo.responder(D, p.id, 'erebor', false, nil, T))
    igual(diplo.reputacao(D, 'erebor'), repe + diplo.REP.recusar_chamado)
    p = assert(diplo.propor(D, 'gondor', 'erebor', 'chamado', {inimigo = 'mordor'}, 0, T))
    res = assert(diplo.responder(D, p.id, 'erebor', true, nil, T))
    assert(diplo.em_guerra(D, 'erebor', 'mordor'), 'aliado entrou na guerra')
    igual(diplo.reputacao(D, 'erebor'), repe + diplo.REP.recusar_chamado, 'atender não custa')
end)

teste('IA: tratados de guerra pela razão de forças e chamado de aliados', function()
    local prm = {dif = regras.DIFICULDADE.normal, agr = regras.AGRESSIVIDADE.normal}
    local D = diplo.nova()
    local function visao(eu_poder, de_poder, inimigo) return {diplo = D, poder = {eu = eu_poder, de = de_poder, inimigo = inimigo}} end
    local ult = {tipo = 'ultimato', de = 'mordor', para = 'gondor', exige = 'regiao', regiao = 'ithilien'}
    igual(ia.avaliar_proposta(visao(100, 120), ult, prm), false, 'forças parecidas: recusa o ultimato')
    igual(ia.avaliar_proposta(visao(100, 1000), ult, prm), true, 'muito mais fraco: cede')
    local ces = {tipo = 'cessao', de = 'gondor', para = 'mordor', cedente = 'gondor', regiao = 'ithilien'}
    igual(ia.avaliar_proposta(visao(1, 1), ces, prm), true, 'receber região: aceita')
    local vas = {tipo = 'vassalagem', de = 'gondor', para = 'mordor', vassalo = 'mordor', linhas = {}}
    igual(ia.avaliar_proposta(visao(1, 1000), vas, prm), false, 'em paz não vira vassalo')
    -- chamado: reputação do aliado e forças somadas contra o inimigo
    local ch = {tipo = 'chamado', de = 'gondor', para = 'erebor', inimigo = 'mordor'}
    igual(ia.avaliar_proposta(visao(100, 100, 150), ch, prm), true)
    igual(ia.avaliar_proposta(visao(10, 10, 500), ch, prm), false, 'inimigo forte demais')
    -- iniciativa: em guerra, chama o aliado que ainda não luta
    local p = assert(diplo.propor(D, 'gondor', 'erebor', 'alianca', {}, 0, {}))
    assert(diplo.responder(D, p.id, 'erebor', true, nil, {}))
    diplo.declarar_guerra(D, 'gondor', 'mordor')
    local v = {eu = 'gondor', dia = 10, diplo = diplo.publico(D), reinos = {}, derrotados = {}}
    local a = ia.chamar_aliados(v, {}, {'erebor', 'lothlorien', 'mordor'})
    igual(a and a.dados.tipo, 'chamado'); igual(a.dados.para, 'erebor'); igual(a.dados.inimigo, 'mordor')
end)

teste('sala: ultimato, prazo, cessão e tributo na partida (DIP-05/06)', function()
    local S = sala_offline({reinos = {'gondor', 'mordor', 'erebor'}})
    sala.processar(S, 1, msg('iniciar'), 0)
    local dia = P.TICKS_POR_DIA
    local tick = 30 * dia
    sala.processar(S, 1, msg('relogio', {tick = tick}), 0)
    for _, mem in pairs(S.est.memorias) do mem.proxima = 1e9 end      -- sem iniciativa da IA
    -- Gondor (humano) com tropas no censo; Mordor (IA) fraquíssimo cede o que o humano exigir
    S.est.censos.gondor = {populacao = {total = 60, soldados = 30, criancas = 5}, recursos = {}, indices = {}, riqueza = 0}
    local mo = S.est.modelos.mordor
    mo.pop.soldados, mo.pop.trabalhadores, mo.pop.mineiros, mo.pop.metalurgicos, mo.pop.artesaos = 0, 0, 0, 0, 0
    mo.pop.total = 0
    local r = sala.processar(S, 1, msg('propor', {para = 'mordor', tipo = 'ultimato', exige = 'regiao', regiao = 'morannon'}), 0)
    igual(tem(r, 'erro'), nil)
    igual(S.territorios.morannon, 'gondor', 'a IA fraca cedeu a região')
    assert(not diplo.em_guerra(S.diplo, 'gondor', 'mordor'))
    -- Erebor (IA) forte recusa: guerra
    r = sala.processar(S, 1, msg('propor', {para = 'erebor', tipo = 'ultimato', exige = 'tributo',
        linhas = {{chave = simulacao.CATALOGO.ferro.chave, quantidade = 5}}, meses = 3}), 0)
    assert(diplo.em_guerra(S.diplo, 'gondor', 'erebor'), 'Erebor recusou o ultimato')
    -- ultimato da IA ao humano: sem resposta no prazo vira guerra
    sala.acao_ia(S, 'mordor', 'propor', {para = 'gondor', tipo = 'ultimato', exige = 'regiao', regiao = 'osgiliath'}, 0, {})
    local pendente
    for _, p in pairs(S.diplo.propostas) do if p.tipo == 'ultimato' and p.para == 'gondor' then pendente = p end end
    assert(pendente and pendente.dia, 'ultimato registrado com o dia')
    for _ = 1, diplo.PRAZO_ULTIMATO + 1 do
        tick = tick + dia
        sala.processar(S, 1, msg('relogio', {tick = tick}), 0)
    end
    igual(S.diplo.propostas[pendente.id], nil, 'o prazo venceu')
    assert(diplo.em_guerra(S.diplo, 'gondor', 'mordor'), 'sem resposta: guerra')
    -- tributo de Mordor (IA, perdendo) ao humano: só Mordor manda parcela; o acordo não quebra
    mo.rec.ferro = 100
    r = sala.processar(S, 1, msg('propor', {para = 'mordor', tipo = 'tributo', paga = 'mordor',
        linhas = {{chave = simulacao.CATALOGO.ferro.chave, quantidade = 5}}, meses = 3}), 0)
    igual(tem(r, 'erro'), nil)
    assert(not diplo.em_guerra(S.diplo, 'gondor', 'mordor'), 'tributo aceito: paz')
    local id = next(S.diplo.acordos)
    assert(id, 'acordo de tributo criado')
    local parcela_humano = false
    for _ = 1, 30 do
        tick = tick + dia
        local rr = sala.processar(S, 1, msg('relogio', {tick = tick}), 0)
        local evs = tem(rr, 'eventos')
        for _, ev in ipairs(evs and evs.dados.lista or {}) do if ev.tipo == 'parcela' then parcela_humano = true end end
    end
    assert(not parcela_humano, 'quem recebe tributo não manda parcela')
    assert(S.diplo.acordos[id], 'o tributo continua')
    assert(mo.rec.ferro < 100, 'Mordor pagou a parcela')
end)

-------------------------------------------------------------------------------
-- v0.10: raças e eventos
-------------------------------------------------------------------------------
local racas = reqscript('internal/terra-media/racas')
local eventos = reqscript('internal/terra-media/eventos')

-- reino "bem abastecido" de 20 pessoas: 120 dias de comida e bebida, camas para todos
local function ctx_base(reino, extra)
    local c = {reino = reino, pop = {total = 20, criancas = 2, soldados = 4, nobres = 1, artesaos = 3},
               rec = {alimentos = 240, bebida = 480, armas = 10}, moradia = 20, arvores = 0, regioes = 1,
               guerra = {dias_paz = 10}, efeitos = {}, dia = 100}
    for k, v in pairs(extra or {}) do c[k] = v end
    return c
end
local function rec(t) local r = {alimentos = 240, bebida = 480, armas = 10} for k, v in pairs(t) do r[k] = v end return r end
local function regra(bem, id) for _, r in ipairs(bem.regras) do if r.id == id then return r end end end

teste('raças: necessidades viram felicidade, moral e produtividade (RAC-07, ECO-07)', function()
    for _, id in ipairs(reinos.ORDEM) do
        local bom = racas.avaliar(ctx_base(id))
        local ruim = racas.avaliar(ctx_base(id, {rec = {alimentos = 0, bebida = 0, armas = 0}, moradia = 0, fome = 3}))
        for _, k in ipairs(racas.NECESSIDADES) do
            assert(bom.necessidades[k] >= 0 and bom.necessidades[k] <= 100, id .. ': necessidade fora da faixa ' .. k)
        end
        -- v0.17: quem não come (Mordor) só sente a falta de casa e de armas
        assert(bom.felicidade > ruim.felicidade + (reinos.nao_come(id) and 3 or 15), id .. ': fome e falta de casa entristecem')
        assert(bom.produtividade > ruim.produtividade, id .. ': povo infeliz produz menos')
        assert(bom.moral > ruim.moral, id .. ': moral acompanha')
        assert(#bom.regras >= 3, id .. ': pelo menos 3 regras próprias')
    end
    -- efeitos temporários somam e vencem
    local c = ctx_base('gondor', {efeitos = {{felicidade = -20, moral = -10, ate = 150}, {moral = 5, ate = 50}}})
    local com = racas.avaliar(c)
    local sem = racas.avaliar(ctx_base('gondor'))
    igual(com.felicidade, sem.felicidade - 20, 'efeito ativo')
    igual(#racas.limpar_efeitos(c.efeitos, 100), 1, 'o vencido sai da lista')
    assert(racas.estresse_diario({felicidade = 10}) > 0 and racas.estresse_diario({felicidade = 90}) < 0,
           'no DF: infeliz ganha estresse, feliz alivia')
    igual(racas.estresse_diario({felicidade = 50}), 0)
    igual(racas.fator_moral(nil), 1); igual(racas.fator_moral(50), 1)
    assert(racas.fator_moral(100) > racas.fator_moral(0))
end)

teste('raças: anões — bebida essencial, amor ao ouro, rancor (RAC-03)', function()
    local com = racas.avaliar(ctx_base('erebor'))
    local sem = racas.avaliar(ctx_base('erebor', {rec = rec({bebida = 10})}))      -- 2,5 dias de bebida
    assert(regra(sem, 'bebida_essencial').ativa and not regra(com, 'bebida_essencial').ativa)
    assert(com.felicidade - sem.felicidade >= 25, 'sem bebida o anão perde o humor')
    assert(com.produtividade - sem.produtividade >= 0.15, 'e produz menos')
    assert(sem.estresse > 0, 'no DF: estresse extra sem bebida')
    -- homens sem bebida sofrem bem menos
    local h_com, h_sem = racas.avaliar(ctx_base('gondor')), racas.avaliar(ctx_base('gondor', {rec = rec({bebida = 10})}))
    assert((com.felicidade - sem.felicidade) > (h_com.felicidade - h_sem.felicidade) + 10, 'a bebida pesa mais aos anões')
    local rico = racas.avaliar(ctx_base('erebor', {rec = rec({ouro = 40, gemas = 20, mithril = 2})}))
    assert(rico.felicidade > com.felicidade and regra(rico, 'amor_ao_ouro').ativa, 'ouro e gemas alegram')
    local atacado = racas.avaliar(ctx_base('erebor', {guerra = {dias_atacado = 20, dias_paz = 0}}))
    igual(atacado.moral - com.moral, 12, 'rancor: moral +15 e felicidade -5 (moral = 0,6·fel + ...)')
end)

teste('raças: elfos — desmatamento, beleza, vida longa, talans (RAC-04)', function()
    local base = racas.avaliar(ctx_base('lothlorien'))
    local desmatou = racas.avaliar(ctx_base('lothlorien', {arvores = 10}))   -- 5 árvores por 10 elfos no mês
    assert(regra(desmatou, 'desmatamento').ativa and not regra(base, 'desmatamento').ativa)
    assert(base.felicidade - desmatou.felicidade >= 30, 'elfos perdem humor ao desmatar')
    assert(desmatou.produtividade < base.produtividade, 'e produtividade')
    local homens = racas.avaliar(ctx_base('gondor', {arvores = 10}))
    igual(homens.felicidade, racas.avaliar(ctx_base('gondor')).felicidade, 'homens não ligam para árvores')
    local belo = racas.avaliar(ctx_base('lothlorien', {pop = {total = 20, criancas = 2, soldados = 2, nobres = 1, artesaos = 8},
                                                       rec = rec({roupas = 40, tecido = 20})}))
    assert(belo.felicidade > base.felicidade, 'beleza e artesanato alegram')
    igual(racas.natalidade('lothlorien'), 0.4, 'vida longa: nascem poucos')
    assert(racas.resistencia_doenca('lothlorien') < 0.5, 'e quase não adoecem')
    igual(racas.avaliar(ctx_base('lothlorien', {moradia = 0})).felicidade, base.felicidade, 'talans: moradia não pesa')
    assert(racas.avaliar(ctx_base('erebor', {moradia = 0})).felicidade < racas.avaliar(ctx_base('erebor')).felicidade,
           'para os anões, pesa')
    -- no modelo: elfos derrubam bem menos árvores pela mesma madeira
    local e, g = simulacao.novo_ia('lothlorien'), simulacao.novo_ia('gondor')
    for _ = 1, 56 do simulacao.passo_dia(e, {}) simulacao.passo_dia(g, {}) end
    assert(e.cortes < g.cortes * 0.3, ('colheita gentil: %.1f x %.1f'):format(e.cortes, g.cortes))
end)

teste('raças: homens — adaptáveis, comércio, expansão (RAC-05)', function()
    igual(racas.multiplicador_renda('gondor'), 1.15); igual(racas.multiplicador_renda('erebor'), 1)
    local base = racas.avaliar(ctx_base('gondor'))
    local comercio = racas.avaliar(ctx_base('gondor', {dias_comercio = 20}))
    assert(comercio.moral > base.moral and regra(comercio, 'comercio').ativa, 'caravana recente anima')
    igual(racas.avaliar(ctx_base('gondor', {dias_comercio = 200})).moral, base.moral, 'comércio antigo não conta')
    local grande = racas.avaliar(ctx_base('gondor', {regioes = 5}))
    assert(grande.moral >= base.moral + 12, 'expansão: cada região dá moral')
    assert(racas.natalidade('gondor') > 1)
    -- renda de território na partida: Gondor recebe mais que um reino neutro com as mesmas regiões
    local S = sala_offline()
    sala.processar(S, 1, msg('iniciar'), 0)
    sala.processar(S, 1, msg('relogio', {tick = 10 * P.TICKS_POR_DIA}), 0)
    S.est.bem.gondor = {produtividade = 1}
    local r = partida.renda_do_reino(S, 'gondor')
    local bruto = simulacao.renda_territorio('gondor', partida.territorios_produtivos(S))
    for k, v in pairs(bruto) do assert(math.abs(r[k] - v * 1.15) < 1e-9, 'adaptáveis: +15% em ' .. k) end
end)

teste('raças: orcs — hierarquia, sede de conquista, força e armas (RAC-06)', function()
    local base = racas.avaliar(ctx_base('mordor'))
    local sem_chefes = racas.avaliar(ctx_base('mordor', {pop = {total = 20, criancas = 2, soldados = 1, nobres = 0, artesaos = 3}}))
    assert(regra(sem_chefes, 'hierarquia').ativa and not regra(base, 'hierarquia').ativa)
    assert(sem_chefes.moral < base.moral and sem_chefes.disputa >= 3, 'sem hierarquia: moral cai e disputas crescem')
    local vitoria = racas.avaliar(ctx_base('mordor', {guerra = {dias_vitoria = 10, dias_paz = 0}}))
    local paz = racas.avaliar(ctx_base('mordor', {guerra = {dias_paz = 300}}))
    assert(vitoria.moral >= base.moral + 20, 'vitória anima os orcs')
    assert(paz.moral <= base.moral - 15 and paz.estresse > 0, 'paz longa os deixa inquietos')
    local desarmado = racas.avaliar(ctx_base('mordor', {rec = rec({armas = 0})}))
    igual(base.moral - desarmado.moral, 15, 'armas: +10 com arsenal, -5 sem')
    local seco = racas.avaliar(ctx_base('mordor', {rec = rec({bebida = 0})}))
    igual(seco.felicidade, base.felicidade, 'orcs não precisam de bebida')
end)

teste('simulação: produtividade e natalidade mudam a economia (ECO-07)', function()
    local a, b = simulacao.novo_ia('erebor'), simulacao.novo_ia('erebor')
    for _ = 1, 168 do
        simulacao.passo_dia(a, {produtividade = 1.2})
        simulacao.passo_dia(b, {produtividade = 0.6})
    end
    assert(simulacao.riqueza(a) > simulacao.riqueza(b) * 1.1, 'povo feliz produz mais')
    assert(a.moradia > 0, 'artesãos constroem moradia')
    modelo_valido(a, 'a'); modelo_valido(b, 'b')
    -- natalidade: o mesmo reino com natalidade 0 não tem filhos
    local c = simulacao.novo_ia('gondor')
    c.rec.alimentos, c.rec.bebida = 5000, 5000
    c.pop.trabalhadores = 60
    local nasc = 0
    for _ = 1, 200 do
        for _, o in ipairs(simulacao.passo_dia(c, {natalidade = 0})) do if o.tipo == 'nascimento' then nasc = nasc + 1 end end
    end
    igual(nasc, 0)
    igual(simulacao.adicionar_pop(c, 3), 3); assert(simulacao.perder(c, 'alimentos', 0.5) > 0)
end)

teste('guerra: a moral pesa na batalha (ECO-07)', function()
    local alta = guerra.defesa_da_regiao('gondor', {populacao = {total = 20, soldados = 5}}, 'minas_tirith', 100)
    local baixa = guerra.defesa_da_regiao('gondor', {populacao = {total = 20, soldados = 5}}, 'minas_tirith', 0)
    local neutra = guerra.defesa_da_regiao('gondor', {populacao = {total = 20, soldados = 5}}, 'minas_tirith')
    assert(alta.mult > neutra.mult and neutra.mult > baixa.mult)
    -- muitas batalhas iguais, só a moral muda: o animado vence mais
    local function mata(moral)
        local v = 0
        for s = 1, 40 do
            local ex = {tropas = tropas(30, 15), postura = 'equilibrada', recuo = 0.75, fome = 0, rng = s * 7919, moral = moral}
            v = v + guerra.batalha(ex, {n = 30, forca_media = 15, mult = 1}).perdas_d
        end
        return v
    end
    local a, b = mata(100), mata(0)
    assert(a > b * 1.1, ('exército animado mata mais (%d x %d)'):format(a, b))
end)

-- sorteio previsível
local function semente(s) return function() s = (s * 1103515245 + 12345) % 2147483648 return s / 2147483648 end end

teste('eventos: sorteio determinístico, condições e tipos (PRO-06)', function()
    local ctx = {reino = 'erebor', resumo = {populacao = {total = 30}, abastecimento_dias = 60},
                 bem = {moral = 60, disputa = 1, necessidades = {comida = 80}}, terrenos = {montanha = 2},
                 terreno_capital = 'montanha', conquistadas = {}, resistencia = 1}
    local a, b = {}, {}
    local sa, sb = semente(5), semente(5)
    for i = 1, 50 do a[i] = tostring(eventos.sortear(ctx, sa, 'frequentes')) b[i] = tostring(eventos.sortear(ctx, sb, 'frequentes')) end
    igual(table.concat(a, ','), table.concat(b, ','), 'mesma semente, mesmos eventos (todos os computadores)')
    igual(eventos.sortear(ctx, semente(1), 'nenhum'), nil, 'regra "nenhum" desliga')
    local p = eventos.pesos(ctx)
    igual(p.revolta, 0, 'sem revolta com moral alta')
    assert(p.mina_rara > eventos.PESO_BASE.mina_rara, 'montanha favorece mina rara')
    local triste = {reino = 'mordor', resumo = {populacao = {total = 30}, abastecimento_dias = 5},
                    bem = {moral = 20, disputa = 6}, terrenos = {}, conquistadas = {'x'}}
    p = eventos.pesos(triste)
    assert(p.revolta > 0 and p.disputa_interna > eventos.PESO_BASE.disputa_interna * 5, 'moral baixa: revolta e disputa')
    igual(p.migracao, 0, 'sem comida ninguém migra')
    local elfo = eventos.pesos({reino = 'lothlorien', resumo = {populacao = {total = 30}, abastecimento_dias = 60},
                                bem = {moral = 60}, resistencia = racas.resistencia_doenca('lothlorien')})
    assert(elfo.epidemia < eventos.PESO_BASE.epidemia * 0.5, 'elfos quase não adoecem')
    -- todo tipo gera um evento com mensagem
    local s = semente(9)
    for _, id in ipairs(reinos.ORDEM) do
        ctx.reino = id
        for _, tipo in ipairs(eventos.TIPOS) do
            local ev = eventos.gerar(tipo, ctx, s)
            assert(ev and ev.tipo == tipo and ev.reino == id, tipo)
            assert(eventos.chave_msg(ev):find('^acontecimento%.'), tipo .. ': chave')
        end
    end
    igual(eventos.gerar('mina_rara', {reino = 'erebor'}, semente(3)).variante, 'mithril', 'Erebor acha mithril')
end)

-- aplica um evento à força e devolve o que a sala mandou para o humano (Gondor)
local function evento_humano(S)
    for _, ev in pairs(S.diplo.eventos) do
        if ev.tipo == 'acontecimento' and ev.para == 'gondor' then S.diplo.eventos[ev.id] = nil return ev end
    end
end

teste('eventos: efeito no modelo da IA e no DF do humano (PRO-07)', function()
    local S = sala_offline({eventos = 'nenhum', historicos = false})
    sala.processar(S, 1, msg('iniciar'), 0)
    sala.processar(S, 1, msg('relogio', {tick = 10 * P.TICKS_POR_DIA}), 0)
    sala.processar(S, 1, msg('censo', {populacao = {total = 20, soldados = 4, trabalhadores = 10},
                                      recursos = {alimentos = 200, bebida = 300}, indices = {}, camas = 12, arvores = 0}), 0)
    sala.processar(S, 1, msg('relogio', {tick = 11 * P.TICKS_POR_DIA}), 0)
    local avisos = {}
    -- IA: mina de mithril em Erebor entra no estoque do modelo
    local m = S.est.modelos.erebor
    local antes = {m.rec.minerio, m.rec.mithril}
    partida.aplicar_evento(S, eventos.gerar('mina_rara', {reino = 'erebor'}, semente(2)), avisos)
    assert(m.rec.minerio > antes[1] and m.rec.mithril > antes[2], 'minério e mithril no modelo')
    -- IA: desastre tira estoque; migração soma gente; efeito temporário entra no bem-estar
    local mad = m.rec.alimentos
    partida.aplicar_evento(S, {tipo = 'desastre', reino = 'erebor', variante = 'inundacao',
                               perda = {cat = 'alimentos', frac = 0.5}, temporario = {felicidade = -30, dias = 10}}, avisos)
    assert(m.rec.alimentos < mad * 0.6, 'inundação estraga comida')
    local fel = S.est.bem.erebor.felicidade
    partida.atualizar_bem(S)
    assert(S.est.bem.erebor.felicidade < fel, 'efeito temporário pesa na felicidade')
    local pop = m.pop.total
    partida.aplicar_evento(S, {tipo = 'migracao', reino = 'erebor', migrantes = 4}, avisos)
    igual(m.pop.total, pop + 4)
    -- IA: invasão luta contra a guarnição e mata gente de verdade no modelo
    simulacao.tirar_soldados(m, m.pop.soldados)
    pop = m.pop.total
    partida.aplicar_evento(S, {tipo = 'invasao', reino = 'erebor', invasao = {criatura = 'trolls', n = 6, forca = 45}}, avisos)
    assert(m.pop.total < pop, 'trolls matam defensores')
    assert(pop - m.pop.total <= math.ceil(pop * eventos.MAX_BAIXAS), 'mas não exterminam o reino')
    -- humano: o evento vai para o DF com itens de verdade, mortes, doença e humor
    partida.aplicar_evento(S, eventos.gerar('descoberta', {reino = 'gondor'}, semente(4)), avisos)
    local ev = evento_humano(S)
    assert(ev and #ev.itens >= 4 and ev.msg.k == 'acontecimento.descoberta', 'itens da descoberta')
    assert(ev.humor and ev.humor.estresse < 0, 'alegria no DF')
    partida.aplicar_evento(S, {tipo = 'epidemia', reino = 'gondor', doenca = 0.3, temporario = {saude = -40, dias = 56}}, avisos)
    ev = evento_humano(S)
    igual(ev.doenca, 0.3, 'doença no DF')
    partida.aplicar_evento(S, {tipo = 'invasao', reino = 'gondor', invasao = {criatura = 'trolls', n = 8, forca = 45}}, avisos)
    ev = evento_humano(S)
    assert(ev.mortos > 0 and ev.msg.p.mortos == ev.mortos, 'baixas da invasão vão para o DF')
    assert(S.est.censos.gondor.populacao.total < 20, 'e para o censo guardado')
    partida.aplicar_evento(S, eventos.gerar('migracao', {reino = 'gondor'}, semente(4)), avisos)
    ev = evento_humano(S)
    assert(ev.migrantes, 'migrantes do DF')
    -- revolta numa região conquistada: ela fica livre (vale igual para todos)
    S.territorios.morannon = 'gondor'
    partida.aplicar_evento(S, {tipo = 'revolta', reino = 'gondor', variante = 'regiao', regiao_livre = 'morannon'}, avisos)
    igual(S.territorios.morannon, nil, 'região revoltada fica livre')
    -- registro público dos acontecimentos e bem-estar no snapshot
    local snap = sala.snapshot(S).partida
    assert(#snap.acontecimentos >= 7, 'acontecimentos no snapshot')
    assert(snap.bem.gondor and snap.bem.gondor.felicidade and #snap.bem.gondor.regras == 3 + #racas.REGRAS_COMUNS,
           'bem-estar no snapshot')
    assert(#snap.efeitos.gondor >= 1, 'efeitos no snapshot')
end)

teste('eventos: partida de 2 anos com eventos e a Terceira Era (PRO-06..08)', function()
    local function rodar_partida(r)
        local S = sala_offline(r)
        sala.processar(S, 1, msg('iniciar'), 0)
        local tick = 100 * P.TICKS_POR_DIA
        for _ = 1, 2 * 336 + 10 do
            tick = tick + P.TICKS_POR_DIA
            sala.processar(S, 1, msg('censo', {populacao = {total = 25, soldados = 5, trabalhadores = 12, nobres = 1},
                                              recursos = {alimentos = 300, bebida = 400}, indices = {}, camas = 25}), 0)
            local saidas = sala.processar(S, 1, msg('relogio', {tick = tick}), 0)
            for _, x in ipairs(saidas) do
                if x.tipo == 'eventos' then
                    for _, ev in ipairs(x.dados.lista) do sala.processar(S, 1, msg('evento_ok', {id = ev.id}), 0) end
                end
            end
            if S.fase == 'fim' then break end
        end
        return S
    end
    -- pacífica: o humano do teste fica parado em 25 habitantes e, desde a v0.17 (Mordor não passa mais fome), uma
    -- IA normal o conquista em 2 anos — o teste é sobre eventos, não guerra
    local S = rodar_partida({anos = 2, eventos = 'frequentes', historicos = true, condicoes = SO_TEMPO,
                             agressividade = 'pacifica'})
    igual(S.fase, 'fim')
    local hist, alea, tipos = 0, 0, {}
    for _ in pairs(S.est.historicos) do hist = hist + 1 end
    for _, a in ipairs(S.est.acontecimentos) do
        if a.k:find('^acontecimento%.') then alea = alea + 1 tipos[a.k] = true end
    end
    igual(hist, #eventos.HISTORICOS, 'todos os eventos da Terceira Era acontecem')
    assert(alea >= 8, 'eventos aleatórios ao longo da partida (' .. alea .. ')')
    for _, id in ipairs(sala.reinos_livres(S)) do modelo_valido(S.est.modelos[id], id) end
    local n = 0
    for _ in pairs(tipos) do n = n + 1 end
    print(('    2 anos: %d históricos, %d aleatórios (%d tipos), moral %d/%d/%d/%d'):format(hist, alea, n,
        S.est.bem.erebor and S.est.bem.erebor.moral or -1, S.est.bem.gondor.moral,
        S.est.bem.lothlorien and S.est.bem.lothlorien.moral or -1, S.est.bem.mordor and S.est.bem.mordor.moral or -1))
    -- regras desligadas: nada acontece
    local S2 = rodar_partida({anos = 1, eventos = 'nenhum', historicos = false})
    local aleatorios2 = 0
    for _, a in ipairs(S2.est.acontecimentos) do
        if a.k:find('^acontecimento%.') or a.k:find('^historico%.') then aleatorios2 = aleatorios2 + 1 end
    end
    igual(aleatorios2, 0, 'sem eventos quando a regra desliga (v0.11: tecnologias e feitos também são acontecimentos)')
    -- salvar e restaurar mantém efeitos, históricos feitos e acontecimentos
    local json = require('json')
    local S3 = sala.restaurar(json.decode(json.encode(sala.para_salvar(S))),
        {mundo_id = 'M1', versao_mod = 'v', reinos_validos = REINOS_IDS, gerar_token = function() return 'x' end})
    igual(#S3.est.acontecimentos, #S.est.acontecimentos)
    assert(S3.est.historicos.cerco_de_gondor, 'históricos feitos ficam no save')
end)

teste('regras: eventos e Terceira Era', function()
    local r = regras.padrao('offline')
    igual(r.eventos, 'normais'); igual(r.historicos, true)
    local n = regras.normalizar({eventos = 'raros', historicos = false})
    igual(n.eventos, 'raros'); igual(n.historicos, false)
    igual(regras.normalizar({eventos = 'x'}).eventos, 'normais')
    for _, e in ipairs(regras.EVENTOS) do assert(eventos.FREQUENCIA[e], e) end
    igual(#regras.descricao(r), 6, 'v0.11: + condições de vitória e perfil; v0.12: + batalha no DF')
    igual(r.batalha_df, true); igual(regras.normalizar({batalha_df = false}).batalha_df, false)
end)

-- no DF (só com uma fortaleza carregada): invasores criados pelo mod (v0.12, P-02)
teste('DF: invasores criados, armados, hostis e retirados (adaptador v0.12)', function()
    local adaptador = reqscript('internal/terra-media/df_adaptador')
    if not adaptador.jogo_carregado() or #adaptador.defensores_no_mapa() == 0 then return end
    local ex = {id = 999, reino = 'gondor', alvo = 'x', objetivo = 'saquear', recuo = 0.5,
                tropas = {{uid = 1, forca = 20, tipo = 'guarda_da_cidadela'}, {uid = 2, forca = 12, tipo = 'soldado'}}}
    local inv = batalha_df.montar(ex, tropas_mod)
    local criados = adaptador.criar_invasores(inv)
    igual(#criados, 2, 'dois invasores no mapa')
    local uids = {}
    for _, c in ipairs(criados) do
        uids[#uids + 1] = c.uid
        local u = df.unit.find(c.uid)
        assert(u and u.pos.x >= 0, 'no mapa')
        assert(dfhack.units.isInvader(u) and u.flags4.agitated_wilderness_creature, 'hostil')
        assert(#u.inventory >= 3, 'armado e vestido')
        igual(df.creature_raw.find(u.race).creature_id, 'HUMAN')
    end
    igual(#adaptador.estado_invasores(uids).vivos, 2)
    adaptador.guiar_invasores(uids)
    igual(adaptador.retirar_invasores(uids), 2, 'saem do mapa')
    igual(#adaptador.estado_invasores(uids).vivos, 0)
end)

-- no DF (só com uma fortaleza carregada): humor, camas, perdas — sem deixar marcas
teste('DF: humor, camas e perdas (adaptador v0.10)', function()
    local a = reqscript('internal/terra-media/df_adaptador')
    if not a.jogo_carregado() then return end
    local antes = a.estresse_medio()
    if not antes then return end
    local n = a.afetar_humor(10000, nil, nil, 1)
    assert(n > 0, 'cidadãos afetados')
    assert(a.estresse_medio() >= antes + 9000, 'o estresse sobe de verdade')
    a.afetar_humor(-10000, nil, nil, 1)
    assert(math.abs(a.estresse_medio() - antes) <= 1, 'e volta')
    assert(a.contar_camas() >= 0)
    igual(a.perder_itens('alimentos', 0), 0, 'fração zero não destrói nada')
    igual(a.perder_itens('xyz', 1), 0, 'categoria desconhecida')
    assert(type(df.job_type.FellTree) == 'number', 'trabalho de corte existe')
end)

-------------------------------------------------------------------------------
-- v0.11: tecnologias, IA completa e vitória completa
-------------------------------------------------------------------------------
local tecnologias = reqscript('internal/terra-media/tecnologias')

-- itens que um humano retirou da fortaleza para pagar (o adaptador marca a categoria)
local function pagamento(t)
    local l = {}
    for cat, n in pairs(t) do
        for _ = 1, n do l[#l + 1] = {tipo = 'BLOCKS', material = 'INORGANIC:X', cat_pagamento = cat, pilha = 1} end
    end
    return l
end
local function partida_iniciada(extra)
    local S = sala_offline(extra)
    sala.processar(S, 1, msg('iniciar'), 0)
    local tick = 30 * P.TICKS_POR_DIA
    sala.processar(S, 1, msg('relogio', {tick = tick}), 0)
    return S, tick
end
-- avança `dias` dias confirmando os eventos do humano; devolve os eventos recebidos
local function avancar_dias(S, tick, dias, censo_humano)
    local recebidos = {}
    for _ = 1, dias do
        tick = tick + P.TICKS_POR_DIA
        if censo_humano then sala.processar(S, 1, msg('censo', censo_humano), 0) end
        for _, x in ipairs(sala.processar(S, 1, msg('relogio', {tick = tick}), 0)) do
            if x.tipo == 'eventos' then
                for _, ev in ipairs(x.dados.lista) do
                    recebidos[#recebidos + 1] = ev
                    sala.processar(S, 1, msg('evento_ok', {id = ev.id}), 0)
                end
            end
        end
        if S.fase == 'fim' then break end
    end
    return tick, recebidos
end

teste('tecnologias: árvore por povo, requisitos, custo e especialização (PRO-01..03)', function()
    for _, id in ipairs(reinos.ORDEM) do
        igual(#tecnologias.do_reino(id), 18, id .. ': 14 comuns + 4 do povo')
        local leg = tecnologias.legado_de(id)
        assert(leg and leg.raca == id, id .. ': tem legado')
    end
    for _, t in ipairs(tecnologias.TECNOLOGIAS) do
        for _, r in ipairs(t.requer or {}) do assert(tecnologias.obter(r), t.id .. ' requer ' .. r) end
        for _, s in ipairs(t.estruturas or {}) do assert(tecnologias.ESTRUTURA[s], t.id .. ' estrutura ' .. s) end
    end
    local e = tecnologias.novo_estado()
    local ctx = {reino = 'gondor', estado = e, estruturas = {}, pop = {trabalhadores = 10, total = 20}}
    local ok, m = tecnologias.pode_pesquisar('agricultura_avancada', ctx)
    igual(ok, false); igual(m.k, 'tec.motivo.estrutura')
    ctx.estruturas.fazenda = 1
    assert(tecnologias.pode_pesquisar('agricultura_avancada', ctx), 'com a fazenda pode')
    igual(select(2, tecnologias.pode_pesquisar('forja_negra', ctx)).k, 'tec.motivo.outro_povo')
    igual(select(2, tecnologias.pode_pesquisar('agricultura_de_rio', ctx)).k, 'tec.motivo.requer')
    igual(select(2, tecnologias.pode_pesquisar('x', ctx)).k, 'tec.motivo.desconhecida')
    tecnologias.iniciar(e, 'agricultura_avancada')
    igual(select(2, tecnologias.pode_pesquisar('agricultura_avancada', ctx)).k, 'tec.motivo.em_andamento')
    igual(select(2, tecnologias.pode_pesquisar('escrita', ctx)).k, 'tec.motivo.ocupado', 'uma pesquisa por vez')
    local feita
    local total = tecnologias.dias('agricultura_avancada')
    igual(total, 28 * tecnologias.FATOR_DIAS)
    for d = 1, total + 10 do feita = feita or tecnologias.avancar(e, 1, d) end
    igual(feita, 'agricultura_avancada'); igual(e.feitas.agricultura_avancada, total)
    igual(tecnologias.quantas(e), 1); igual(tecnologias.pontos(e), 1)
    assert(math.abs(tecnologias.fator(tecnologias.bonus(e, {}), 'agricultura') - 1.10) < 1e-9, '+10% agricultura')
    -- especialização: 25% mais barata e rápida no ramo; definitiva
    local custo0, dias0 = tecnologias.custo('fortificacoes'), tecnologias.dias('fortificacoes')
    assert(tecnologias.especializar(e, 'militar'))
    igual(select(2, tecnologias.especializar(e, 'cultural')).k, 'tec.motivo.ja_especializado')
    igual(tecnologias.custo('fortificacoes', e.esp).pedra, math.ceil(custo0.pedra * 0.75))
    igual(tecnologias.dias('fortificacoes', e.esp), math.ceil(dias0 * 0.75))
    igual(tecnologias.custo('escrita', e.esp).madeira, 10, 'outro ramo: preço cheio')
    assert(math.abs(tecnologias.bonus(e, {}).forca - 0.10) < 1e-9, 'especialização militar dá força')
    -- receitas do DF controladas pela árvore (P-04)
    local bl = tecnologias.receitas_bloqueadas({})
    assert(bl.STEEL_MAKING and bl.MAKE_PARCHMENT, 'sem tecnologia: bloqueadas')
    local bl2 = tecnologias.receitas_bloqueadas({metalurgia_avancada = 1})
    igual(bl2.STEEL_MAKING, nil, 'metalurgia libera o aço'); assert(bl2.MAKE_PARCHMENT)
    -- estruturas (PRO-04)
    igual(select(2, tecnologias.pode_construir('templo', {templo = 1})).k, 'tec.motivo.ja_tem')
    igual(select(2, tecnologias.pode_construir('templo', {}, {id = 'fazenda'})).k, 'tec.motivo.obra')
    igual(select(2, tecnologias.pode_construir('templo', {}, nil, {pedra = 1})).k, 'tec.motivo.recurso')
    igual(tecnologias.contar_estruturas({templo = 1, fazenda = 2, x = 1}), 2)
    -- estado salvo: normalizar descarta lixo
    local n = tecnologias.normalizar_estado({feitas = {escrita = 3, inexistente = 1}, esp = 'militar'})
    igual(n.feitas.escrita, 3); igual(n.feitas.inexistente, nil)
end)

teste('simulação: obras da IA levam dias, pagam o custo e dão bônus (PRO-04)', function()
    local m = simulacao.novo_ia('gondor')
    m.rec.pedra, m.rec.madeira = 200, 200
    local p0 = m.rec.pedra
    assert(simulacao.construir(m, 'templo'))
    igual(m.rec.pedra, p0 - 30, 'pagou a pedra')
    igual((simulacao.construir(m, 'mercado')), false, 'uma obra por vez')
    local pronta
    for _ = 1, 60 do
        for _, o in ipairs(simulacao.passo_dia(m, {})) do if o.tipo == 'estrutura' then pronta = o.id end end
        if pronta then break end
    end
    igual(pronta, 'templo'); igual(m.estruturas.templo, 1); igual(m.obra, nil)
    -- itens do custo saem inteiros do estoque, como um humano paga
    local itens = assert(simulacao.itens_do_custo(m, {madeira = 3}))
    local s = simulacao.somar_itens(itens)
    assert((s.madeira or 0) >= 3, 'itens cobrem o custo')
    igual(simulacao.somar_itens(pagamento({pedra = 4})).pedra, 4, 'pagamento do humano pela categoria marcada')
    -- convocação de emergência
    local sold = m.pop.soldados
    local k = simulacao.convocar(m, 3)
    igual(m.pop.soldados, sold + k); assert(k > 0)
    modelo_valido(m, 'obra')
end)

teste('sala: pesquisa do humano paga com itens, recusa devolve, IA especializa e pesquisa (PRO-02, IA-04)', function()
    local S, tick = partida_iniciada()
    local censo_h = {populacao = {total = 30, trabalhadores = 10, soldados = 4}, recursos = {}, indices = {},
                     estruturas = {fazenda = 1}}
    sala.processar(S, 1, msg('censo', censo_h), 0)
    -- pagamento incompleto: recusa e devolve os itens
    local r = sala.processar(S, 1, msg('pesquisar', {tec = 'agricultura_avancada', itens = pagamento({madeira = 5})}), 0)
    assert(tem(r, 'erro'), 'faltou madeira')
    local dev
    for _, ev in pairs(S.diplo.eventos) do if ev.tipo == 'devolucao' and ev.motivo == 'pesquisa_recusada' then dev = ev end end
    assert(dev and #dev.itens == 5, 'os itens voltam para a fortaleza')
    r = sala.processar(S, 1, msg('pesquisar', {tec = 'agricultura_avancada', itens = pagamento({madeira = 20, pedra = 10})}), 0)
    igual(tem(r, 'erro'), nil)
    igual(S.est.tec.gondor.atual.id, 'agricultura_avancada')
    local _, evs = avancar_dias(S, tick, tecnologias.dias('agricultura_avancada') + 10, censo_h)
    assert(S.est.tec.gondor.feitas.agricultura_avancada, 'concluída')
    local chegou
    for _, ev in ipairs(evs) do if ev.tipo == 'tecnologia' and ev.tec == 'agricultura_avancada' then chegou = true end end
    assert(chegou, 'o DF do humano recebe a tecnologia (receitas e treino)')
    igual(S.est.estat.gondor.tecnologias, 1)
    -- especialização do humano
    assert(not tem(sala.processar(S, 1, msg('especializar', {ramo = 'militar'}), 0), 'erro'))
    assert(tem(sala.processar(S, 1, msg('especializar', {ramo = 'cultural'}), 0), 'erro'), 'definitiva')
    -- a IA especializou-se pela personalidade e pesquisa pagando do próprio modelo
    local algum = false
    for _, id in ipairs(sala.reinos_livres(S)) do
        local e = S.est.tec[id]
        assert(e and e.esp == ia.PERSONALIDADES[id].especializacao, id .. ': especialização da personalidade')
        if e.atual or next(e.feitas) then algum = true end
    end
    assert(algum, 'a IA pesquisa')
    -- regra desligada: não há pesquisa
    local S2 = partida_iniciada({tecnologias = false})
    assert(tem(sala.processar(S2, 1, msg('pesquisar', {tec = 'escrita', itens = {}}), 0), 'erro'))
    avancar_dias(S2, 30 * P.TICKS_POR_DIA, 30)
    for _, e in pairs(S2.est.tec or {}) do
        assert(not (e.atual or next(e.feitas or {})), 'a IA também não pesquisa')
    end
end)

teste('partida: colonizar uma região livre vizinha (IA-07)', function()
    local S, tick = partida_iniciada()
    for _, mem in pairs(S.est.memorias) do mem.proxima = 1e9 end
    local livres = partida.ocupaveis(S, 'gondor')
    assert(#livres > 0, 'Gondor tem vizinhas livres')
    local alvo = livres[1]
    assert(tem(sala.processar(S, 1, msg('ocupar', {regiao = alvo, itens = pagamento({alimentos = 10})}), 0), 'erro'),
        'custo incompleto')
    igual(tem(sala.processar(S, 1, msg('ocupar', {regiao = alvo, itens = pagamento(partida.OCUPAR_CUSTO)}), 0), 'erro'), nil)
    assert(S.est.ocupacoes[alvo], 'colonos a caminho')
    igual(select(2, partida.ocupar(S, 'gondor', alvo, pagamento(partida.OCUPAR_CUSTO))).k, 'erro.ocupar.em_andamento')
    igual(select(2, partida.ocupar(S, 'gondor', mapa.capital('mordor'), {})).k, 'erro.ocupar.tem_dono')
    avancar_dias(S, tick, 60)
    igual(S.territorios[alvo], 'gondor', 'a região passou a ser de Gondor')
    igual(S.est.estat.gondor.ocupadas, 1)
end)

teste('guerra: reforço guarnece região do aliado e o exército recua (GUE-12, IA-06)', function()
    local Gu, D = guerra.nova(), diplo.nova()
    local T = {minas_tirith = 'gondor', osgiliath = 'gondor', erebor = 'erebor', valle = 'erebor'}
    local ctx = {diplo = D, territorios = T, dia = 0}
    local dados = {alvo = 'gondor', destino = 'osgiliath', objetivo = 'defender', tropas = tropas(6),
                   suprimentos = {alimentos = 200, bebida = 200}}
    igual(select(2, guerra.formar(Gu, ctx, 'erebor', dados)).k, 'erro.guerra.nao_aliado')
    D.relacoes['erebor|gondor'] = {estado = 'paz', alianca = true}
    igual(select(2, guerra.formar(Gu, ctx, 'gondor', {alvo = 'gondor', destino = 'minas_tirith', objetivo = 'defender',
        tropas = tropas(2)})).k, 'erro.guerra.destino_invalido', 'a própria capital já se defende')
    local ex = assert(guerra.formar(Gu, ctx, 'erebor', dados))
    for _ = 1, 200 do
        ctx.dia = ctx.dia + 1
        guerra.passo_dia(Gu, ex, ctx)
        if ex.fase == 'guarnicao' then break end
    end
    igual(ex.fase, 'guarnicao')
    igual(#guerra.reforcos(Gu, 'osgiliath'), 1)
    -- perdas na defesa são divididas com o reforço
    guerra.baixas_exercito(ex, 2, 'batalha')
    igual(#ex.tropas, 4)
    assert(guerra.recuar(Gu, ex, ctx), 'recua')
    igual(ex.fase, 'volta'); igual(#guerra.reforcos(Gu, 'osgiliath'), 0)
    igual(guerra.recuar(Gu, ex, ctx), false, 'voltando não recua de novo')
    -- a aliança acabou: a guarnição volta sozinha
    local ex2 = assert(guerra.formar(Gu, ctx, 'erebor', dados))
    for _ = 1, 200 do
        ctx.dia = ctx.dia + 1
        guerra.passo_dia(Gu, ex2, ctx)
        if ex2.fase == 'guarnicao' then break end
    end
    D.relacoes['erebor|gondor'] = {estado = 'paz'}
    for _ = 1, 3 do ctx.dia = ctx.dia + 1 guerra.passo_dia(Gu, ex2, ctx) end
    igual(ex2.fase, 'volta', 'sem aliança não fica')
end)

teste('IA: personalidades diferentes por povo (IA-08)', function()
    local tipos = {}
    for _, id in ipairs(reinos.ORDEM) do
        local p = ia.personalidade(id, {})
        assert(not tipos[p.tipo], 'personalidade repetida: ' .. p.tipo)
        tipos[p.tipo] = true
        igual(p.situacao, 'normal')
    end
    -- o mais fraco fica acuado (ataca antes e recruta mais); o líder destacado ataca um pouco mais
    local p = ia.personalidade('lothlorien', {poderes = {lothlorien = 10, mordor = 50, gondor = 40}})
    igual(p.situacao, 'acuado'); assert(p.soldados > ia.PERSONALIDADES.lothlorien.soldados)
    local l = ia.personalidade('mordor', {placar = {{reino = 'mordor', total = 70}, {reino = 'gondor', total = 40}}})
    igual(l.situacao, 'lider')
    assert(ia.PERSONALIDADES.mordor.expansao > ia.PERSONALIDADES.lothlorien.expansao, 'Mordor expande mais')
    assert(ia.PERSONALIDADES.gondor.defesa_aliados > ia.PERSONALIDADES.mordor.defesa_aliados, 'Gondor socorre aliados')
end)

teste('partida: vitórias por dominação, riqueza e tecnologia (VIT-03..05)', function()
    -- dominação: metade das regiões por 2 meses
    local S = partida_iniciada()
    local meta = math.ceil(#mapa.REGIOES * partida.FRACAO_DOMINACAO)
    local caps = {}
    for _, id in ipairs(reinos.ORDEM) do caps[mapa.capital(id)] = true end
    local n = simulacao.regioes_do_reino('gondor', S.territorios)
    for _, r in ipairs(mapa.REGIOES) do
        if n >= meta then break end
        if S.territorios[r.id] ~= 'gondor' and not caps[r.id] then S.territorios[r.id] = 'gondor' n = n + 1 end
    end
    local av = {}
    partida.dominacao_do_dia(S, av)
    igual(av[1] and av[1].k, 'vitoria.aviso_dominacao', 'todos são avisados')
    igual(S.fase, 'jogo')
    S.est.dia = S.est.dia + partida.DIAS_DOMINACAO
    partida.dominacao_do_dia(S, av)
    igual(S.fase, 'fim'); igual(S.est.resultado.motivo, 'dominacao'); igual(S.est.resultado.vencedores[1], 'gondor')
    -- condição desligada: nada acontece
    local Sd = partida_iniciada({condicoes = {dominacao = false}})
    for id, dono in pairs(S.territorios) do Sd.territorios[id] = dono end
    local av2 = {}
    partida.dominacao_do_dia(Sd, av2)
    igual(#av2, 0, 'dominação desligada')
    -- riqueza: muito acima do segundo por 6 meses
    local Se = partida_iniciada()
    Se.est.censos.gondor = {populacao = {total = 60, soldados = 5}, recursos = {}, indices = {},
                            riqueza = partida.RIQUEZA_ECONOMICA * 2}
    for _, id in ipairs(sala.reinos_livres(Se)) do
        local m = Se.est.modelos[id]
        for k in pairs(m.rec) do m.rec[k] = 0 end
        m.tesouro = 0
    end
    for i = 1, partida.MESES_ECONOMICA do
        igual(Se.fase, 'jogo', 'ainda não no mês ' .. i)
        partida.economica_do_mes(Se, {})
    end
    igual(Se.fase, 'fim'); igual(Se.est.resultado.motivo, 'economica')
    -- tecnologia: concluir o legado do povo
    local St = partida_iniciada()
    local leg = tecnologias.legado_de('gondor')
    local e = partida.estado_tec(St, 'gondor')
    for _, r in ipairs(leg.requer) do e.feitas[r] = 1 end
    local ctx_leg = {reino = 'gondor', estado = e, estruturas = {biblioteca = 1, templo = 1}, pop = {total = 50}}
    igual(select(2, tecnologias.pode_pesquisar(leg.id, ctx_leg)).k, 'tec.motivo.minimo', 'o legado exige saber acumulado')
    for _, t in ipairs(tecnologias.do_reino('gondor')) do
        if tecnologias.quantas(e) < tecnologias.LEGADO_MINIMO and not t.legado then e.feitas[t.id] = 1 end
    end
    assert(tecnologias.pode_pesquisar(leg.id, ctx_leg))
    e.atual = {id = leg.id, progresso = leg.dias - 0.5, total = leg.dias}
    local av3 = {}
    partida.pesquisas_do_dia(St, av3)
    igual(St.fase, 'fim'); igual(St.est.resultado.motivo, 'tecnologica'); igual(St.est.resultado.vencedores[1], 'gondor')
    igual(av3[#av3].k, 'aviso.fim_tecnologica')
end)

teste('pontuação: 10 categorias, perfis de peso, condições e feitos (VIT-04, VIT-06)', function()
    igual(#regras.CATEGORIAS, 10)
    for p, pesos in pairs(regras.PESOS_PERFIL) do
        local s = 0
        for _, c in ipairs(regras.CATEGORIAS) do s = s + (pesos[c] or 0) end
        igual(s, 100, 'perfil ' .. p)
    end
    local n = regras.normalizar({perfil = 'conquista'})
    igual(n.perfil, 'conquista'); igual(n.pesos.conquistas, regras.PESOS_PERFIL.conquista.conquistas)
    local p = regras.normalizar({perfil = 'personalizado', pesos = {riqueza = 100}})
    igual(p.perfil, 'personalizado'); igual(p.pesos.riqueza, 100)
    igual(regras.normalizar({perfil = 'x'}).perfil, 'equilibrado')
    local c = regras.normalizar({condicoes = {tempo = false}})
    igual(regras.condicao(c, 'tempo'), false); igual(regras.condicao(c, 'conquista'), true)
    igual(regras.condicao({}, 'dominacao'), true, 'regras antigas: tudo ligado')
    local l = pontuacao.calcular({a = {resumo = {}, tecnologia = 10, estruturas = 2},
                                  b = {resumo = {}, tecnologia = 5, estruturas = 4}}, regras.PESOS_PADRAO)
    local por = {}
    for _, x in ipairs(l) do por[x.reino] = x end
    igual(por.a.categorias.tecnologia, 100); igual(por.b.categorias.tecnologia, 50); igual(por.b.categorias.estruturas, 100)
    local f = {}
    for _, id in ipairs(pontuacao.feitos_novos({tecnologias = 8, batalhas_v = 3, batalhas_d = 0}, {})) do f[id] = true end
    assert(f.primeira_tecnologia and f.sabios and f.invicto, 'feitos alcançados')
    igual(f.conquistador, nil)
    igual(#pontuacao.feitos_novos({tecnologias = 8}, {primeira_tecnologia = 1, sabios = 1}), 0, 'não repete')
end)

teste('partida: 10 anos com tecnologias, obras, colonização e guerra sem valores inválidos', function()
    local S, tick = partida_iniciada({anos = 10, agressividade = 'agressiva'})
    local censo_h = {populacao = {total = 30, soldados = 6, trabalhadores = 14, nobres = 1},
                     recursos = {alimentos = 300, bebida = 400}, indices = {}, camas = 30, estruturas = {fazenda = 1}}
    avancar_dias(S, tick, 10 * 336 + 20, censo_h)
    igual(S.fase, 'fim', 'a partida termina')
    local motivo = S.est.resultado.motivo
    assert(({tempo = 1, conquista = 1, dominacao = 1, economica = 1, tecnologica = 1})[motivo], 'motivo ' .. tostring(motivo))
    local acoes = {}
    for _, x in ipairs(S.est.log) do acoes[x.acao] = (acoes[x.acao] or 0) + 1 end
    -- o log guarda só os mais recentes: obras e pesquisas são conferidas pelas contagens abaixo (v0.17: a partida
    -- vai mais longe e as obras já acabaram quando ela termina)
    assert(acoes.objetivo, 'a IA registrou objetivo')
    local resumo = {}
    for _, id in ipairs(sala.reinos_livres(S)) do
        local m = S.est.modelos[id]
        modelo_valido(m, id)
        local e = S.est.tec[id]
        local ne = tecnologias.contar_estruturas(m.estruturas)
        assert(tecnologias.quantas(e) >= 3 or partida.derrotado(S, id), id .. ': pesquisou (' .. tecnologias.quantas(e) .. ')')
        assert(ne >= 2 or partida.derrotado(S, id), id .. ': construiu (' .. ne .. ')')
        local st = S.est.estat[id] or {}
        resumo[#resumo + 1] = ('%s %d tec %d estr %d ocup %d/%d bat'):format(id, tecnologias.quantas(e), ne,
            st.ocupadas or 0, st.batalhas_v or 0, st.batalhas_d or 0)
    end
    local batalhas, ultimatos = 0, 0
    for _, st in pairs(S.est.estat) do batalhas = batalhas + (st.batalhas_v or 0) + (st.batalhas_d or 0) end
    for _, x in ipairs(S.est.log) do if x.acao == 'propor.ultimato' then ultimatos = ultimatos + 1 end end
    assert(batalhas > 0 or ultimatos > 0, 'IA agressiva faz guerra (ultimatos ou batalhas)')
    resumo[#resumo + 1] = ('%d batalhas, %d ultimatos no log'):format(batalhas, ultimatos)
    for _, l in ipairs(S.est.placar) do
        for _, c in ipairs(regras.CATEGORIAS) do
            local v = l.categorias[c]
            assert(type(v) == 'number' and v == v and v >= 0 and v <= 100, l.reino .. ': categoria ' .. c)
        end
    end
    print(('    10 anos: fim no dia %d (%s); %s'):format(S.est.dia, motivo, table.concat(resumo, '; ')))
end)

teste('catálogos: mesmas chaves e parâmetros', function()
    local pt, en = idioma.catalogo('pt'), idioma.catalogo('en')
    local n = 0
    for k, v in pairs(pt) do
        n = n + 1
        assert(en[k] ~= nil, 'falta em en: ' .. k)
        local a, b = idioma.parametros(v), idioma.parametros(en[k])
        for p in pairs(a) do assert(b[p], k .. ': en sem {' .. p .. '}') end
        for p in pairs(b) do assert(a[p], k .. ': pt sem {' .. p .. '}') end
        if type(v) == 'table' then assert(v.um and v.varios and type(en[k]) == 'table', 'plural incompleto: ' .. k) end
    end
    for k in pairs(en) do assert(pt[k] ~= nil, 'falta em pt: ' .. k) end
    assert(n > 400, 'catálogo pequeno demais')
end)
teste('catálogos: chaves geradas pelo código existem', function()
    local pt = idioma.catalogo('pt')
    local function existe(k) assert(pt[k] ~= nil, 'chave ausente: ' .. k) end
    for _, id in ipairs(reinos.ORDEM) do
        existe('reino.' .. id)
        for _, campo in ipairs({'titulo', 'povo', 'descricao'}) do existe('reino.' .. id .. '.' .. campo) end
    end
    for _, r in ipairs(mapa.REGIOES) do existe('regiao.' .. r.id) end
    for t in pairs(mapa.CUSTO_TERRENO) do existe('terreno.' .. t) end
    for _, k in ipairs(censo.RECURSOS) do existe('recurso.' .. k) end
    for _, m in ipairs({'lobby', 'aguardando_jogadores', 'aguardando_embarque', 'adiantado', 'desconectado'}) do
        existe('sinc.' .. m)
    end
    for _, m in ipairs({'destino_invalido', 'guerra', 'sem_rota', 'proposta_recusada', 'proposta_expirada',
                        'proposta_alheia', 'carga_insuficiente', 'proposta_cancelada', 'fora_da_partida'}) do
        existe('devolucao.' .. m)
    end
    local diplo = reqscript('internal/terra-media/diplomacia')
    for tipo in pairs(diplo.TIPOS_PROPOSTA) do existe('proposta.' .. tipo) end
    for _, t in ipairs({'alianca', 'passagem'}) do existe('tratado.' .. t) end
    -- v0.7
    local regras = reqscript('internal/terra-media/regras')
    local simulacao = reqscript('internal/terra-media/simulacao')
    for _, m in ipairs(regras.MODOS) do existe('regras.modo.' .. m) end
    for _, d in ipairs(regras.DIFICULDADES) do existe('regras.dificuldade.' .. d) end
    for _, a in ipairs(regras.AGRESSIVIDADES) do existe('regras.agressividade.' .. a) end
    for _, c in ipairs(regras.CATEGORIAS) do existe('placar.cat.' .. c) end
    for cat in pairs(simulacao.CATALOGO) do existe('mercadoria.' .. cat) end
    for _, o in ipairs({'migrantes', 'morte'}) do existe('ia.motivo.' .. o) end
    for _, v in ipairs({'propor', 'aceitou', 'recusou', 'cancelou', 'falhou', 'erro', 'acordo.parcela', 'acordo.falhou',
                        'economia.migrantes', 'economia.morte'}) do existe('ia.acao.' .. v) end
    for tp in pairs(reqscript('internal/terra-media/diplomacia').TIPOS_PROPOSTA) do existe('ia.tipo.' .. tp) end
    for _, linha in ipairs(regras.descricao(regras.padrao('lan'))) do existe(linha.k) end
    -- v0.10
    local racas = reqscript('internal/terra-media/racas')
    local eventos = reqscript('internal/terra-media/eventos')
    for _, e in ipairs(regras.EVENTOS) do existe('regras.eventos.' .. e) end
    for _, k in ipairs(racas.NECESSIDADES) do existe('povo.nec.' .. k) end
    for _, p in pairs(racas.POVOS) do
        for _, id in ipairs(p.regras) do existe('raca.regra.' .. id .. '.nome') existe('raca.regra.' .. id .. '.texto') end
    end
    for _, tp in ipairs(eventos.TIPOS) do existe('evento_nome.' .. tp) end
    for c in pairs(eventos.CRIATURAS) do existe('criatura.' .. c) end
    for _, h in ipairs(eventos.HISTORICOS) do existe('historico.' .. h.id .. '.nome') existe('historico.' .. h.id .. '.texto') end
    local s = function() return 0.5 end
    for _, id in ipairs(reinos.ORDEM) do
        for _, tp in ipairs(eventos.TIPOS) do
            local ev = eventos.gerar(tp, {reino = id, conquistadas = {'x'}, terreno_capital = 'montanha'}, s)
            existe(eventos.chave_msg(ev))
        end
    end
    for v in pairs(eventos.DESASTRES) do existe('acontecimento.desastre.' .. v) end
    existe('acontecimento.revolta.capital')
    -- v0.11
    for _, t in ipairs(tecnologias.TECNOLOGIAS) do existe('tec.' .. t.id .. '.nome') existe('tec.' .. t.id .. '.texto') end
    for _, r in ipairs(tecnologias.RAMOS) do existe('tec.ramo.' .. r) existe('tec.ramo_curto.' .. r) end
    for _, g in ipairs({'comum', 'povo'}) do existe('tec.grupo.' .. g) end
    local efeitos = {}
    for _, t in ipairs(tecnologias.TECNOLOGIAS) do for k in pairs(t.efeitos or {}) do efeitos[k] = true end end
    for _, e in ipairs(tecnologias.ESTRUTURAS) do
        existe('estrutura.' .. e.id) existe('estrutura.' .. e.id .. '.df')
        for k in pairs(e.efeitos or {}) do efeitos[k] = true end
    end
    for _, ef in pairs(tecnologias.EFEITO_ESPECIALIZACAO) do for k in pairs(ef) do efeitos[k] = true end end
    for k in pairs(efeitos) do existe('tec.efeito.' .. k) end
    for _, f in ipairs(pontuacao.FEITOS) do existe('feito.' .. f.id .. '.nome') end
    for _, p in ipairs(regras.PERFIS) do existe('regras.perfil.' .. p) end
    existe('regras.perfil.personalizado')
    for _, c in ipairs(regras.CONDICOES) do
        existe('regras.cond.' .. c) existe('placar.cond_explica.' .. c) existe('placar.motivo.' .. c)
    end
    for _, o in ipairs(guerra.OBJETIVOS) do existe('guerra.objetivo.' .. o) existe('exercito.explica.' .. o) end
    existe('exercito.fase.guarnicao')
    for _, o in ipairs(ia.OBJETIVOS) do existe('ia.objetivo.' .. o) end
    for _, s in ipairs({'acuado', 'lider', 'normal'}) do existe('ia.situacao.' .. s) end
    for _, p in pairs(ia.PERSONALIDADES) do existe('ia.pers.' .. p.tipo) end
    existe('ia.pers.neutra')
    for _, a in ipairs({'construir', 'ameaca', 'objetivo', 'tecnologia', 'estrutura', 'pesquisar', 'ocupar',
                        'especializar', 'recuar_exercito', 'formar_exercito', 'eliminado', 'declarar_guerra',
                        'romper_tratado', 'cancelar_acordo', 'enviar_caravana', 'sem_parceiro'}) do
        existe('ia.acao.' .. a)
    end
    local tela_placar = reqscript('terra-media/placar')
    for _, a in ipairs(tela_placar.ABAS) do existe('placar.aba.' .. a.id) end
    for _, c in ipairs(tela_placar.ESTATISTICAS) do existe('placar.est.' .. c) end
    for _, m in ipairs({'pesquisa_recusada', 'ocupacao_recusada'}) do existe('devolucao.' .. m) end
end)
teste('idioma: parâmetros, plural, chaves aninhadas e troca', function()
    local antes = idioma.atual()
    idioma.definir('pt', true)
    igual(idioma.L('geral.dias', {n = 1}), '1 dia')
    igual(idioma.L('geral.dias', {n = 3}), '3 dias')
    igual(idioma.L('geral.dias', {n = '1'}), '1 dia', 'número já formatado')
    igual(idioma.L('noticia.guerra', {a = '@reino.mordor', b = '@reino.gondor'}), 'Mordor declarou guerra a Gondor!')
    local m = idioma.M('aviso.ia_responde', {reino = '@reino.erebor', motivo = idioma.M('ia.reputacao_insuficiente')})
    igual(idioma.ler(m), 'Erebor: Reputação insuficiente.')
    igual(idioma.ler('texto antigo'), 'texto antigo', 'notícia de save antigo')
    igual(idioma.L('chave.que.nao.existe'), 'chave.que.nao.existe')
    igual(reinos.obter('erebor').povo, 'Anões')
    igual(mapa.regiao('condado').nome, 'Condado')
    idioma.definir('en', true)
    igual(idioma.ler(m), 'Erebor: Reputation too low.')
    igual(reinos.obter('erebor').povo, 'Dwarves')
    igual(mapa.regiao('condado').nome, 'The Shire')
    igual(mapa.NOMES_TERRENO.montanha, 'Mountains')
    igual(idioma.proximo(), 'pt')
    assert(not idioma.definir('xx', true), 'idioma inválido é recusado')
    idioma.definir(antes, true)
end)
teste('sala: avisos e erros viajam como mensagens', function()
    local S = sala.nova({mundo_id = 'M1', versao_mod = 'v', segredo_host = 's', reinos_validos = reinos.ORDEM,
                         gerar_token = function() return 'tk' end})
    local saidas = sala.processar(S, 1, msg('ola', {nome = 'Ana', versao_mod = 'v', mundo_id = 'M1'}), 0)
    local av = tem(saidas, 'aviso')
    igual(av.dados.msg.k, 'aviso.entrou'); igual(av.dados.msg.p.nome, 'Ana')
    local e = tem(sala.processar(S, 2, msg('ola', {nome = 'B', versao_mod = 'x'}), 0), 'erro', 'versao_mod')
    igual(e.dados.mensagem.k, 'erro.versao_mod')
    -- a mensagem sobrevive à ida e volta pelo protocolo (JSON)
    local volta = P.decodificar(P.codificar('aviso', av.dados))
    igual(idioma.ler(volta.dados.msg):find('Ana', 1, true) ~= nil, true)
end)


-- início direto (v0.8) -------------------------------------------------------------------
local condutor = reqscript('internal/terra-media/condutor')

-- roda o condutor numa sequência de telas e devolve as ações (primeira ação de cada passo)
local function conduzir(c, telas)
    local res = {}
    for _, tela in ipairs(telas) do
        tela.dimx, tela.dimy = tela.dimx or 256, tela.dimy or 67
        local a = condutor.decidir(c, tela)
        res[#res + 1] = a
    end
    return res
end

teste('condutor: offline gera o mundo e embarca', function()
    local c = condutor.novo{modo = 'jogar', civ = 'TM_GONDOR', necessarias = {'TM_EREBOR', 'TM_GONDOR'}}
    local menu = {'Continue', 'Start', 'NewWorld', 'TestingArena'}
    local a = conduzir(c, {
        {tipo = 'titulo', modo = 0, menu = menu, mundos = {}},
        {tipo = 'novo_mundo', aviso = true},
        {tipo = 'novo_mundo', mod_ativo = false, mod_disponivel = true},
        {tipo = 'novo_mundo', mod_ativo = true, detalhado = false},
        {tipo = 'novo_mundo', mod_ativo = true, detalhado = true},
        {tipo = 'novo_mundo', mod_ativo = true, detalhado = true, carregando = true},
        {tipo = 'novo_mundo', mod_ativo = true, estado_geracao = 6, dim_gerando = 65},
        {tipo = 'novo_mundo', mod_ativo = true, rejeicao = true, estado_geracao = 1},
        {tipo = 'novo_mundo', pronto = true, pasta = 'region9', civs = {TM_GONDOR = 5}},
    })
    igual(a[1].acoes[1].tipo, 'clicar'); igual(a[1].acoes[1].y, 34 + 3 * 2, 'linha "Criar novo mundo"')
    igual(a[2].acoes[1].tipo, 'fechar_aviso')
    igual(a[3].acoes[1].tipo, 'ativar_mod')
    igual(a[4].chave, 'novo:detalhado')
    igual(a[5].acoes[1].tipo, 'parametros', 'mínimos de terreno antes de criar')
    igual(a[5].acoes[1].parametros.dim, 65); igual(a[5].acoes[2].x, 256 - 64)
    igual(a[6].chave, 'esperar')
    igual(a[7].acoes[1].tipo, 'restaurar_preset', 'devolve o preset do jogador')
    igual(a[8].chave, 'novo:rejeicao')
    -- faltou TM_EREBOR: o mundo é guardado, apagado no título e outro é gerado
    igual(a[9].chave, 'novo:descartar:1'); igual(c.faltando[1], 'TM_EREBOR')
    local b = conduzir(c, {
        {tipo = 'titulo', modo = 0, menu = menu},
        {tipo = 'titulo', modo = 0, menu = menu},
        -- o estado do gerador ainda diz "pronto" (sobra do mundo descartado): não pode ser aceito
        {tipo = 'novo_mundo', mod_ativo = true, detalhado = true, pronto = true, estado_geracao = 10,
         pasta = 'region9', civs = {TM_GONDOR = 5}},
        {tipo = 'novo_mundo', mod_ativo = true, detalhado = true, pronto = true, estado_geracao = 10,
         pasta = 'region9', civs = {TM_GONDOR = 5}},
        {tipo = 'novo_mundo', mod_ativo = true, estado_geracao = 3, dim_gerando = 65},
        {tipo = 'novo_mundo', pronto = true, estado_geracao = 10, pasta = 'region9',
         civs = {TM_GONDOR = 5, TM_EREBOR = 6}},
    })
    igual(b[1].acoes[1].tipo, 'apagar_mundo'); igual(b[1].acoes[1].pasta, 'region9')
    igual(b[2].chave, 'titulo:novo', 'gera de novo')
    igual(b[3].acoes[1].tipo, 'parametros', 'ignora o "pronto" que sobrou')
    igual(b[4].chave, 'esperar', 'clicou em Criar: espera o gerador começar')
    igual(b[5].acoes[1].tipo, 'restaurar_preset')
    igual(b[6].chave, 'novo:jogar', 'mesmo nome de pasta (a antiga foi apagada)')
    igual(c.gerado, 'region9'); igual(#c.faltando, 0)
end)

teste('condutor: depois de MAX_MUNDOS segue com o que tem', function()
    local c = condutor.novo{modo = 'jogar', civ = 'TM_EREBOR', necessarias = {'TM_EREBOR'}}
    c.mundos = condutor.MAX_MUNDOS - 1
    c.criou, c.viu_gerar = true, true
    local a = conduzir(c, {{tipo = 'novo_mundo', pronto = true, pasta = 'r', civs = {}}})
    igual(a[1].chave, 'novo:jogar'); igual(#c.faltando, 1)
end)

teste('condutor: civilização, local, avisos e embarque', function()
    local c = condutor.novo{modo = 'jogar', pasta = 'region9', civ = 'TM_MORDOR', quadrado = {x = 10, y = 20}}
    local civs = {{id = 28, codigo = 'TM_GONDOR'}, {id = 34, codigo = 'TM_MORDOR'}}
    local L0 = {tipo = 'local', civs = civs, civ_atual = 28}
    local a = conduzir(c, {
        {tipo = 'titulo', modo = 0, menu = {'Continue', 'Start', 'NewWorld'}},
        {tipo = 'titulo', modo = 1, mundos = {'region3', 'region9'}},
        {tipo = 'carregando'},
        {tipo = 'tipo_jogo', tipos = {'DWARF_MAIN', 'ADVENTURE_MAIN'}},
        L0,
        {tipo = 'local', civs = civs, civ_atual = 28, escolhendo_civ = true},
        {tipo = 'local', civs = civs, civ_atual = 34, escolhendo_civ = true},
        {tipo = 'local', civs = civs, civ_atual = 34},
        {tipo = 'local', civs = civs, civ_atual = 34, escolhendo_embarque = true},
        {tipo = 'local', civs = civs, civ_atual = 34, escolhendo_embarque = true},
        {tipo = 'preparacao'},
        {tipo = 'fortaleza', civ = 'TM_MORDOR', pasta = 'region9'},
    })
    igual(a[1].chave, 'titulo:iniciar'); igual(a[2].acoes[1].y, 34 + 3, '2ª linha da lista de mundos')
    igual(a[3].chave, 'esperar'); igual(a[4].chave, 'tipo:fortaleza')
    igual(a[5].chave, 'local:abrir_civ'); igual(a[6].acoes[1].y, 4 + 3, 'linha de Mordor')
    igual(a[7].chave, 'local:fechar_civ')
    igual(a[8].acoes[1].tipo, 'ir_quadrado'); igual(a[8].acoes[1].x, 10)
    igual(a[9].acoes[1].tipo, 'retangulo')
    igual(a[9].acoes[1].r.x1, 10 * 16 + 6); igual(a[9].acoes[1].r.y2, 20 * 16 + 6 + 3)
    igual(a[10].acoes[1].x, 7, 'procura o Confirmar'); igual(a[10].acoes[1].y, condutor.CONFIRMAR_Y[1])
    igual(a[11].chave, 'preparacao:jogar')
    igual(a[12].acoes[1].tipo, 'fim')
end)

teste('condutor: lista de mundos recarrega; local recusado tenta outro', function()
    local c = condutor.novo{modo = 'jogar', pasta = 'baixado', civ = 'TM_EREBOR', quadrado = {x = 3, y = 3}}
    local a = conduzir(c, {
        {tipo = 'titulo', modo = 1, mundos = {'region3'}},
        {tipo = 'titulo', modo = 0, menu = {'Continue', 'Start', 'NewWorld'}},
        {tipo = 'novo_mundo', pronto = true, estado_geracao = 10, pasta = 'velho'},
        -- o DF perdeu o clique (tela recém-aberta): continua tentando, sem ligar para o "pronto" antigo
        {tipo = 'novo_mundo', pronto = true, estado_geracao = 10, pasta = 'velho'},
        {tipo = 'titulo', modo = 0, menu = {'Continue', 'Start', 'NewWorld'}},
        {tipo = 'titulo', modo = 1, mundos = {'baixado', 'region3'}},
    })
    igual(a[1].acoes[1].tipo, 'menu_principal'); igual(a[2].chave, 'titulo:novo', 'passa por Criar novo mundo')
    igual(a[3].chave, 'novo:voltar'); igual(a[4].chave, 'novo:voltar', 'repete o clique')
    igual(a[5].chave, 'titulo:iniciar'); igual(a[6].chave, 'titulo:mundo'); igual(c.recarregou, true)
    -- sem Confirmar em nenhuma linha: próximo retângulo dentro do quadrado
    local civs = {{id = 1, codigo = 'TM_EREBOR'}}
    local emb = {tipo = 'local', civs = civs, civ_atual = 1, escolhendo_embarque = true}
    conduzir(c, {emb})                                   -- retângulo 1
    for _ = condutor.CONFIRMAR_Y[1], condutor.CONFIRMAR_Y[2] do conduzir(c, {emb}) end
    local b = conduzir(c, {emb})[1]
    igual(b.chave, 'local:retangulo:2'); igual(b.acoes[1].r.x1, 3 * 16 + condutor.DESLOCAMENTOS[2][1])
end)

teste('condutor: desiste quando a tela não responde', function()
    local c = condutor.novo{modo = 'jogar', pasta = 'p', civ = 'TM_EREBOR'}
    local a
    for _ = 1, condutor.LIMITE + 1 do a = conduzir(c, {{tipo = 'preparacao'}})[1] end
    igual(a.acoes[1].tipo, 'erro'); igual(a.acoes[1].motivo, 'inicio.erro.travou')
end)

teste('embarque: escolha conjunta separa os reinos', function()
    local embarque = reqscript('internal/terra-media/embarque')
    local cel = {}
    for x = 0, 29 do for y = 0, 29 do
        cel[#cel + 1] = {x = x, y = y, elevacao = 40, chuva = 50, vegetacao = 40, temperatura = 60, maldade = 10,
                         vulcanismo = 5, selvageria = 20, tipo = 'Grassland'}
    end end
    local function em(x, y) return cel[x * 30 + y + 1] end
    -- tudo o que os reinos gostam está amontoado no mesmo canto
    for x = 20, 23 do for y = 8, 11 do em(x, y).tipo = 'Mountains' end end
    for x = 18, 25 do em(x, 13).tipo, em(x, 13).vegetacao = 'Forest', 95 end
    for x = 24, 26 do for y = 14, 16 do em(x, y).maldade, em(x, y).vulcanismo = 95, 70 end end
    local s = embarque.sugerir({largura = 30, altura = 30, celulas = cel}, reinos.ORDEM)
    for _, a in ipairs(reinos.ORDEM) do
        assert(s[a], 'sem local para ' .. a)
        local m = s[a].x .. ',' .. s[a].y
        assert(em(s[a].x, s[a].y).tipo ~= 'Mountains', a .. ' em montanha pura')
        for _, b in ipairs(reinos.ORDEM) do
            if a < b then
                local dx, dy = (s[a].x - s[b].x) / 29 * 100, (s[a].y - s[b].y) / 29 * 100
                assert(dx * dx + dy * dy >= embarque.SEPARACAO_MINIMA ^ 2, a .. ' perto demais de ' .. b .. ' ' .. m)
            end
        end
    end
    -- determinístico: mesma entrada, mesmo resultado (todos os jogadores calculam igual)
    local s2 = embarque.sugerir({largura = 30, altura = 30, celulas = cel}, reinos.ORDEM)
    for _, id in ipairs(reinos.ORDEM) do igual(s2[id].x .. ',' .. s2[id].y, s[id].x .. ',' .. s[id].y, id) end
end)

teste('embarque: mapa estratégico <-> quadrados do DF (MUN-06)', function()
    local embarque = reqscript('internal/terra-media/embarque')
    for _, r in ipairs(mapa.REGIOES) do
        local x, y = embarque.quadrado_da_regiao(r.id, 65, 65)
        assert(x >= 0 and x < 65 and y >= 0 and y < 65, r.id)
    end
    local x, y = embarque.quadrado_da_regiao(mapa.capital('erebor'), 65, 65)
    igual(embarque.regiao_do_quadrado(x, y, 65, 65), mapa.capital('erebor'), 'ida e volta')
end)

teste('reinos: ficha, entidade e expedição (RAC-01)', function()
    local idioma = reqscript('internal/terra-media/idioma')
    for _, id in ipairs(reinos.ORDEM) do
        local r = reinos.obter(id)
        assert(r.entidade and r.bioma and #r.tecnologias > 0 and #r.unidades > 0 and #r.estruturas > 0, id)
        igual(reinos.por_entidade(r.entidade), id)
        assert(#r.vantagens > 0 and #r.desvantagens > 0, id .. ' sem vantagens/desvantagens')
        assert(idioma.bruto('bioma.' .. r.bioma, idioma.PADRAO), 'bioma ' .. r.bioma)
        for _, it in ipairs(reinos.itens_expedicao(id)) do assert(it.tipo and it.material, id) end
    end
    -- essenciais: elfos sem bebida/sementes/picareta recebem; orcs não recebem bebida nem sementes
    local f = reinos.itens_faltando('lothlorien', {DRINK = 0, SEEDS = 0, PICK = 0})
    local n = {}
    for _, it in ipairs(f) do n[it.chave] = (n[it.chave] or 0) + 1 end
    igual(n['essencial:DRINK'], 6); igual(n['essencial:SEEDS'], 2); igual(n['essencial:PICK'], 2)
    igual(#reinos.itens_faltando('erebor', {DRINK = 60, SEEDS = 30, PICK = 2}), 0, 'nada falta')
    local m = reinos.itens_faltando('mordor', {DRINK = 0, SEEDS = 0, PICK = 0})
    igual(#m, 2, 'Mordor só recebe picaretas')
end)

teste('entidades RAW dos reinos (P-03)', function()
    local base = dfhack.filesystem.getBaseDir() .. 'mods/terra_media/objects/entity_terra_media.txt'
    local f = io.open(base, 'r')
    assert(f, 'arquivo de entidades não instalado: ' .. base)
    local txt = f:read('*a')
    f:close()
    local raca = {TM_EREBOR = 'DWARF', TM_GONDOR = 'HUMAN', TM_LOTHLORIEN = 'ELF', TM_MORDOR = 'GOBLIN'}
    for _, id in ipairs(reinos.ORDEM) do
        local ent = reinos.obter(id).entidade
        local bloco = txt:match('%[ENTITY:' .. ent .. '%](.-)%[ENTITY:') or txt:match('%[ENTITY:' .. ent .. '%](.*)$')
        assert(bloco, 'entidade ausente: ' .. ent)
        assert(bloco:find('[SITE_CONTROLLABLE]', 1, true), ent .. ' não é jogável')
        assert(bloco:find('[CREATURE:' .. raca[ent] .. ']', 1, true), ent .. ' raça')
        assert(bloco:find('[DIGGER:', 1, true), ent .. ' sem picareta')
        assert(bloco:find('[POSITION:EXPEDITION_LEADER]', 1, true), ent .. ' sem líder da expedição')
        assert(not bloco:find('[SIEGER]', 1, true) and not bloco:find('[BABYSNATCHER]', 1, true),
               ent .. ' com agressão nativa (a guerra é do mod)')
        assert(bloco:find('[MAX_STARTING_CIV_NUMBER:1]', 1, true), ent .. ' deve ser uma civilização só')
    end
end)

-------------------------------------------------------------------------------
-- v0.13: conteúdo e estruturas do mapa
-------------------------------------------------------------------------------
local itens_mod = reqscript('internal/terra-media/itens')
local estruturas_mod = reqscript('internal/terra-media/estruturas')
local partida_mod = reqscript('internal/terra-media/partida')

teste('itens: força do kit pelo material e equipamentos do povo (ITE-01, ITE-02, ITE-06)', function()
    igual(itens_mod.fator_kit({}), 1, 'sem kit')
    igual(itens_mod.fator_kit({{tipo = 'WEAPON', sub = 'ITEM_WEAPON_SPEAR', mat = 'INORGANIC:IRON', modo = 'arma'}}), 1)
    local mit = itens_mod.fator_kit({{tipo = 'WEAPON', sub = 'ITEM_WEAPON_SWORD_SHORT', mat = 'INORGANIC:MITHRIL', modo = 'arma'}})
    local cob = itens_mod.fator_kit({{tipo = 'WEAPON', sub = 'ITEM_WEAPON_SWORD_SHORT', mat = 'INORGANIC:COPPER', modo = 'arma'}})
    assert(mit > 1.25 and cob < 1, 'mithril bem acima, cobre abaixo')
    local elf = itens_mod.fator_kit({{tipo = 'WEAPON', sub = 'ITEM_WEAPON_TM_ESPADA_ELFICA', mat = 'INORGANIC:IRON', modo = 'arma'}})
    igual(elf, 1.1, 'espada élfica: +10%')
    igual(itens_mod.fator_kit({{modo = 'municao', mat = 'INORGANIC:MITHRIL'}}), 1, 'munição não conta')
    for _, r in ipairs(REINOS_IDS) do
        assert(#itens_mod.equipamentos_de(r) >= 1, r .. ': tem equipamento próprio')
        assert(#itens_mod.receitas_de(r) >= 5, r .. ': receitas')
    end
    -- toda reação do mod com tecnologia está na RECEITA_TEC da árvore
    for tec, reacoes in pairs(itens_mod.reacoes_por_tecnologia()) do
        assert(tecnologias.obter(tec), 'tecnologia ' .. tec)
        for _, rc in ipairs(reacoes) do
            igual(tecnologias.RECEITA_TEC[rc], tec, rc)
            assert(tecnologias.receitas_bloqueadas({})[rc], rc .. ' bloqueada sem a tecnologia')
            igual(tecnologias.receitas_bloqueadas({[tec] = 1})[rc], nil, rc .. ' liberada')
        end
    end
    -- nomes dos itens do mod (LOC-09)
    igual(itens_mod.nome_item({tipo = 'WEAPON', subtipo = 'ITEM_WEAPON_TM_MACHADO_ANAO', material = 'INORGANIC:MITHRIL'}).k,
          'item.nome_equip_mat')
    igual(itens_mod.nome_item({tipo = 'BAR', material = 'INORGANIC:TM_FERRO_NEGRO'}).k, 'item.forma.barra')
    igual(itens_mod.nome_item({tipo = 'BAR', material = 'INORGANIC:IRON'}), nil, 'vanilla: nome do DF')
    igual(itens_mod.nome_item({tipo = 'FOOD', subtipo = 'ITEM_FOOD_TM_LEMBAS'}).k, 'item.comida.lembas')
end)

teste('itens: renda regional e artefatos (ITE-03, ITE-07)', function()
    local r = itens_mod.renda_regional({moria = true}, {})
    igual(r.mithril, nil, 'sem mineração profunda não há mithril'); assert(r.ferro > 0)
    assert(itens_mod.renda_regional({'moria', 'erebor'}, {tuneis = 1}).mithril > 0.035, 'com túneis vem mithril')
    local reg = itens_mod.novo_registro()
    igual(reg.um_anel.onde, 'campos_de_lis')
    assert(itens_mod.conceder(reg, 'um_anel', 'gondor', 0, {}))
    igual(itens_mod.conceder(reg, 'um_anel', 'gondor', 0, {}), false, 'já é dele')
    local b = itens_mod.bonus(reg, 'gondor', 28 * 5)
    assert(math.abs(b.forca - 0.10) < 1e-9); igual(b.felicidade, -5, 'corrupção: 5 meses')
    igual(itens_mod.bonus(reg, 'gondor', 28 * 100).felicidade, -15, 'corrupção tem teto')
    -- Andúril: fragmentos até a metalurgia avançada
    itens_mod.conceder(reg, 'anduril', 'gondor', 0, {})
    igual(reg.anduril.fragmentos, true)
    igual(itens_mod.bonus(itens_mod.novo_registro(), 'gondor', 0).forca, nil)
    igual(itens_mod.pontos(reg, 'gondor'), 3 + 1)
    igual(#itens_mod.reforjar(reg, 'gondor', {metalurgia_avancada = 1}), 1)
    igual(reg.anduril.fragmentos, nil); igual(itens_mod.pontos(reg, 'gondor'), 6)
    igual(itens_mod.mais_valioso(reg, 'gondor'), 'um_anel')
    itens_mod.conceder(reg, 'glamdring', 'rohan_x', 0, {})
    igual(itens_mod.bonus_contra(reg, 'rohan_x', 'mordor'), 0.10); igual(itens_mod.bonus_contra(reg, 'rohan_x', 'erebor'), 0)
    igual(itens_mod.artefato_da_tecnologia('cancoes_de_lorien', 'lothlorien').id, 'frasco_galadriel')
    igual(itens_mod.artefato_da_tecnologia('cancoes_de_lorien', 'gondor'), nil)
    local it = itens_mod.item_df('palantir')
    igual(it.qualidade, 5); igual(it.artefato, 'palantir')
    for _, a in ipairs(itens_mod.ARTEFATOS) do
        if a.origem.estrutura and a.origem.estrutura ~= 'tesouro_oculto' then
            local h
            for _, x in ipairs(estruturas_mod.HISTORICAS) do if x.id == a.origem.estrutura then h = x end end
            assert(h and h.artefato == a.id, a.id .. ': guardado na estrutura histórica')
        end
    end
end)

teste('estruturas: geração determinística, exploração, domínio e reconstrução (MUN-07, MUN-08)', function()
    local cap = {[mapa.capital('gondor')] = true}
    local A, B = estruturas_mod.gerar(42, cap), estruturas_mod.gerar(42, cap)
    local na, nb, ids = 0, 0, {}
    for id, e in pairs(A) do
        na = na + 1
        igual(B[id].tipo, e.tipo, id); igual(B[id].regiao, e.regiao, id)
        assert(not cap[e.regiao], 'nada na capital')
        assert(not ids[e.regiao], 'uma estrutura por região: ' .. e.regiao) ids[e.regiao] = true
        assert(mapa.regiao(e.regiao), 'região válida')
    end
    for _ in pairs(B) do nb = nb + 1 end
    igual(na, nb); igual(na, #estruturas_mod.HISTORICAS + 1 + estruturas_mod.N_PROCEDURAIS)
    assert(A.tesouro_oculto and A.tesouro_oculto.oculto, 'tesouro escondido')
    igual(A.fragmentos_narsil.estado, 'intacta', 'os fragmentos esperam quem os busque')
    local dif = false
    for id, e in pairs(estruturas_mod.gerar(43, cap)) do if A[id] and A[id].regiao ~= e.regiao then dif = true end end
    assert(dif, 'outra semente, outro mapa')
    -- explorar
    local e = A.amon_sul
    local ctx = {territorios = {bri = 'erebor'}}
    igual(select(2, estruturas_mod.pode_explorar(e, 'gondor', ctx)).k, 'estrutura.motivo.territorio_alheio')
    ctx.em_guerra = function() return true end
    assert(estruturas_mod.pode_explorar(e, 'gondor', ctx))
    ctx.expedicoes = {amon_sul = true}
    igual(select(2, estruturas_mod.pode_explorar(e, 'gondor', ctx)).k, 'estrutura.motivo.expedicao_a_caminho')
    igual(estruturas_mod.defesa(e).n, 5)
    local s = 1
    local rnd = function() s = (s * 1103515245 + 12345) % 2147483648 return s / 2147483648 end
    estruturas_mod.guardioes_perdidos(e, 2)
    igual(e.guardioes, 3); igual(e.estado, 'intacta')
    local res = estruturas_mod.explorada(e, 'gondor', rnd)
    igual(res.artefato, 'palantir'); assert(res.conquistou); igual(e.estado, 'dominada'); igual(e.dono, 'gondor')
    igual(select(2, estruturas_mod.pode_explorar(e, 'gondor', {})).k, 'estrutura.motivo.nada_a_explorar')
    -- a estrutura segue o dono da região
    local T = {bri = 'gondor'}
    igual(#estruturas_mod.sincronizar(A, T), 0)
    assert(math.abs(estruturas_mod.defesa_regiao(A, 'bri', 'gondor') - 0.10) < 1e-9, 'torre defende a região')
    igual(estruturas_mod.contar(A, 'gondor'), 1)
    -- reconstruir
    igual(select(2, estruturas_mod.pode_reconstruir(e, 'gondor', {})).k, 'estrutura.motivo.nao_e_sua')
    assert(estruturas_mod.pode_reconstruir(e, 'gondor', T))
    estruturas_mod.iniciar_obra(e, 10)
    igual(select(2, estruturas_mod.pode_reconstruir(e, 'gondor', T)).k, 'estrutura.motivo.obra_em_andamento')
    igual(#estruturas_mod.obras_do_dia(A, 11), 0)
    igual(#estruturas_mod.obras_do_dia(A, 10 + estruturas_mod.TIPO.torre.reconstruir.dias), 1)
    igual(e.estado, 'reconstruida'); igual(estruturas_mod.contar(A, 'gondor'), 2)
    assert(math.abs(estruturas_mod.bonus(A, 'gondor', T).pesquisa - 0.05) < 1e-9, 'torre reconstruída ajuda a pesquisa')
    T.bri = 'mordor'
    local mud = estruturas_mod.sincronizar(A, T)
    igual(#mud, 1); igual(e.dono, 'mordor')
    -- acampamentos roubam renda dos vizinhos; estruturas sem dono podem ser reocupadas
    local acamp = {x = {id = 'x', tipo = 'acampamento', regiao = 'bri', estado = 'intacta', guardioes = 8, forca = 10, var = 2}}
    igual(estruturas_mod.saqueadores(acamp, 'bri'), 0.2)
    igual(estruturas_mod.saqueadores(acamp, 'mordor_x'), 0)
    local vazia = {y = {id = 'y', tipo = 'ruina', regiao = 'bri', estado = 'vazia', guardioes = 0, forca = 0, var = 2}}
    local av = estruturas_mod.eventos_do_mes(vazia, function() return 0 end)
    igual(#av, 1); igual(vazia.y.estado, 'intacta'); assert(vazia.y.guardioes > 0 and vazia.y.forca > 0)
    -- visão pública esconde o tesouro (até o Palantír)
    local pub = estruturas_mod.publico(A, false)
    for _, x in ipairs(pub) do
        if x.id == 'tesouro_oculto' then igual(x.artefato, nil); igual(x.oculto, true) end
    end
    igual(estruturas_mod.chave_nome(A.tesouro_oculto), 'estrutura_mapa.var.caverna.3', 'nome escondido')
    igual(estruturas_mod.chave_nome(A.amon_sul), 'estrutura_mapa.amon_sul')
    local n = estruturas_mod.normalizar({z = {tipo = 'nada', regiao = 'bri'}, w = {tipo = 'ruina', regiao = 'bri', estado = '?'}})
    igual(n.z, nil); igual(n.w.estado, 'intacta')
end)

teste('sala: expedição humana a Amon Sûl traz o Palantír (MUN-07, ITE-03)', function()
    local S, tick = partida_iniciada({reinos = {'gondor', 'mordor'}})
    sala.processar(S, 1, msg('censo', {populacao = {total = 20, soldados = 12}, recursos = {}, indices = {}}), 0)
    local L = partida_mod.garantir_estruturas(S)
    igual(L.amon_sul.estado, 'intacta')
    local snap = sala.snapshot(S).partida
    assert(#snap.estruturas_mapa > 10 and snap.artefatos.palantir, 'estruturas e artefatos no snapshot')
    -- estrutura inexistente: recusada
    local r = sala.processar(S, 1, msg('formar_exercito', {objetivo = 'expedicao', estrutura = 'nada',
        tropas = {{uid = 1, forca = 20}}, suprimentos = {alimentos = 10, bebida = 10}}), 0)
    assert(tem(r, 'erro'), 'estrutura desconhecida')
    for id, ev in pairs(S.diplo.eventos) do if ev.tipo == 'retorno' then S.diplo.eventos[id] = nil end end
    local t = {}
    for i = 1, 12 do t[i] = {uid = 200 + i, forca = 25} end
    r = sala.processar(S, 1, msg('formar_exercito', {objetivo = 'expedicao', estrutura = 'amon_sul', tropas = t,
        suprimentos = {alimentos = 600, bebida = 600}, recuo = 0.2}), 0)
    assert(tem(r, 'exercito_formado'), 'expedição formada')
    r = sala.processar(S, 1, msg('formar_exercito', {objetivo = 'expedicao', estrutura = 'amon_sul',
        tropas = {{uid = 300, forca = 20}}, suprimentos = {alimentos = 10, bebida = 10}}), 0)
    assert(tem(r, 'erro'), 'uma expedição por estrutura')
    local retorno, venceu
    for _ = 1, 200 do
        tick = tick + P.TICKS_POR_DIA
        for _, x in ipairs(sala.processar(S, 1, msg('relogio', {tick = tick}), 0)) do
            if x.tipo == 'eventos' then
                for _, ev in ipairs(x.dados.lista) do
                    if ev.tipo == 'retorno' and ev.exercito then retorno = ev end
                    sala.processar(S, 1, msg('evento_ok', {id = ev.id}), 0)
                end
            end
            if x.tipo == 'aviso' and x.dados.msg.k == 'guerra.noticia.expedicao_venceu' then venceu = true end
        end
        if retorno then break end
    end
    assert(venceu, 'venceu os guardiões'); assert(retorno, 'a expedição voltou')
    igual(S.est.artefatos.palantir.dono, 'gondor')
    igual(L.amon_sul.estado, 'dominada'); igual(L.amon_sul.dono, 'gondor'); igual(S.territorios.bri, 'gondor')
    local tem_art = false
    for _, it in ipairs(retorno.itens) do if it.artefato == 'palantir' then tem_art = true end end
    assert(tem_art, 'o Palantír chega à fortaleza com o saque')
    igual(S.est.estat.gondor.expedicoes, 1)
    -- com o Palantír, o tesouro escondido aparece para Gondor
    local pub = sala.snapshot(S).partida.estruturas_mapa
    local oculto
    for _, x in ipairs(pub) do if x.id == 'tesouro_oculto' then oculto = x end end
    if oculto then
        igual(oculto.artefato, nil, 'os outros não veem')
        igual(oculto.revelado_para, 'gondor'); igual(oculto.artefato_revelado, 'silmaril', 'o Palantír revela')
    end
    -- reconstruir Amon Sûl: sem pagamento, recusado; pagando, obra e torre reconstruída
    r = sala.processar(S, 1, msg('reconstruir', {estrutura = 'amon_sul', itens = {}}), 0)
    assert(tem(r, 'erro'), 'sem pagamento')
    r = sala.processar(S, 1, msg('reconstruir', {estrutura = 'amon_sul', itens = pagamento({pedra = 80})}), 0)
    assert(not tem(r, 'erro'), 'obra começou')
    assert(L.amon_sul.obra, 'em obra')
    tick = avancar_dias(S, tick, estruturas_mod.TIPO.torre.reconstruir.dias + 2)
    igual(L.amon_sul.estado, 'reconstruida')
end)

teste('partida: saque da capital leva o artefato; IA explora e reconstrói em 10 anos (MUN-07, ITE-03)', function()
    local S, tick = partida_iniciada({reinos = {'gondor', 'mordor', 'erebor', 'lothlorien'}})
    itens_mod.conceder(S.est.artefatos, 'silmaril', 'erebor', 0, {})
    itens_mod.conceder(S.est.artefatos, 'glamdring', 'erebor', 0, {})
    -- o reino que perde a capital perde o artefato mais valioso
    local melhor = itens_mod.mais_valioso(S.est.artefatos, 'erebor')
    igual(melhor, 'silmaril')
    partida_mod.transferir_artefato(S, melhor, 'erebor', 'mordor')
    igual(S.est.artefatos.silmaril.dono, 'mordor')
    -- o humano que ganha um artefato sem exército recebe o evento
    partida_mod.transferir_artefato(S, 'glamdring', 'erebor', 'gondor')
    local chegou
    for _, ev in pairs(S.diplo.eventos) do if ev.tipo == 'artefato' and ev.para == 'gondor' then chegou = ev end end
    assert(chegou and chegou.itens[1].artefato == 'glamdring', 'evento com a peça')
    -- 10 anos de IA: valores sempre válidos, algumas expedições
    local function valido(x) return type(x) == 'number' and x == x and x > -1e12 and x < 1e12 end
    tick = avancar_dias(S, tick, 28 * 12 * 10)
    local exps = 0
    for _, r in ipairs({'mordor', 'erebor', 'lothlorien'}) do
        exps = exps + ((S.est.estat[r] or {}).expedicoes or 0)
        local m = S.est.modelos[r]
        if m then for k, v in pairs(m.rec) do assert(valido(v), r .. ' rec.' .. k) end end
    end
    for id, e in pairs(S.est.estruturas) do
        assert(valido(e.guardioes) and e.guardioes >= 0, id .. ' guardiões')
        assert(valido(e.forca), id .. ' força')
    end
    assert(exps >= 1, 'a IA explorou alguma estrutura (' .. exps .. ')')
    local pub = sala.snapshot(S).partida
    assert(pub.artefatos and pub.estruturas_mapa, 'snapshot com tudo')
end)

teste('catálogo: chaves da v0.13', function()
    local function existe(k) assert(idioma.existe(k, 'pt') and idioma.existe(k, 'en'), 'chave ausente: ' .. k) end
    for _, a in ipairs(itens_mod.ARTEFATOS) do
        existe('artefato.' .. a.id .. '.nome') existe('artefato.' .. a.id .. '.historia') existe('artefato.' .. a.id .. '.obter')
        if a.especial then existe('artefato.' .. a.id .. '.especial') end
    end
    for _, m in pairs(itens_mod.MATERIAIS) do existe('item.material.' .. m.id) end
    for _, e in ipairs(itens_mod.EQUIPAMENTOS) do existe('item.equip.' .. e.id) end
    for _, c in ipairs(itens_mod.CATEGORIAS) do existe('item.categoria.' .. c) end
    for _, r in ipairs(itens_mod.RECEITAS) do existe('item.receita.' .. r.id) end
    for _, t in ipairs(estruturas_mod.TIPOS) do
        existe('estrutura_mapa.tipo.' .. t.id) existe('estrutura.uso.' .. t.id)
        for v = 1, #estruturas_mod.VARIACOES do existe('estrutura_mapa.var.' .. t.id .. '.' .. v) end
    end
    for _, h in ipairs(estruturas_mod.HISTORICAS) do existe('estrutura_mapa.' .. h.id) end
    existe('estrutura_mapa.tesouro_oculto')
    for _, s in ipairs(estruturas_mod.ESTADOS) do existe('estrutura.estado.' .. s) end
    for _, t in ipairs(tecnologias.TECNOLOGIAS) do existe('tec.' .. t.id .. '.nome') existe('tec.' .. t.id .. '.texto') end
    existe('ia.acao.reconstruir') existe('ia.acao.expedicao') existe('feito.explorador.nome')
end)

-- v0.14: dicionário complementar do dfint e layout das telas ---------------------
local dfint_mod = reqscript('internal/terra-media/dfint')

teste('dfint: lê e escreve o CSV (aspas, vírgulas, quebra de linha)', function()
    local dados = '"major","Principal"\r\n"""Yes.  I need ","""Sim.  Eu preciso "\r\n"a, b","x\ny"\r\n'
    local e = dfint_mod.ler_csv(dados)
    igual(#e, 3)
    igual(e[2][1], '"Yes.  I need '); igual(e[2][2], '"Sim.  Eu preciso ')
    igual(e[3][1], 'a, b'); igual(e[3][2], 'x\ny')
    igual(dfint_mod.escrever_csv(e), dados, 'ida e volta igual')
end)

teste('dfint: regras automáticas', function()
    local c = dfint_mod.corrigir
    igual((c('[C:7:0:1]Shelter[C:7:0:0]', '[C:7:0:1]Abrigo[C::7:0:0]')), '[C:7:0:1]Abrigo[C:7:0:0]')
    igual((c('a [C:6:0:0]b[C:7:0:0]', 'x [C:6;0:0]y[C:7:0:0]')), 'x [C:6:0:0]y[C:7:0:0]')
    igual((c('%.  [C:4:0:1]This', '% [C\\:4\\:0\\:1]Este')), '% [C:4:0:1]Este')
    igual((c('Owner: ', 'Proprietário ')), 'Proprietário: ', 'dois-pontos de volta')
    igual((c('Fidelity', 'Fidelidade ')), 'Fidelidade', 'espaço sobrando no fim')
    igual((c(' log', 'registro')), ' registro', 'espaço que faltava no começo')
    igual((c("'s ", ' de ')), ' de ', 'espaço a mais no começo fica (ordem trocada)')
    igual((c('wheelbarrow', ' carrinho de mão')), 'carrinho de mão', 'espaço a mais antes de palavra sai')
    igual((c(' has been conquered and now', ', foi conquistado e agora ')), ', foi conquistado e agora',
          'não põe espaço antes de pontuação')
    local _, regras = c('Spring', 'Primavera')
    igual(#regras, 0, 'entrada boa fica igual')
end)

teste('dfint: instalar e remover devolvem o dicionário', function()
    local dic = {{'Early ', 'Early '}, {'Owner: ', 'Dono '}, {'Spring', 'Primavera'}, {'Mid-', 'MID'}}
    local comp = {{'Early ', 'Início de '}, {'Mid-', 'Meados de '}, {'mithril', 'mithril'}}
    local novo, desfazer, resumo = dfint_mod.instalar(dic, comp)
    local m = {}
    for _, e in ipairs(novo) do m[e[1]] = e[2] end
    igual(m['Early '], 'Início de '); igual(m['Mid-'], 'Meados de '); igual(m['Owner: '], 'Dono: ')
    igual(m['Spring'], 'Primavera'); igual(m['mithril'], 'mithril')
    igual(resumo.complemento, 2); igual(resumo.novas, 1); igual(resumo.dois_pontos, 1)
    -- o registro sobrevive a ir para o arquivo e voltar
    local reg = dfint_mod.ler_registro(dfint_mod.escrever_registro(desfazer, 'teste'))
    igual(#reg, #desfazer)
    -- o jogador mudou "Spring" depois de instalar: a mudança dele fica
    novo[3] = {'Spring', 'Primavera!'}
    local volta = dfint_mod.remover(novo, reg, dfint_mod.instalar(dic, comp))
    igual(#volta, 4, 'a entrada acrescentada saiu')
    local v = {}
    for _, e in ipairs(volta) do v[e[1]] = e[2] end
    igual(v['Early '], 'Early '); igual(v['Owner: '], 'Dono '); igual(v['Mid-'], 'MID')
    igual(v['Spring'], 'Primavera!', 'mudança do jogador mantida')
    -- chave repetida no dicionário (o do dfint tem "fat", "cat"...): cada ocorrência volta ao seu valor
    local dup = {{'fat', 'gordo '}, {'x', 'y'}, {'fat', 'gordura'}}
    local n2, d2 = dfint_mod.instalar(dup, {})
    local reg2 = dfint_mod.ler_registro(dfint_mod.escrever_registro(d2, ''))
    local inst2 = dfint_mod.ler_csv(dfint_mod.escrever_csv(n2, true))
    igual(dfint_mod.escrever_csv(dfint_mod.remover(n2, reg2, inst2)), dfint_mod.escrever_csv(dup), 'duplicadas')
end)

teste('layout: telas sem texto cortado nem fora do lugar nas resoluções-alvo (INT-02, INT-08)', function()
    local achados = reqscript('terra-media/verificar-telas').verificar_todas()
    local layout_mod = reqscript('internal/terra-media/layout')
    local msgs = {}
    for i, a in ipairs(achados) do
        if i > 5 then break end
        msgs[#msgs + 1] = ('%s [%s] %s: %s'):format(a.tela, a.idioma, a.grade, layout_mod.resumo(a.problemas))
    end
    assert(#achados == 0, table.concat(msgs, ' | '))
end)

-- v0.15: arte das raças (gráficos dos povos, itens, oficinas) e animações --------------------------------
teste('animação: quadros das telas (ART-06)', function()
    local an = reqscript('internal/terra-media/animacao')
    igual(an.quadro_estandarte(0, 6), 0, 'estandarte começa no 0')
    igual(an.quadro_estandarte(an.ESTANDARTE_MS * 7, 6), 1, 'estandarte dá a volta')
    igual(an.quadro_brilho(0, 8), 1, 'brilho começa no início do ciclo')
    igual(an.quadro_brilho(an.BRILHO_MS * 6, 8), 7, 'último quadro do brilho')
    igual(an.quadro_brilho(an.BRILHO_MS * 7, 8), 0, 'depois do brilho fica parado')
    igual(an.quadro_brilho(an.BRILHO_CICLO_MS + 1, 8), 1, 'brilho se repete')
    igual(an.quadro_brilho(123, 1), 0, 'sem quadros de brilho: parado')
    igual(an.quadro_marcha(0), 1, 'marcha 1'); igual(an.quadro_marcha(an.MARCHA_MS), 2, 'marcha 2')
    local acesos = 0
    for i = 1, 12 do if an.rota_acesa(i, 0) then acesos = acesos + 1 end end
    igual(acesos, 12 // an.ROTA_PASSO, 'um ponto aceso a cada ROTA_PASSO')
    assert(an.rota_acesa(1, 0) and an.rota_acesa(2, an.ROTA_MS), 'a luz anda da origem para o destino')
end)

teste('arte: quadros e marcadores animados existem (ART-06)', function()
    local arte = reqscript('internal/terra-media/mapa_arte')
    assert((arte.BRASAO_QUADROS or 0) >= 2, 'brasão com quadros de brilho')
    assert((arte.ESTANDARTE.quadros or 0) >= 2, 'estandarte com quadros')
    local tem_m = {}
    for _, m in ipairs(arte.MARCADORES) do tem_m[m] = true end
    assert(tem_m.rota_acesa and tem_m['rota_acesa+tinta_destaque'], 'ponto aceso da rota')
    for _, r in ipairs({'erebor', 'gondor', 'lothlorien', 'mordor'}) do
        for q = 1, 2 do
            local m = ('exercito_%s_%d'):format(r, q)
            assert(tem_m[m], m)
            for _, f in ipairs({'erebor', 'gondor', 'lothlorien', 'mordor'}) do
                assert(tem_m[m .. '+tinta_' .. f], m .. ' sobre a tinta de ' .. f)
            end
        end
    end
end)

-- lê um arquivo do mod instalado (graphics/, objects/)
local function arquivo_mod(rel)
    local raiz = reqscript('internal/terra-media/tema').raiz_mod()
    local f = raiz and io.open(raiz .. '/' .. rel, 'rb')
    if not f then return nil end
    local s = f:read('*a')
    f:close()
    return s
end

teste('gráficos dos povos, itens e oficinas (ART-02..04)', function()
    local cri = assert(arquivo_mod('graphics/graphics_terra_media_criaturas.txt'), 'gráficos das criaturas')
    local paginas = assert(arquivo_mod('graphics/tile_page_terra_media.txt'), 'páginas')
    for _, id in ipairs({'DWARF', 'HUMAN', 'ELF', 'GOBLIN'}) do
        assert(cri:find('[CREATURE_GRAPHICS:' .. id .. ']', 1, true), 'gráficos de ' .. id)
    end
    -- toda paleta aponta para uma cópia do mod que existe (senão o DF cai no padrão sem avisar)
    local n = 0
    for arq in cri:gmatch('%[LS_PALETTE_FILE:([^%]]+)%]') do
        assert(arq:find('^images/tm_'), 'paleta fora do mod: ' .. arq)
        assert(arquivo_mod('graphics/' .. arq), 'paleta ausente: ' .. arq)
        n = n + 1
    end
    assert(n >= 12, 'paletas dos 4 povos')
    -- insígnia: macho e fêmea em cada povo; Gondor com a sobreveste da couraça
    local _, ins = cri:gsub('%[LAYER:TM_INSIGNIA_[MF]:TM_INSIGNIAS:', '')
    igual(ins, 8, 'insígnias (4 povos x 2 castas)')
    assert(cri:find('ITEM_ARMOR_TM_COURACA_GONDOR', 1, true), 'couraça de Gondor vestida')
    -- cada item do mod: sprite próprio (chão/estoques) e desenho vestido/empunhado no boneco
    local itens_raw = assert(arquivo_mod('objects/item_terra_media.txt'), 'itens do mod')
    local itens_gr = assert(arquivo_mod('graphics/graphics_terra_media_itens.txt'), 'gráficos dos itens')
    for tipo, id in itens_raw:gmatch('%[ITEM_(%u+):(ITEM_[%u_]+)%]') do
        assert(itens_gr:find(':' .. id .. ']', 1, true) or itens_gr:find('[WEAPON_GRAPHICS:' .. id .. ']', 1, true),
            'sprite de ' .. id)
        if tipo ~= 'FOOD' then assert(cri:find(':' .. id .. '[:%]]'), 'vestido/empunhado: ' .. id) end
    end
    -- oficinas: RAW, gráfico, entidade do povo e receitas
    local edif = assert(arquivo_mod('objects/building_terra_media.txt'), 'oficinas')
    local ofi_gr = assert(arquivo_mod('graphics/graphics_terra_media_oficinas.txt'), 'gráfico das oficinas')
    local ent = assert(arquivo_mod('objects/entity_terra_media.txt'), 'entidades')
    local reac = assert(arquivo_mod('objects/reaction_terra_media.txt'), 'receitas')
    for _, r in ipairs({'EREBOR', 'GONDOR', 'LOTHLORIEN', 'MORDOR'}) do
        local tok = 'TM_OFICINA_' .. r
        assert(edif:find('[BUILDING_WORKSHOP:' .. tok .. ']', 1, true), tok)
        assert(ofi_gr:find(':WORKSHOP_CUSTOM:' .. tok .. ':3:', 1, true), tok .. ' pronta')
        local bloco = ent:match('%[ENTITY:TM_' .. r .. '%](.-)%[ENTITY:') or ent:match('%[ENTITY:TM_' .. r .. '%](.*)$')
        assert(bloco and bloco:find('[PERMITTED_BUILDING:' .. tok .. ']', 1, true), tok .. ' permitida ao reino')
        assert(reac:find('[BUILDING:' .. tok .. ':NONE]', 1, true), tok .. ' faz receitas do povo')
        for outro in ent:gmatch('%[PERMITTED_BUILDING:(TM_OFICINA_%u+)%]') do
            assert(bloco:find(outro, 1, true) or outro ~= tok, 'cada reino só a sua')
        end
    end
    assert(not edif:find(":'%['") and not edif:find(":'%]'"), 'colchete literal quebra o RAW')
    assert(paginas:find('[TILE_PAGE:TM_OFICINAS]', 1, true) and paginas:find('[TILE_PAGE:TM_ITENS]', 1, true)
        and paginas:find('[TILE_PAGE:TM_INSIGNIAS]', 1, true), 'páginas do mod')
end)

-- no mundo carregado: os conjuntos de camadas do mod ficam na frente dos do DF (D-45)
if dfhack.isMapLoaded() then
    teste('fortaleza: gráficos dos povos do mod na frente (D-45)', function()
        local ad = reqscript('internal/terra-media/df_adaptador')
        local feitos = ad.priorizar_graficos()
        if not next(feitos) then return end   -- mundo criado sem os gráficos do mod (antes da v0.15)
        for _, cr in ipairs(df.global.world.raws.creatures.all) do
            if feitos[cr.creature_id] then
                local v = cr.graphics.graphics_layer_set
                for i = 0, feitos[cr.creature_id] - 1 do
                    local meu = false
                    for _, p in ipairs(v[i].palette_page) do
                        if tostring(p.filename):find('^images/tm_') then meu = true end
                    end
                    assert(meu, cr.creature_id .. ': conjunto ' .. i .. ' não é do mod')
                end
            end
        end
        local d2 = ad.priorizar_graficos()   -- idempotente
        for k, n in pairs(feitos) do igual(d2[k], n, 'de novo ' .. k) end
    end)
end


-- v0.16: online pela internet -----------------------------------------------------------------------------
local convite = reqscript('internal/terra-media/convite')
local validacao = reqscript('internal/terra-media/validacao')

teste('convite: código ida e volta, conferência e entrada livre (MP-04)', function()
    for _, caso in ipairs({{'203.0.113.7', 27016}, {'255.255.255.255', 65535}, {'1.2.3.4', 1}, {'0.0.0.0', 80}}) do
        local c = convite.codificar(caso[1], caso[2])
        assert(c and c:match('^TM%-'), 'código: ' .. tostring(c))
        local e, p = convite.decodificar(c)
        igual(e, caso[1], c); igual(p, caso[2], c)
        assert(#c <= 17, 'curto: ' .. c)
        -- minúsculas, sem hífens, com espaços
        e, p = convite.decodificar(' ' .. c:lower():gsub('%-', ' ') .. ' ')
        igual(e, caso[1]); igual(p, caso[2])
    end
    local c = convite.codificar('bore.pub', 41234)
    igual(#c, #'TM-XXXX-X'); igual(select(1, convite.decodificar(c)), 'bore.pub')
    igual(select(2, convite.decodificar(c)), 41234)
    -- um símbolo trocado não vira outro endereço: a conferência recusa
    local base = convite.codificar('203.0.113.7', 27016)
    local i = #base - 2
    local trocado = base:sub(1, i - 1) .. (base:sub(i, i) == 'A' and 'B' or 'A') .. base:sub(i + 1)
    igual(select(2, convite.decodificar(trocado)), 'conferencia')
    igual(select(2, convite.decodificar('TM-I0L1')), 'codigo', 'letras ambíguas fora do alfabeto')
    igual(select(2, convite.codificar('meu.host.com', 1)), 'endereco', 'host desconhecido não vira código')
    igual(select(2, convite.codificar('1.2.3.4', 70000)), 'porta')
    -- campo "código ou endereço"
    local e, p, cod = convite.ler_entrada(base)
    igual(e, '203.0.113.7'); igual(p, 27016); igual(cod, true)
    e, p, cod = convite.ler_entrada('Bore.pub:41234')
    igual(e, 'bore.pub'); igual(p, 41234); igual(cod, false)
    e, p = convite.ler_entrada('192.168.0.10', 27016)
    igual(e, '192.168.0.10'); igual(p, 27016)
    igual(select(2, convite.ler_entrada('')), 'vazio')
    igual(select(2, convite.ler_entrada('1.2.3.400')), 'endereco')
    igual(select(2, convite.ler_entrada('host:99999')), 'porta')
    igual(select(2, convite.ler_entrada('a b')), 'endereco')
    -- endereço que o túnel mostra
    local h, pt = convite.ler_endereco_tunel('2026-11-28T10:00:00Z INFO bore_cli::client: listening at bore.pub:41234')
    igual(h, 'bore.pub'); igual(pt, 41234)
    igual(convite.ler_endereco_tunel('nada aqui'), nil)
    assert(convite.endereco_privado('192.168.1.5') and convite.endereco_privado('100.70.1.1'), 'privado/CGNAT')
    assert(not convite.endereco_privado('203.0.113.7') and not convite.endereco_privado('bore.pub'))
end)

teste('validação: itens, estoque declarado, pagamento, tropas, ações e limite de mensagens (MP-09, ECO-06)', function()
    local ok_item = {chave = 'BAR::INORGANIC:IRON', tipo = 'BAR', material = 'INORGANIC:IRON', pilha = 1, valor = 10}
    assert(validacao.limpar_item(ok_item))
    local function sem(campo, valor)
        local x = copyall(ok_item); x[campo] = valor
        return select(2, validacao.limpar_item(x))
    end
    igual(sem('artefato', 'glamdring'), 'artefato'); igual(sem('pilha', 100000), 'pilha'); igual(sem('tipo', 'bar'), 'tipo')
    igual(sem('valor', -5), 'valor'); igual(sem('qualidade', 9), 'qualidade'); igual(sem('material', ''), 'material')
    local barril = copyall(ok_item); barril.conteudo = {copyall(ok_item)}
    assert(validacao.limpar_item(barril), 'recipiente com conteúdo')
    barril.conteudo[1].conteudo = {copyall(ok_item)}
    igual(select(2, validacao.limpar_item(barril)), 'conteudo', 'conteúdo dentro de conteúdo')
    igual(select(2, validacao.limpar_itens({}, 10)), 'vazia')
    -- estoque declarado: desconta e recusa o excesso sem descontar nada
    local j = {}
    igual(select(2, validacao.conferir_estoque(j, {ok_item})), 'sem_estoque')
    validacao.declarar_estoque(j, {{chave = 'BAR::INORGANIC:IRON', quantidade = 3, valor = 30, pilhas = 3}}, true)
    assert(validacao.conferir_estoque(j, {ok_item, ok_item}))
    igual(j.estoque['BAR::INORGANIC:IRON'].q, 1)
    igual(select(2, validacao.conferir_estoque(j, {ok_item, ok_item})), 'quantidade')
    igual(j.estoque['BAR::INORGANIC:IRON'].q, 1, 'nada descontado na recusa')
    local caro = copyall(ok_item); caro.valor = 500
    igual(select(2, validacao.conferir_estoque(j, {caro})), 'valor')
    local outro = copyall(ok_item); outro.chave = 'BAR::INORGANIC:GOLD'
    igual(select(2, validacao.conferir_estoque(j, {outro})), 'nao_declarado')
    local pilha = copyall(ok_item); pilha.pilha = 50
    igual(select(2, validacao.conferir_estoque(j, {pilha})), 'pilha')
    -- pagamento em categorias contra o censo
    validacao.declarar_saldo(j, {metais = 10})
    local pg = copyall(ok_item); pg.cat_pagamento, pg.pilha = 'metais', 6
    assert(validacao.conferir_pagamento(j, {pg}))
    igual(select(2, validacao.conferir_pagamento(j, {pg})), 'saldo')
    pg.cat_pagamento = nil
    igual(select(2, validacao.conferir_pagamento(j, {pg})), 'categoria')
    -- tropas: população, uid repetido e força acima do equipamento
    local fm = function() return 30 end
    local censo = {populacao = {total = 5, criancas = 0}, recursos = {alimentos = 50, bebida = 50}}
    assert(validacao.conferir_tropas({{uid = 1, forca = 20}, {uid = 2, forca = 30}}, censo, fm))
    igual(select(2, validacao.conferir_tropas({{uid = 1, forca = 20}, {uid = 1, forca = 20}}, censo, fm)), 'uid')
    igual(select(2, validacao.conferir_tropas({{uid = 1, forca = 31}}, censo, fm)), 'forca')
    local muitos = {}
    for i = 1, 5 do muitos[i] = {uid = i, forca = 10} end
    igual(select(2, validacao.conferir_tropas(muitos, censo, fm)), 'tropas', 'um adulto fica')
    igual(select(2, validacao.conferir_suprimentos({alimentos = 80}, censo)), 'suprimentos')
    assert(validacao.conferir_suprimentos({alimentos = 50, bebida = 10}, censo))
    -- força máxima real com o kit (guerra.forca_soldado) cobre a força de um soldado comum
    local kit = {{tipo = 'WEAPON', sub = 'ITEM_WEAPON_AXE_BATTLE', mat = 'INORGANIC:IRON', modo = 'arma'}}
    local f = guerra.forca_soldado({habilidade = 5, arma = true, armadura = 2, kit = kit})
    assert(f <= guerra.forca_soldado({habilidade = 20, arma = true, armadura = 6, kit = guerra.limpar_kit(kit)}))
    -- ações: número crescente; repetida ou menor = recusada; sem número só passa fora do modo estrito
    local jj = {}
    assert(validacao.registrar_acao(jj, 1)); assert(validacao.registrar_acao(jj, 5))
    igual(select(2, validacao.registrar_acao(jj, 5)), 'repetida'); igual(select(2, validacao.registrar_acao(jj, 3)), 'repetida')
    assert(validacao.registrar_acao(jj, nil, false)); igual(select(2, validacao.registrar_acao(jj, nil, true)), 'sem_numero')
    -- limite de mensagens: o balde esvazia e enche com o tempo
    local ctl, aceitas = {}, 0
    for _ = 1, validacao.TAXA_CAPACIDADE + 50 do if validacao.dentro_da_taxa(ctl, 0) then aceitas = aceitas + 1 end end
    igual(aceitas, validacao.TAXA_CAPACIDADE)
    assert(validacao.dentro_da_taxa(ctl, 1), 'enche com o tempo')
end)

-- sala pela internet (modo estrito) com 2 humanos em jogo
local function sala_internet()
    local n = 0
    local S = sala.nova{mundo_id = 'M1', versao_mod = 'v', segredo_host = 'S', reinos_validos = REINOS_IDS,
                        gerar_token = function() n = n + 1 return 'tok' .. n end, hash = dfhack.internal.md5,
                        sala_id = 'SALA1', regras = regras.padrao('internet'), limitar_taxa = true}
    ola(S, 1, 'A', {segredo = 'S'}); ola(S, 2, 'B')
    for i, r in ipairs({'erebor', 'gondor'}) do
        sala.processar(S, i, msg('escolher_reino', {reino = r}), 0)
        sala.processar(S, i, msg('pronto', {valor = true}), 0)
    end
    sala.processar(S, 1, msg('iniciar'), 0)
    for i = 1, 2 do sala.processar(S, i, msg('relogio', {tick = 1000 * P.TICKS_POR_DIA}), 0) end
    return S
end
local function devolucoes(S, reino)
    local n = 0
    for _, ev in pairs(S.diplo.eventos) do if ev.tipo == 'devolucao' and ev.para == reino then n = n + #ev.itens end end
    return n
end

teste('sala pela internet: ações repetidas, carga conferida com o estoque e mensagens demais (MP-09, ECO-06)', function()
    igual(regras.normalizar({modo = 'internet', max_jogadores = 3}).modo, 'internet')
    igual(regras.min_jogadores(regras.padrao('internet')), 2)
    local S = sala_internet()
    igual(S.fase, 'jogo')
    local barra = {chave = 'BAR::INORGANIC:IRON', tipo = 'BAR', material = 'INORGANIC:IRON', pilha = 1, valor = 10}
    -- sem número da ação: recusada no modo estrito
    assert(tem(sala.processar(S, 1, msg('declarar_guerra', {reino = 'mordor'}), 0), 'erro', 'acao_sem_numero'))
    -- caravana de itens não declarados: recusada e os itens (com formato válido) voltam
    local r = sala.processar(S, 1, msg('enviar_caravana', {para = 'gondor', itens = {barra, barra}, acao = 1}), 0)
    assert(tem(r, 'erro', 'itens_invalidos'), 'sem estoque declarado')
    igual(devolucoes(S, 'erebor'), 2, 'voltam')
    -- declarado: passa; a mesma ação de novo não tem efeito
    sala.processar(S, 1, msg('estoque', {grupos = {{chave = barra.chave, quantidade = 3, valor = 30, pilhas = 3}}}), 0)
    local antes = 0
    for _, ev in pairs(S.diplo.eventos) do if ev.tipo == 'caravana' then antes = antes + 1 end end
    r = sala.processar(S, 1, msg('enviar_caravana', {para = 'gondor', itens = {barra, barra}, acao = 2}), 0)
    assert(not tem(r, 'erro'), 'aceita')
    r = sala.processar(S, 1, msg('enviar_caravana', {para = 'gondor', itens = {barra, barra}, acao = 2}), 0)
    assert(tem(r, 'erro', 'acao_repetida'), 'repetida')
    local depois = 0
    for _, ev in pairs(S.diplo.eventos) do if ev.tipo == 'caravana' then depois = depois + 1 end end
    igual(depois, antes + 1, 'uma caravana só')
    -- só sobrou 1 barra declarada
    r = sala.processar(S, 1, msg('enviar_caravana', {para = 'gondor', itens = {barra, barra}, acao = 3}), 0)
    assert(tem(r, 'erro', 'itens_invalidos'), 'mais do que tem')
    -- artefato nunca passa (formato): não volta como devolução
    local art = copyall(barra); art.artefato = 'silmaril'
    local dev = devolucoes(S, 'erebor')
    assert(tem(sala.processar(S, 1, msg('enviar_caravana', {para = 'gondor', itens = {art}, acao = 4}), 0), 'erro', 'itens_invalidos'))
    igual(devolucoes(S, 'erebor'), dev, 'carga malformada não volta')
    -- pagamento de pesquisa acima do censo: recusado e devolvido
    sala.processar(S, 2, msg('censo', {populacao = {total = 10}, recursos = {metais = 2}}), 0)
    local pg = copyall(barra); pg.cat_pagamento, pg.pilha = 'metais', 5
    r = sala.processar(S, 2, msg('pesquisar', {tec = 'x', itens = {pg}, acao = 1}), 0)
    assert(tem(r, 'erro', 'itens_invalidos'), 'pagamento acima do censo')
    igual(devolucoes(S, 'gondor'), 1)
    -- exército com mais soldados que a população: recusado e as tropas voltam (evento retorno)
    sala.processar(S, 1, msg('censo', {populacao = {total = 2}, recursos = {alimentos = 10, bebida = 10}}), 0)
    sala.processar(S, 1, msg('declarar_guerra', {reino = 'mordor', acao = 5}), 0)
    r = sala.processar(S, 1, msg('formar_exercito', {alvo = 'mordor', destino = mapa.capital('mordor'), objetivo = 'conquistar',
        tropas = {{uid = 1, forca = 10}, {uid = 2, forca = 10}}, suprimentos = {alimentos = 1, bebida = 1}, acao = 6}), 0)
    assert(tem(r, 'erro', 'guerra'), 'tropas demais')
    local retorno = false
    for _, ev in pairs(S.diplo.eventos) do if ev.tipo == 'retorno' and ev.para == 'erebor' then retorno = true end end
    assert(retorno, 'soldados voltam')
    -- rede local: sem número e sem estoque continua valendo (D-49)
    local L2 = sala_em_jogo()
    assert(not tem(sala.processar(L2, 1, msg('enviar_caravana', {para = 'gondor', itens = {barra}}), 0), 'erro'))
    -- mensagens demais: o excesso é ignorado com UM aviso
    local erros, saidas = 0, 0
    for _ = 1, validacao.TAXA_CAPACIDADE + 40 do
        local x = sala.processar(S, 2, msg('relogio', {tick = 1000 * P.TICKS_POR_DIA}), 5)
        if tem(x, 'erro', 'taxa') then erros = erros + 1 end
        if #x == 0 then saidas = saidas + 1 end
    end
    igual(erros, 1, 'um aviso'); assert(saidas > 30, 'excesso ignorado')
end)

teste('migração de host: cópia sem tokens, assumir, voltar pelo token e sala antiga recusada (MP-07)', function()
    local S = sala_internet()
    -- C entrou e saiu? não: só A (host, erebor) e B (gondor). B guarda a cópia
    sala.processar(S, 2, msg('declarar_guerra', {reino = 'mordor', acao = 1}), 0)
    S.est.log = {{texto = 'decisão secreta da IA'}}
    local copia = P.decodificar(P.codificar('copia_sala', sala.copia_para_clientes(S))).dados
    local txt = P.codificar('x', copia)
    assert(not txt:find('tok1', 1, true) and not txt:find('tok2', 1, true), 'tokens não circulam')
    assert(not txt:find('decisão secreta', 1, true), 'log da IA fica no host')
    igual(#(S.est.log or {}), 1, 'o host não perde o log')
    igual(sala.sucessor(copia).nome, 'B')
    -- quem não está na cópia não assume
    igual(select(2, sala.assumir(copia, {reinos_validos = REINOS_IDS}, dfhack.internal.md5('chute'))), 'erro.copia_sem_voce')
    -- B assume: geração 1, B é o host, A não
    local n = 0
    local cfg = {mundo_id = 'M1', versao_mod = 'v', segredo_host = 'S2', reinos_validos = REINOS_IDS, hash = dfhack.internal.md5,
                 gerar_token = function() n = n + 1 return 'novo' .. n end}
    local S2 = assert(sala.assumir(copia, cfg, dfhack.internal.md5('tok2'), 'pasta_local_de_B'))
    igual(S2.geracao, 1); igual(S2.sala_id, 'SALA1'); igual(S2.fase, 'jogo')
    -- persistência: o save do novo host guarda o hash e a geração
    S2 = sala.restaurar(P.decodificar(P.codificar('s', sala.para_salvar(S2))).dados, cfg)
    igual(S2.geracao, 1)
    -- B volta pelo próprio token, com o segredo novo = host
    local r = sala.processar(S2, 10, msg('ola', {nome = 'B', versao_mod = 'v', mundo_id = 'M1', token = 'tok2', segredo = 'S2', geracao = 0}), 50)
    local bv = tem(r, 'bem_vindo'); assert(bv, 'B entrou')
    igual(S2.jogadores[bv.dados.jogador_id].reino, 'gondor'); igual(S2.jogadores[bv.dados.jogador_id].host, true)
    igual(bv.dados.ultima_acao, 1, 'B continua a numeração das ações')
    -- a guerra declarada antes continua; a ação 1 de B continua valendo como já feita
    assert(diplo.em_guerra(S2.diplo, 'gondor', 'mordor'))
    assert(tem(sala.processar(S2, 10, msg('romper_tratado', {reino = 'mordor', acao = 1}), 50), 'erro', 'acao_repetida'))
    -- token falso e estranho não entram; o antigo host A volta como jogador comum
    assert(tem(sala.processar(S2, 11, msg('ola', {nome = 'X', versao_mod = 'v', mundo_id = 'M1', token = 'chute'}), 50), 'erro', 'partida_em_andamento'))
    r = sala.processar(S2, 12, msg('ola', {nome = 'A', versao_mod = 'v', mundo_id = 'M1', token = 'tok1', segredo = 'S'}), 50)
    local ba = tem(r, 'bem_vindo'); assert(ba, 'A voltou')
    igual(S2.jogadores[ba.dados.jogador_id].reino, 'erebor'); igual(S2.jogadores[ba.dados.jogador_id].host, false)
    -- a sala antiga (geração 0) recusa quem já conhece a geração 1 e fica marcada como substituída
    r = sala.processar(S, 20, msg('ola', {nome = 'B', versao_mod = 'v', mundo_id = 'M1', token = 'tok2', geracao = 1}), 60)
    assert(tem(r, 'erro', 'sala_migrada')); assert(S.substituida, 'marcada')
    igual(sala.snapshot(S).substituida, true)
    -- a mesma cópia é igual à sala nos pontos que importam
    igual(P.codificar('d', sala.snapshot(S2).diplomacia), P.codificar('d', sala.snapshot(S).diplomacia))
end)

-- fumaça: cada tela abre (sem erro de Lua) nos dois idiomas e é fechada em seguida
-- v0.17: balanceamento -----------------------------------------------------------------------------------------
local balanco = reqscript('internal/terra-media/balanco')

teste('balanceamento: quem não come, fronteiras e estoque útil (D-53, D-56)', function()
    -- Mordor não come: abastecimento "sem fome", comida e bebida não pesam, nada some do estoque
    igual(reinos.nao_come('mordor'), true); igual(reinos.nao_come('erebor'), false); igual(reinos.nao_come(nil), false)
    igual(censo.calcular_abastecimento({total = 10}, {}, reinos.obter('mordor')), censo.DIAS_SEM_FOME)
    igual(censo.calcular_abastecimento({total = 10}, {}, reinos.obter('gondor')), 0)
    local b = racas.avaliar({reino = 'mordor', pop = {total = 20, soldados = 4}, rec = {}, moradia = 20, fome = 5})
    igual(b.necessidades.comida, 100); igual(b.necessidades.bebida, 100); igual(b.necessidades.saude, 100)
    local c = simulacao.consumo(simulacao.novo_ia('mordor'))
    igual(c.alimentos, 0); igual(c.bebida, 0)
    -- fronteiras: limite do povo + tecnologias; cada região a mais pesa, até o máximo
    igual(racas.limite_regioes('erebor'), racas.LIMITE_REGIOES)
    igual(racas.limite_regioes('gondor'), racas.LIMITE_REGIOES + 1)
    igual(racas.limite_regioes('erebor', 2), racas.LIMITE_REGIOES + 2)
    local function bem(regioes, extra)
        return racas.avaliar({reino = 'erebor', pop = {total = 30, nobres = 2}, rec = {alimentos = 600, bebida = 900},
                              moradia = 30, regioes = regioes, limite_extra = extra})
    end
    local dentro, fora, muito = bem(5), bem(7), bem(20)
    local function rf(x) for _, r in ipairs(x.regras) do if r.id == 'fronteiras' then return r end end end
    igual(rf(dentro).ativa, false); igual(rf(fora).ativa, true); igual(rf(fora).limite, 5); igual(rf(fora).valor, 7)
    igual(dentro.felicidade - fora.felicidade, -2 * racas.FRONTEIRA_POR_REGIAO.felicidade)
    igual(dentro.felicidade - muito.felicidade, -racas.FRONTEIRA_MAX.felicidade, 'penalidade tem teto')
    igual(rf(bem(7, 2)).ativa, false, 'logística e arquitetura aumentam o limite')
    local efeito = 0
    for _, t in ipairs(tecnologias.TECNOLOGIAS) do efeito = efeito + ((t.efeitos or {}).regioes or 0) end
    igual(efeito, 2, 'duas tecnologias comuns dão +1 região cada')
    -- estoque útil: guardar barras além do razoável não infla os índices (mesma conta para humano e IA)
    local pop = {total = 20, metalurgicos = 2}
    local i1 = censo.calcular_indices(pop, {ferro = 60}, nil)
    local i2 = censo.calcular_indices(pop, {ferro = 60000}, nil)
    igual(i1.metalurgia, i2.metalurgia)
    assert(censo.calcular_indices(pop, {ferro = 30}, nil).metalurgia < i1.metalurgia, 'até o teto o estoque conta')
    -- legado: mesma duração para todos, sem desconto da especialização, depois da árvore inteira
    for _, id in ipairs(reinos.ORDEM) do
        local l = tecnologias.legado_de(id)
        igual(tecnologias.dias(l.id, l.ramo), tecnologias.DIAS_LEGADO * tecnologias.FATOR_DIAS, id .. ': legado sem desconto')
        igual(#tecnologias.do_reino(id) - 1, tecnologias.LEGADO_MINIMO, id .. ': legado exige a árvore inteira')
        local soma = 0
        for _, t in ipairs(tecnologias.do_reino(id)) do if t.raca and not t.legado then soma = soma + t.dias end end
        igual(soma, 3 * 42 * tecnologias.FATOR_DIAS, id .. ': tecnologias do povo com a mesma duração')
    end
    -- colonizar conta em território, não em conquistas
    local S = sala_em_jogo()
    S.est.estat.gondor = {ocupadas = 5}
    igual(partida.dados_placar(S, 'gondor').conquistas, 0)
end)

teste('balanceamento: IA respeita fronteiras, reage a quem vai vencer e revoltas (D-53, D-55)', function()
    local pers = ia.personalidade('gondor', {})
    igual(ia.cabe_regiao({regioes = 5, ocupando = 0, limite_regioes = 6}, pers), true)
    igual(ia.cabe_regiao({regioes = 5, ocupando = 1, limite_regioes = 6}, pers), false, 'colonos a caminho contam')
    igual(ia.cabe_regiao({regioes = 6, ocupando = 0, limite_regioes = 6}, ia.personalidade('mordor', {})), true,
          'expansionista aceita uma a mais')
    -- quem está perto de vencer: dominação, riqueza por meses, legado (pesquisa é pública)
    local S = partida_iniciada({anos = 5})
    igual(partida.ameaca_vitoria(S), nil)
    S.est.vitoria.dominacao = {reino = 'mordor', desde = S.est.dia}
    igual(partida.ameaca_vitoria(S), 'mordor')
    S.est.vitoria.dominacao = nil
    local l = tecnologias.legado_de('erebor')
    S.est.tec.erebor.atual = {id = l.id, progresso = 10, total = 100}
    igual(partida.ameaca_vitoria(S), 'erebor')
    S.regras.condicoes.tecnologica = false
    igual(partida.ameaca_vitoria(S), nil, 'sem vitória tecnológica o legado não ameaça')
    S.regras.condicoes.tecnologica = true
    -- o aviso do legado vai para todos
    local S2 = partida_iniciada({anos = 5})
    local e = S2.est.tec.gondor
    for _, t in ipairs(tecnologias.do_reino('gondor')) do if not t.legado then e.feitas[t.id] = 1 end end
    sala.processar(S2, 1, msg('censo', {populacao = {total = 60, soldados = 8, trabalhadores = 30, nobres = 2},
        recursos = {alimentos = 600, bebida = 900}, indices = {}, camas = 60, estruturas = {biblioteca = 1, templo = 1}}), 0)
    local lg = tecnologias.legado_de('gondor').id
    local saidas = sala.processar(S2, 1, msg('pesquisar', {tec = lg, itens = pagamento(tecnologias.custo(lg))}), 0)
    igual(S2.est.tec.gondor.atual and S2.est.tec.gondor.atual.id, lg, 'legado começou')
    local legado_avisado = false
    for _, x in ipairs(saidas) do
        if x.tipo == 'aviso' and x.dados and x.dados.msg and x.dados.msg.k == 'vitoria.aviso_legado' then legado_avisado = true end
    end
    assert(legado_avisado, 'todos ficam sabendo do legado')
    igual(partida.ameaca_vitoria(S2), 'gondor')
    -- revoltas: sobre-estendido, a região conquistada continua arriscada depois dos 3 meses
    local Gu = guerra.nova()
    local D = diplo.nova()
    local terr = {rohan = 'mordor'}
    Gu.conquistas.rohan = {por = 'mordor', de = 'gondor', dia = 0}
    local nunca = function() return 0.999 end
    igual(#guerra.revoltas(Gu, D, terr, 200, nunca), 0)
    igual(Gu.conquistas.rohan, nil, 'sem sobre-extensão o registro vence')
    Gu.conquistas.rohan = {por = 'mordor', de = 'gondor', dia = 0}
    guerra.revoltas(Gu, D, terr, 200, nunca, function() return 3 end)
    assert(Gu.conquistas.rohan, 'sobre-estendido: a região segue arriscada')
    local r = guerra.revoltas(Gu, D, terr, 200, function() return guerra.CHANCE_REVOLTA + 0.01 end, function() return 3 end)
    igual(#r, 1, 'excesso aumenta a chance')
    igual(terr.rohan, 'gondor')
end)

teste('balanceamento: partidas só com IAs equilibradas e válidas', function()
    local res = balanco.rodar{partidas = 3, anos = 3, agressividade = 'normal'}
    igual(#res.invalidos, 0, 'modelos válidos')
    local soma = 0
    for _, v in pairs(res.motivos) do soma = soma + v end
    igual(soma, 3)
    igual(res.motivos.incompleta, nil, 'toda partida termina')
    local maior, menor = 0, 100
    for _, id in ipairs(balanco.REINOS) do
        local p = res.por[id].pontos
        maior, menor = math.max(maior, p), math.min(menor, p)
        igual(res.por[id].derrotas, 0, id .. ': ninguém perde a capital no modo normal em 3 anos')
    end
    assert(menor >= maior * 0.8, ('pontos médios próximos (%.1f .. %.1f)'):format(menor, maior))
    local l = balanco.relatorio(res)
    assert(#l >= 6, 'relatório')
end)

teste('telas abrem em todos os idiomas', function()
    local telas = {'terra-media/sala', 'terra-media/nova-partida', 'terra-media/placar', 'terra-media/conexao'}
    if dfhack.isMapLoaded() then telas[#telas + 1] = 'terra-media/tecnologias' end
    if dfhack.isMapLoaded() then
        for _, s in ipairs({'terra-media/painel', 'terra-media/mapa', 'terra-media/diplomacia', 'terra-media/exercito',
                            {'terra-media/tratados', 'mordor'}, 'terra-media/povo', 'terra-media/tesouros'}) do
            telas[#telas + 1] = s
        end
    end
    local antes = idioma.atual()
    local function fechar_telas_do_mod()
        -- dismiss só tira a tela no próximo quadro: percorre a pilha e dispensa as do mod ainda vivas
        local v = dfhack.gui.getCurViewscreen(true)
        while v do
            local f = dfhack.gui.getFocusStrings(v)[1] or ''
            if not f:find('^dfhack/lua') then break end
            if not dfhack.screen.isDismissed(v) then dfhack.screen.dismiss(v) end
            v = v.parent
        end
    end
    local ok_geral, erro = pcall(function()
        for _, id in ipairs(idioma.IDIOMAS) do
            idioma.definir(id, true)
            for _, s in ipairs(telas) do
                local arg
                if type(s) == 'table' then s, arg = s[1], s[2] end
                local ok, e = pcall(dfhack.run_script, s, arg)
                fechar_telas_do_mod()
                -- qerror com texto do catálogo (ex.: "fora de uma partida") é aceitável; erro de Lua não
                assert(ok or not tostring(e):find('attempt to', 1, true), ('%s [%s]: %s'):format(s, id, tostring(e)))
            end
        end
    end)
    idioma.definir(antes, true)
    assert(ok_geral, erro)
end)

print(('Testes: %d ok, %d falha(s)'):format(ok_total, #falhas))
for _, f in ipairs(falhas) do print('  FALHA ' .. f) end
