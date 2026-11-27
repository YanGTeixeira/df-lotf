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
    igual(s.erebor.x .. ',' .. s.erebor.y, '7,2', 'Erebor na montanha')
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
    igual((diplo.ia_decide(D, {tipo = 'alianca', de = 'erebor'})), false, 'reputação baixa')
    igual((diplo.ia_decide(D, {tipo = 'passagem', de = 'gondor'})), true)
    igual((diplo.ia_decide(D, {tipo = 'troca', de = 'gondor'})), false)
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
    teste('persistencia ida e volta', function()
        adaptador.salvar_dados('terra-media/teste', {a = 1, b = {c = 'ção'}})
        local v = adaptador.ler_dados('terra-media/teste')
        igual(v.a, 1); igual(v.b.c, 'ção')
        dfhack.persistent.deleteSiteData('terra-media/teste')
    end)
end

-- localização ------------------------------------------------------------------
local idioma = reqscript('internal/terra-media/idioma')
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

-- fumaça: cada tela abre (sem erro de Lua) nos dois idiomas e é fechada em seguida
teste('telas abrem em todos os idiomas', function()
    local telas = {'terra-media/sala'}
    if dfhack.isMapLoaded() then
        for _, s in ipairs({'terra-media/painel', 'terra-media/mapa', 'terra-media/diplomacia'}) do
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
                local ok, e = pcall(dfhack.run_script, s)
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
