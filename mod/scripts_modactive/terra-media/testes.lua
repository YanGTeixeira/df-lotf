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
    teste('persistencia ida e volta', function()
        adaptador.salvar_dados('terra-media/teste', {a = 1, b = {c = 'ção'}})
        local v = adaptador.ler_dados('terra-media/teste')
        igual(v.a, 1); igual(v.b.c, 'ção')
        dfhack.persistent.deleteSiteData('terra-media/teste')
    end)
end

print(('Testes: %d ok, %d falha(s)'):format(ok_total, #falhas))
for _, f in ipairs(falhas) do print('  FALHA ' .. f) end
