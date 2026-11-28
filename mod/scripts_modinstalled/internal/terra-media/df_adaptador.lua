--@ module = true
-- Camada de adaptação: ÚNICO lugar do mod que lê estruturas internas do DF (df.*).
-- Tudo o que sai daqui são tabelas Lua simples, para que mudanças de versão do DF
-- afetem só este arquivo.

-- itens que não pertencem à fortaleza ou não estão disponíveis.
-- Obs.: NÃO usar a flag 'foreign' — os itens do embarque vêm marcados com ela.
local FLAGS_EXCLUIR = {'trader', 'hostile', 'removed', 'garbage_collect', 'construction',
                       'in_building', 'dump', 'murder', 'spider_web', 'rotten', 'on_fire'}

function jogo_carregado()
    return dfhack.isMapLoaded() and dfhack.world.isFortressMode()
end

function data_atual()
    return {ano = df.global.cur_year, tick = df.global.cur_year_tick}
end

-- tick absoluto (para comparar datas entre anos): 1 ano = 403200 ticks, 1 dia = 1200
TICKS_POR_DIA = 1200
TICKS_POR_ANO = 403200
function tick_absoluto()
    if not jogo_carregado() then return nil end
    return df.global.cur_year * TICKS_POR_ANO + df.global.cur_year_tick
end

local function nome(n)
    return dfhack.df2utf(dfhack.translation.translateName(n, true))
end

function info_fortaleza()
    local p = df.global.plotinfo
    local site = df.world_site.find(p.site_id)
    local civ = df.historical_entity.find(p.civ_id)
    local raca = civ and df.creature_raw.find(civ.race)
    return {
        site_id = p.site_id,
        site_nome = site and nome(site.name) or '?',
        civ_id = p.civ_id,
        civ_nome = civ and nome(civ.name) or '?',
        raca = raca and raca.creature_id or '?',
        mundo = nome(df.global.world.world_data.name),
        pausado = df.global.pause_state,
    }
end

function coletar_unidades()
    local lista = {}
    for _, u in ipairs(dfhack.units.getCitizens(true)) do
        lista[#lista + 1] = {
            id = u.id,
            profissao = df.profession[u.profession] or '?',
            militar = u.military.squad_id ~= -1,
            crianca = dfhack.units.isChild(u) or dfhack.units.isBaby(u),
            nobre = (dfhack.units.getNoblePositions(u) or nil) ~= nil,
        }
    end
    return lista
end

local function item_disponivel(it)
    local f = it.flags
    for _, nome_flag in ipairs(FLAGS_EXCLUIR) do
        if f[nome_flag] then return false end
    end
    if f.in_inventory then
        -- carregado por alguém: só conta se for cidadão (exclui visitantes, mercadores, invasores)
        local dono = dfhack.items.getHolderUnit(it)
        if dono and not dfhack.units.isCitizen(dono) then return false end
    end
    return true
end

-- tipos de vestimenta em que só conta como armadura se armorlevel > 0
ARMADURA_COM_NIVEL = {ARMOR = true, HELM = true, SHOES = true, GLOVES = true, PANTS = true}

function coletar_itens()
    local lista = {}
    for _, it in ipairs(df.global.world.items.other.IN_PLAY) do
        if item_disponivel(it) then
            local tipo = df.item_type[it:getType()]
            local registro = {tipo = tipo, qtd = it:getStackSize()}
            if ARMADURA_COM_NIVEL[tipo] then
                local def = dfhack.items.getSubtypeDef(it:getType(), it:getSubtype())
                registro.nivel_armadura = def and def.armorlevel or 0
            end
            if tipo == 'BOULDER' or tipo == 'BAR' or tipo == 'COIN' then
                local mi = dfhack.matinfo.decode(it)
                if mi then
                    if mi.inorganic then
                        registro.material = mi.inorganic.id
                        registro.minerio = mi.inorganic.flags.METAL_ORE
                    end
                    registro.metal = mi.material and mi.material.flags.IS_METAL or false
                end
            end
            lista[#lista + 1] = registro
        end
    end
    return lista
end

-- fortaleza atual, ou nil fora de um jogo
function info_fortaleza_opcional()
    if not jogo_carregado() then return nil end
    return info_fortaleza()
end

-- riqueza da fortaleza: soma do valor (dfhack.items.getValue) dos itens que são dela.
-- (plotinfo.tasks.wealth só é atualizado de tempos em tempos pelo DF e fica defasado)
function riqueza()
    local ok, v = pcall(function()
        local soma = 0
        for _, it in ipairs(df.global.world.items.other.IN_PLAY) do
            local f = it.flags
            if not (f.foreign or f.trader or f.removed or f.garbage_collect or f.murder or f.hostile) then
                soma = soma + dfhack.items.getValue(it)
            end
        end
        return soma
    end)
    return ok and v or nil
end

-- pacote completo de dados brutos para o censo
function coletar()
    return {
        data = data_atual(),
        tick = tick_absoluto(),
        fortaleza = info_fortaleza(),
        unidades = coletar_unidades(),
        itens = coletar_itens(),
        riqueza = riqueza(),
    }
end

-- persistência no save (por fortaleza)
function salvar_dados(chave, tabela)
    dfhack.persistent.saveSiteData(chave, tabela)
end

function ler_dados(chave, padrao)
    return dfhack.persistent.getSiteData(chave, padrao)
end

-- identidade do mundo (igual em todas as máquinas que usam o mesmo mundo; não depende de tradução)
function id_mundo()
    if not dfhack.isWorldLoaded() then return nil end
    local w = df.global.world
    return ('%s:%dx%d'):format(tostring(w.worldgen.worldgen_parms.seed), w.world_data.world_width,
        w.world_data.world_height)
end

function pausado()
    if not jogo_carregado() then return true end
    return df.global.pause_state
end

function pausar()
    if jogo_carregado() then df.global.pause_state = true end
end

-- mensagem no topo da tela do DF (texto já convertido para a fonte do DF); fora de um jogo, não faz nada
function anunciar(texto_df, cor)
    if jogo_carregado() then dfhack.gui.showAnnouncement(texto_df, cor or COLOR_YELLOW) end
end

-- relógio real em segundos (para timeouts de rede)
function agora()
    return dfhack.getTickCount() / 1000
end

-- mapa do mundo (uma célula por quadrado de região), para sugerir locais de embarque
function coletar_mundo()
    local wd = df.global.world.world_data
    if not wd or not wd.region_map then return nil end
    local celulas = {}
    for x = 0, wd.world_width - 1 do
        for y = 0, wd.world_height - 1 do
            local r = wd.region_map[x]:_displace(y)
            local reg = wd.regions[r.region_id]
            celulas[#celulas + 1] = {
                x = x, y = y, elevacao = r.elevation, chuva = r.rainfall, vegetacao = r.vegetation,
                temperatura = r.temperature, maldade = r.evilness, vulcanismo = r.volcanism,
                selvageria = r.savagery, tipo = reg and df.world_region_type[reg.type] or '?',
            }
        end
    end
    local site = df.world_site.find(df.global.plotinfo.site_id)
    return {largura = wd.world_width, altura = wd.world_height, celulas = celulas,
            fortaleza = site and {x = site.pos.x, y = site.pos.y} or nil}
end

-------------------------------------------------------------------------------
-- Arquivos (saves e estado do mod fora do save)
-------------------------------------------------------------------------------

-- pasta "save" do DF (na pasta de dados do usuário, que pode ser diferente da pasta do jogo)
function pasta_saves()
    return dfhack.filesystem.getBaseDir() .. 'save/'
end

-- pasta para arquivos do mod que não ficam dentro de um save (sala do host, config do jogador)
function pasta_estado()
    local p = 'dfhack-config/mods/terra_media/'
    dfhack.filesystem.mkdir_recursive(p)
    return p
end

function listar_pastas(base)
    local lista = {}
    for _, nome in ipairs(dfhack.filesystem.listdir(base) or {}) do
        if nome ~= '.' and nome ~= '..' and dfhack.filesystem.isdir(base .. nome) then lista[#lista + 1] = nome end
    end
    table.sort(lista)
    return lista
end

function listar_arquivos(pasta)
    local lista = {}
    for _, nome in ipairs(dfhack.filesystem.listdir(pasta) or {}) do
        if dfhack.filesystem.isfile(pasta .. '/' .. nome) then lista[#lista + 1] = nome end
    end
    table.sort(lista)
    return lista
end

function tamanho_arquivo(caminho)
    local f = io.open(caminho, 'rb')
    if not f then return nil end
    local n = f:seek('end')
    f:close()
    return n
end

function existe(caminho) return dfhack.filesystem.exists(caminho) end

-- arquivo inteiro (binário); nil se não existe
function ler_arquivo(caminho)
    local f = io.open(caminho, 'rb')
    if not f then return nil end
    local d = f:read('a')
    f:close()
    return d
end

function gravar_arquivo(caminho, dados)
    local tmp = caminho .. '.tmp'
    local f = io.open(tmp, 'wb')
    if not f then return false end
    f:write(dados)
    f:close()
    os.remove(caminho)
    return os.rename(tmp, caminho) and true or false
end

-------------------------------------------------------------------------------
-- dfint (tradução das telas do DF, INT-07): arquivos na pasta do DF
-------------------------------------------------------------------------------
DFINT = {
    dll = 'dfhooks_dfint.dll',
    dicionario = 'dfint-data/dictionary.csv',
    config = 'dfint-data/config.toml',
    copia = 'dfint-data/dictionary.csv.antes-terra-media',
    registro = 'dfint-data/terra-media-desfazer.csv',
    instalado = 'dfint-data/terra-media-instalado.csv',
}

function dfint_presente()
    return existe(DFINT.dll) and existe(DFINT.dicionario)
end

-- tradução ligada no config.toml do dfint (enable_translation); nil se não achar
function dfint_traducao_ligada()
    local c = ler_arquivo(DFINT.config)
    if not c then return nil end
    local v = c:match('enable_translation%s*=%s*(%a+)')
    if v == nil then return nil end
    return v == 'true'
end

-- liga/desliga a tradução do dfint (vale quando o DF reiniciar)
function definir_traducao_dfint(ligada)
    local c = ler_arquivo(DFINT.config)
    if not c or not c:find('enable_translation%s*=') then return false end
    c = c:gsub('(enable_translation%s*=%s*)%a+', '%1' .. (ligada and 'true' or 'false'), 1)
    return gravar_arquivo(DFINT.config, c)
end
function criar_pasta(caminho) return dfhack.filesystem.mkdir_recursive(caminho) end
function apagar(caminho) return os.remove(caminho) end

-------------------------------------------------------------------------------
-- Rede pela internet (v0.16): scripts do Windows que o jogador roda (o Lua do DFHack não abre programas)
-------------------------------------------------------------------------------

-- copia mod/rede/<nome> para a pasta de estado do mod e devolve o comando que o jogador cola em Windows+R
function preparar_script_rede(nome, porta, fechar)
    local p = dfhack.internal.findScript('internal/terra-media/df_adaptador.lua')
    if not p then return nil end
    local raiz = p:gsub('[/\\]scripts_modinstalled[/\\].*$', '')
    local dados = ler_arquivo(raiz .. '/rede/' .. nome)
    if not dados then return nil end
    local destino = pasta_estado() .. nome
    if not gravar_arquivo(destino, dados) then return nil end
    local base = dfhack.getDFPath and dfhack.getDFPath() or ''
    if #base > 0 and not base:match('[/\\]$') then base = base .. '/' end
    local abs = (destino:match('^%a:') and destino or (base .. destino)):gsub('/', '\\')
    return ('powershell -ExecutionPolicy Bypass -File "%s" -Porta %d%s'):format(abs, porta, fechar and ' -Fechar' or '')
end

-- área de transferência (o código de convite e os comandos são ASCII)
function copiar_texto(txt)
    local ok = pcall(dfhack.internal.setClipboardTextCp437, txt)
    return ok
end

function colar_texto()
    local ok, v = pcall(dfhack.internal.getClipboardTextCp437)
    return ok and v or nil
end

function hash(txt) return dfhack.internal.md5(txt) end
function renomear(de, para) return os.rename(de, para) end

function ler_json(caminho)
    local ok, v = pcall(require('json').decode_file, caminho)
    return ok and v or nil
end

function gravar_json(caminho, valor)
    require('json').encode_file(valor, caminho, {pretty = false})
end

-- lê n bytes de um arquivo a partir de offset (binário)
function ler_trecho(caminho, offset, n)
    local f = io.open(caminho, 'rb')
    if not f then return nil end
    f:seek('set', offset)
    local dados = n > 0 and f:read(n) or ''
    f:close()
    return dados or ''
end

-- grava (truncando ou acrescentando) dados num arquivo binário
function gravar_trecho(caminho, dados, truncar)
    local f = io.open(caminho, truncar and 'wb' or 'ab')
    if not f then return false end
    f:write(dados)
    f:close()
    return true
end

-- funções de arquivo no formato que mundo.lua espera
function sistema_arquivos()
    return {
        listar = listar_arquivos, tamanho = tamanho_arquivo, existe = existe, criar_pasta = criar_pasta,
        renomear = renomear, ler = ler_trecho, gravar = gravar_trecho,
    }
end

-- tela de escolha do local de embarque: está aberta?
function tela_embarque()
    local s = dfhack.gui.getDFViewscreen(true)
    return df.viewscreen_choose_start_sitest:is_instance(s) and s or nil
end

-- leva o mapa de embarque (já ampliado) até um quadrado de região do mundo
function ir_para_regiao_embarque(x, y)
    local s = tela_embarque()
    if not s then return false end
    s.location.region_pos.x, s.location.region_pos.y = x, y
    s.region_cent_x, s.region_cent_y = x, y
    s.zoomed_in = true
    s.zoom_cent_x, s.zoom_cent_y = x * 16 + 8, y * 16 + 8   -- o zoom usa quadrados locais (16 por região)
    return true
end

-------------------------------------------------------------------------------
-- Mercadorias (comércio entre reinos)
-------------------------------------------------------------------------------

-- tipos de item que podem ir numa caravana. Comida pode ir solta; bebida só dentro de um recipiente (ECO-05)
TIPOS_COMIDA = {FOOD = true, MEAT = true, FISH = true, CHEESE = true, EGG = true, PLANT = true, PLANT_GROWTH = true}
TIPOS_CONTEUDO = {DRINK = true, FOOD = true, MEAT = true, FISH = true, CHEESE = true, EGG = true, PLANT = true,
                  PLANT_GROWTH = true, SEEDS = true, POWDER_MISC = true, GLOB = true, LIQUID_MISC = true}
RECIPIENTES = {BARREL = true, BIN = true, BOX = true, BAG = true, FLASK = true, BUCKET = true}
TIPOS_COMERCIO = {
    FOOD = true, MEAT = true, FISH = true, CHEESE = true, EGG = true, PLANT = true, PLANT_GROWTH = true,
    BAR = true, BLOCKS = true, WOOD = true, BOULDER = true, ROUGH = true, SMALLGEM = true,
    CLOTH = true, THREAD = true, SKIN_TANNED = true,
    WEAPON = true, ARMOR = true, HELM = true, SHOES = true, GLOVES = true, PANTS = true, SHIELD = true,
    AMMO = true, TOOL = true, FIGURINE = true, AMULET = true, RING = true, CROWN = true, BRACELET = true,
    EARRING = true, SCEPTER = true, GOBLET = true, INSTRUMENT = true, TOY = true, TOTEM = true,
    BARREL = true, BIN = true, BUCKET = true, BOX = true, BAG = true, FLASK = true, CAGE = true,
}

local function livre(it)
    local f = it.flags
    if f.artifact or f.in_job or f.owned or f.forbid or f.dump or f.melt then return false end
    return item_disponivel(it)
end

-- recipiente com coisas dentro: só vai se tudo for do MESMO tipo de mercadoria (ex.: barril de vinho)
local function conteudo_comerciavel(it)
    local dentro = dfhack.items.getContainedItems(it)
    if #dentro == 0 then return true, dentro end
    if not RECIPIENTES[df.item_type[it:getType()]] then return false end
    local tipo
    for _, c in ipairs(dentro) do
        local tc = df.item_type[c:getType()]
        if not TIPOS_CONTEUDO[tc] or not livre(c) then return false end
        if tipo and tc ~= tipo then return false end
        tipo = tc
    end
    return true, dentro
end

-- v0.13: itens que representam artefatos do mod ({item_id = id do artefato}); relido a cada quadro do jogo
local cache_art, cache_quadro
local function artefato_do_item(it)
    local q = df.global.world.frame_counter
    if cache_quadro ~= q then
        cache_art, cache_quadro = {}, q
        for id, item_id in pairs(ler_dados(CHAVE_ARTEFATOS, {}) or {}) do cache_art[tonumber(item_id) or -1] = id end
    end
    return cache_art[it.id]
end

local function item_comerciavel(it)
    local f = it.flags
    if f.in_inventory or f.in_building then return false end
    if artefato_do_item(it) then return false end      -- artefato não é mercadoria (só muda de mãos pela guerra)
    if not livre(it) then return false end
    local tipo = df.item_type[it:getType()]
    if not TIPOS_COMERCIO[tipo] then return false end
    if f.container then return (conteudo_comerciavel(it)) end
    -- comida dentro de um recipiente vai com o recipiente (não sozinha)
    if TIPOS_COMIDA[tipo] and dfhack.items.getContainer(it) then return false end
    return true
end

-- identificação do item igual em todos os computadores (tokens, não índices).
-- Recipiente com conteúdo: conteudo = {itens}; a chave é a do conteúdo + '@' + tipo do recipiente
local function serializar(it)
    local t = it:getType()
    local tipo = df.item_type[t]
    local def = dfhack.items.getSubtypeDef(t, it:getSubtype())
    local mi = dfhack.matinfo.decode(it)
    local material = mi and mi:getToken() or '?'
    local subtipo = def and def.id or nil
    local s = {
        chave = tipo .. ':' .. (subtipo or '') .. ':' .. material,
        tipo = tipo, subtipo = subtipo, material = material,
        pilha = it:getStackSize(), qualidade = it:getQuality(),
        valor = dfhack.items.getValue(it),
    }
    if it.flags.container then
        local dentro = dfhack.items.getContainedItems(it)
        if #dentro > 0 then
            s.conteudo = {}
            for _, c in ipairs(dentro) do
                local sc = serializar(c)
                s.conteudo[#s.conteudo + 1] = sc
                s.valor = s.valor + sc.valor
            end
            s.chave = s.conteudo[1].chave .. '@' .. tipo
        end
    end
    return s
end

local function descricao(it)
    -- v0.13 (LOC-09): itens do mod com o nome do catálogo, no idioma do jogador
    local s = {tipo = df.item_type[it:getType()]}
    local def = dfhack.items.getSubtypeDef(it:getType(), it:getSubtype())
    local mi = dfhack.matinfo.decode(it)
    s.subtipo, s.material = def and def.id or nil, mi and mi:getToken() or nil
    s.artefato = artefato_do_item(it)
    local msg = reqscript('internal/terra-media/itens').nome_item(s)
    if msg then
        return reqscript('internal/terra-media/texto').t(reqscript('internal/terra-media/idioma').ler(msg))
    end
    -- já na fonte do DF; tira os espaços que o DF deixa no lugar do material/qualidade vazios
    local d = dfhack.items.getReadableDescription(it) or ''
    return (d:gsub('^%s+', ''):gsub('%(%s+', '('):gsub('%s%s+', ' '))
end

-- grupos de mercadorias disponíveis: {{chave, nome (fonte do DF), quantidade, valor, pilhas}} (mais valiosos
-- primeiro). pilhas = soma do tamanho das pilhas (v0.16: a sala confere a carga com isso)
function listar_mercadorias()
    local grupos, lista = {}, {}
    for _, it in ipairs(df.global.world.items.other.IN_PLAY) do
        if item_comerciavel(it) then
            local s = serializar(it)
            local g = grupos[s.chave]
            if not g then
                g = {chave = s.chave, nome = descricao(it), quantidade = 0, valor = 0, pilhas = 0}
                grupos[s.chave] = g
                lista[#lista + 1] = g
            end
            g.quantidade = g.quantidade + 1
            g.valor = g.valor + s.valor
            g.pilhas = g.pilhas + (s.pilha or 1)
        end
    end
    table.sort(lista, function(a, b) return a.valor > b.valor end)
    return lista
end

-- retira da fortaleza `quantidade` itens de cada chave e devolve os itens serializados.
-- selecao = {{chave, quantidade}}; nome_utf8(desc) converte o nome para UTF-8 (rede)
function retirar_mercadorias(selecao, nome_utf8)
    local quer = {}
    for _, l in ipairs(selecao) do quer[l.chave] = (quer[l.chave] or 0) + l.quantidade end
    local escolhidos = {}
    for _, it in ipairs(df.global.world.items.other.IN_PLAY) do
        if item_comerciavel(it) then
            local s = serializar(it)
            if (quer[s.chave] or 0) > 0 then
                quer[s.chave] = quer[s.chave] - 1
                s.nome = nome_utf8 and nome_utf8(descricao(it)) or nil
                escolhidos[#escolhidos + 1] = {item = it, dados = s}
            end
        end
    end
    for _, falta in pairs(quer) do
        if falta > 0 then return nil, reqscript('internal/terra-media/idioma').M('erro.faltam_itens') end
    end
    local itens = {}
    for _, e in ipairs(escolhidos) do
        for _, c in ipairs(dfhack.items.getContainedItems(e.item)) do dfhack.items.remove(c) end
        dfhack.items.remove(e.item)
        itens[#itens + 1] = e.dados
    end
    return itens
end

-- quantos itens comerciáveis existem de cada chave
function contar_mercadorias()
    local c = {}
    for _, g in ipairs(listar_mercadorias()) do c[g.chave] = g.quantidade end
    return c
end

-- onde as caravanas descarregam: o depósito de comércio, ou perto de um cidadão
local function local_descarga()
    for _, b in ipairs(df.global.world.buildings.other.TRADE_DEPOT or {}) do
        return xyz2pos(b.centerx, b.centery, b.z)
    end
    local u = dfhack.units.getCitizens(true)[1]
    return u and xyz2pos(dfhack.units.getPosition(u)) or nil
end

-- materiais de reserva quando o do item não existe neste mundo (ex.: árvore que não há nos RAWs)
local MATERIAL_RESERVA = {
    ['PLANT:OAK:WOOD'] = {'PLANT:WILLOW:WOOD', 'PLANT:PINE:WOOD', 'PLANT:BIRCH:WOOD'},
    ['INORGANIC:MITHRIL'] = {'INORGANIC:SILVER'},
    ['INORGANIC:TM_FERRO_NEGRO'] = {'INORGANIC:STEEL', 'INORGANIC:IRON'},
    ['INORGANIC:TM_PRATA_FINA'] = {'INORGANIC:SILVER'},
    ['INORGANIC:TM_MITHRIL_NATIVO'] = {'INORGANIC:NATIVE_SILVER'},
    ['INORGANIC:DIAMOND_CLEAR'] = {'INORGANIC:DIAMOND_LY', 'INORGANIC:CLEAR_GLASS'},
    ['GLASS_CRYSTAL'] = {'GLASS_CLEAR', 'GLASS_GREEN'},
    ['INORGANIC:AMETHYST'] = {'INORGANIC:CLEAR_GLASS', 'INORGANIC:ONYX'},
}

local function achar_material(token)
    local mi = dfhack.matinfo.find(token)
    if mi then return mi end
    for _, alt in ipairs(MATERIAL_RESERVA[token] or {}) do
        mi = dfhack.matinfo.find(alt)
        if mi then return mi end
    end
end

-- cria UM item (e o conteúdo, se for recipiente); devolve o item ou nil
local function criar_um(u, s, pos)
    local t = df.item_type[s.tipo]
    local sub = s.subtipo and dfhack.items.findSubtype(s.tipo .. ':' .. s.subtipo) or -1
    if s.subtipo and sub < 0 then
        -- item do mod num mundo sem os RAWs dele: o equivalente do DF
        local e = reqscript('internal/terra-media/itens').equipamento_do_sub(s.subtipo)
        sub = e and dfhack.items.findSubtype(s.tipo .. ':' .. e.reserva) or -1
        if sub < 0 then return nil end
    end
    local mi = achar_material(s.material)
    if not t or not mi then return nil end
    local novo = (dfhack.items.createItem(u, t, sub, mi.type, mi.index) or {})[1]
    if not novo then return nil end
    if s.pilha and s.pilha > 1 then novo.stack_size = s.pilha end
    if s.qualidade and s.qualidade > 0 then pcall(function() novo.quality = s.qualidade end) end
    if pos then dfhack.items.moveToGround(novo, pos) end
    for _, c in ipairs(s.conteudo or {}) do
        local dentro = criar_um(u, c, pos)
        if dentro then dfhack.items.moveToContainer(dentro, novo) end
    end
    return novo
end

CHAVE_ARTEFATOS = 'terra-media/artefatos'

-- cria na fortaleza os itens de uma caravana; retorna quantos foram criados.
-- v0.13: a peça de um artefato do mod (s.artefato) fica registrada no save para poder sair depois
function criar_itens(itens)
    local u = dfhack.units.getCitizens(true)[1]
    if not u then return 0 end
    local pos = local_descarga()
    local n = 0
    for _, s in ipairs(itens) do
        local ok, novo = pcall(criar_um, u, s, pos)
        if ok and novo and s.artefato then
            cache_quadro = nil
            local reg = ler_dados(CHAVE_ARTEFATOS, {}) or {}
            reg[tostring(s.artefato)] = novo.id
            salvar_dados(CHAVE_ARTEFATOS, reg)
        end
        if ok and novo then n = n + 1
        else dfhack.printerr('terra-media: falha ao criar item ' .. tostring(s.chave) .. ' ' .. tostring(novo)) end
    end
    return n
end

-- tira da fortaleza a peça de um artefato do mod (perdido no saque). Retorna true se achou
function remover_artefato(id)
    local reg = ler_dados(CHAVE_ARTEFATOS, {}) or {}
    local item_id = reg[tostring(id)]
    reg[tostring(id)] = nil
    salvar_dados(CHAVE_ARTEFATOS, reg)
    cache_quadro = nil
    local it = item_id and df.item.find(item_id)
    if not it then return false end
    local dono = dfhack.items.getHolderUnit(it)
    if dono then pcall(dfhack.items.moveToGround, it, xyz2pos(dfhack.units.getPosition(dono))) end
    dfhack.items.remove(it)
    return true
end

-- artefatos do mod presentes na fortaleza: {id_artefato = id do item}
function artefatos_na_fortaleza()
    local l = {}
    for id, item_id in pairs(ler_dados(CHAVE_ARTEFATOS, {}) or {}) do
        if df.item.find(item_id) then l[id] = item_id end
    end
    return l
end

-------------------------------------------------------------------------------
-- Início direto (v0.8): leitura das telas do DF e ações do condutor
-- O teclado simulado é ignorado nas telas novas do DF; o clique simulado funciona (P-01): posicionamos o mouse
-- lógico (células + pixels) e mandamos '_MOUSE_L' no MESMO comando (a cada quadro o DF relê o mouse real).
-------------------------------------------------------------------------------

local function tela_df() return dfhack.gui.getDFViewscreen(true) end

-- pixels por célula da janela atual (o clique precisa das duas coordenadas)
local function pixels_por_celula()
    local g = df.global.gps
    local w = (g.screen_pixel_x and g.screen_pixel_x > 0) and g.screen_pixel_x // math.max(1, g.dimx) or 10
    local h = (g.screen_pixel_y and g.screen_pixel_y > 0) and g.screen_pixel_y // math.max(1, g.dimy) or 16
    return w, h
end

function clicar(x, y)
    local g = df.global.gps
    local pw, ph = pixels_por_celula()
    g.mouse_x, g.mouse_y = x, y
    g.precise_mouse_x, g.precise_mouse_y = x * pw + pw // 2, y * ph + ph // 2
    require('gui').simulateInput(tela_df(), '_MOUSE_L')
end

-- aviso de ajuda do DF ("Bem-vindo", "Por sua conta agora!") aberto por cima da tela
local function aviso_aberto()
    local ok, v = pcall(function() return df.global.game.main_interface.help.open end)
    return ok and v or false
end

function fechar_aviso()
    pcall(function() df.global.game.main_interface.help.open = false end)
end

local function civs_tm()
    local res = {}
    for _, e in ipairs(df.global.world.entities.all) do
        if e.type == df.historical_entity_type.Civilization and e.entity_raw then
            local cod = e.entity_raw.code
            if cod:find('^TM_') then res[cod] = e.id end
        end
    end
    return res
end

-- descreve a tela atual do DF como tabela simples (o condutor decide em cima disto)
function ler_tela()
    local v = tela_df()
    local g = df.global.gps
    local t = {dimx = g.dimx, dimy = g.dimy, aviso = aviso_aberto()}
    if jogo_carregado() then
        t.tipo = 'fortaleza'
        local civ = df.historical_entity.find(df.global.plotinfo.civ_id)
        t.civ = civ and civ.entity_raw.code or nil
        t.pasta = df.global.world.cur_savegame.save_dir
    elseif df.viewscreen_titlest:is_instance(v) then
        t.tipo, t.modo, t.menu, t.mundos = 'titulo', v.mode, {}, {}
        for _, x in ipairs(v.menu_line_id) do t.menu[#t.menu + 1] = df.main_choice_type[x] end
        for _, r in ipairs(v.region_choice) do t.mundos[#t.mundos + 1] = r.filename_noext end
    elseif df.viewscreen_new_regionst:is_instance(v) then
        t.tipo = 'novo_mundo'
        t.mod_ativo = false
        for _, m in ipairs(v.object_load_order_id) do if m.value == 'terra_media' then t.mod_ativo = true end end
        t.mod_disponivel = t.mod_ativo
        for _, m in ipairs(v.available_id) do if m.value == 'terra_media' then t.mod_disponivel = true end end
        t.carregando = v.raw_load
        -- o gerador pergunta o que fazer quando rejeitaria o mundo (ex.: "civilização agrícola sem colheitas")
        t.rejeicao = (tonumber(v.reject_dialogue) or 0) ~= 0 or v.reject_dialogue == true
        local w = df.global.world
        t.estado_geracao = w.worldgen_status.state
        t.pronto = not v.raw_load and w.worldgen_status.state == 10 and w.world_data ~= nil
            and (w.world_data.world_width or 0) > 0
        if t.pronto then
            t.civs = civs_tm()
            t.pasta = w.cur_savegame.save_dir
        end
        t.detalhado = v.doing_params == 1 or v.doing_params == true
        local wp = w.worldgen.worldgen_parms
        t.dim_gerando = (not v.raw_load and (t.estado_geracao or 0) > 0) and wp.dim_x or nil
    elseif df.viewscreen_choose_game_typest:is_instance(v) then
        t.tipo, t.tipos = 'tipo_jogo', {}
        for _, x in ipairs(v.gametypes) do t.tipos[#t.tipos + 1] = df.game_type[x] or tostring(x) end
    elseif df.viewscreen_choose_start_sitest:is_instance(v) then
        t.tipo = 'local'
        t.escolhendo_civ, t.escolhendo_embarque = v.choosing_civilization, v.choosing_embark
        t.civ_atual = df.global.plotinfo.civ_id
        t.civs = {}
        for _, e in ipairs(v.start_civ) do t.civs[#t.civs + 1] = {id = e.id, codigo = e.entity_raw.code} end
        local l = v.location
        t.quadrado = {x = l.region_pos.x, y = l.region_pos.y}
        t.retangulo = {x1 = l.embark_pos_min.x, y1 = l.embark_pos_min.y, x2 = l.embark_pos_max.x, y2 = l.embark_pos_max.y}
        t.pasta = df.global.world.cur_savegame.save_dir
    elseif df.viewscreen_setupdwarfgamest:is_instance(v) then
        t.tipo = 'preparacao'
        t.expedicao = #v.s_unit
    elseif df.viewscreen_adopt_regionst:is_instance(v) then
        t.tipo = 'carregando'
    else
        t.tipo = 'outra'
        t.nome = tostring(v._type)
    end
    return t
end

-- ações que não são clique ------------------------------------------------------

-- ativa o mod na lista de mods da tela "Criar novo mundo" (mesma lógica do gui/mod-manager)
function ativar_mod_novo_mundo(id)
    local s = tela_df()
    if not df.viewscreen_new_regionst:is_instance(s) then return false end
    for _, v in ipairs(s.object_load_order_id) do if v.value == id then return true end end
    local campos = {'id', 'numeric_version', 'earliest_compat_numeric_version', 'src_dir', 'name',
                    'displayed_version', 'mod_header'}
    for i, v in ipairs(s.available_id) do
        if v.value == id then
            for _, c in ipairs(campos) do
                local x = s['available_' .. c][i]
                s['object_load_order_' .. c]:insert('#', type(x) == 'userdata' and x:new() or x)
            end
            for _, c in ipairs(campos) do s['available_' .. c]:erase(i) end
            return true
        end
    end
    return false
end

-- Parâmetros do mundo da Terra-média (modo detalhado). Ao carregar os RAWs o DF copia o preset SELECIONADO
-- para os parâmetros do gerador, então escrevemos no preset 0 (o selecionado ao abrir a tela) — só na memória,
-- nada é gravado em prefs/ — e devolvemos o original quando a geração começa (restaurar_preset).
-- cfg = {dim = 65, anos = 50, minimos = {Mountains = {quadrados, regioes}, ...}, maligno = {quadrados, regioes}}
local PRESET_ORIGINAL = nil

function preparar_parametros_mundo(cfg)
    local s = tela_df()
    if not df.viewscreen_new_regionst:is_instance(s) or #s.worldgen_presets == 0 then return false end
    -- base: preset do DF com esse tamanho; entre "ilha" e "região", a região (menos exigência de oceano na borda)
    local base
    for _, pr in ipairs(s.worldgen_presets) do
        if pr.dim_x == cfg.dim and (not base or pr.complete_ocean_edge_min < base.complete_ocean_edge_min) then
            base = pr
        end
    end
    if not base then return false end
    local alvo = s.worldgen_presets[0]
    if not PRESET_ORIGINAL then
        PRESET_ORIGINAL = df.worldgen_parms:new()
        PRESET_ORIGINAL:assign(alvo)
    end
    if base ~= alvo then alvo:assign(base) end
    alvo.end_year = cfg.anos
    alvo.playable_civilization_required = 1
    -- vagas de civilização: os povos originais do DF também disputam (num mundo de 10 vagas sobraram 3 reinos)
    if cfg.civilizacoes then alvo.total_civ_number = math.max(alvo.total_civ_number, cfg.civilizacoes) end
    for tipo, m in pairs(cfg.minimos or {}) do
        local i = df.world_region_type[tipo]
        alvo.region_counts[0][i] = math.max(alvo.region_counts[0][i], m[1])
        alvo.region_counts[1][i] = math.max(alvo.region_counts[1][i], m[2])
    end
    if cfg.maligno then
        alvo.evil_sq_counts_0 = math.max(alvo.evil_sq_counts_0, cfg.maligno[1])
        alvo.evil_sq_counts_1 = math.max(alvo.evil_sq_counts_1, cfg.maligno[2])
    end
    return true
end

function restaurar_preset()
    local s = tela_df()
    if PRESET_ORIGINAL and df.viewscreen_new_regionst:is_instance(s) and #s.worldgen_presets > 0 then
        s.worldgen_presets[0]:assign(PRESET_ORIGINAL)
    end
    if PRESET_ORIGINAL then PRESET_ORIGINAL:delete() end
    PRESET_ORIGINAL = nil
end

-- tela de título: volta do submenu (lista de mundos) para o menu principal
function titulo_menu_principal()
    local s = tela_df()
    if df.viewscreen_titlest:is_instance(s) then s.mode = 0 end
end

-- tela de embarque: retângulo de embarque em coordenadas ABSOLUTAS (16 por quadrado de região).
-- Vale o que estiver gravado na hora do clique no mapa (testado: o clique só confirma)
function definir_retangulo_embarque(x1, y1, x2, y2)
    local s = tela_embarque()
    if not s then return false end
    local l = s.location
    l.embark_pos_min.x, l.embark_pos_min.y = x1, y1
    l.embark_pos_max.x, l.embark_pos_max.y = x2, y2
    return true
end

-- pasta do mundo carregado (ou recém-gerado)
function pasta_mundo_atual()
    local ok, p = pcall(function() return df.global.world.cur_savegame.save_dir end)
    return ok and p ~= '' and p or nil
end

-- retira o excesso de itens de alguns tipos (ex.: {THREAD = 30}); devolve quantos itens foram retirados
function limitar_itens(limites)
    local contagem, retirar = {}, {}
    for _, it in ipairs(df.global.world.items.other.IN_PLAY) do
        local tipo = df.item_type[it:getType()]
        local lim = limites[tipo]
        if lim and not it.flags.in_inventory and not it.flags.in_building then
            local n = (contagem[tipo] or 0) + it:getStackSize()
            contagem[tipo] = n
            if n > lim then retirar[#retirar + 1] = it end
        end
    end
    for _, it in ipairs(retirar) do dfhack.items.remove(it) end
    return #retirar
end

-- posição da fortaleza no mundo: quadrado de região e tamanho do mundo
function local_fortaleza()
    local m, wd = df.global.world.map, df.global.world.world_data
    if not jogo_carregado() or not wd then return nil end
    return {x = m.region_x // 16, y = m.region_y // 16, largura = wd.world_width, altura = wd.world_height}
end

-- contagem dos itens essenciais da expedição (reinos.ESSENCIAIS): unidades de bebida, de sementes e picaretas
function contar_essenciais()
    local c = {DRINK = 0, SEEDS = 0, PICK = 0}
    local pick = dfhack.items.findSubtype('WEAPON:ITEM_WEAPON_PICK')
    for _, it in ipairs(df.global.world.items.other.IN_PLAY) do
        local tipo = df.item_type[it:getType()]
        if tipo == 'DRINK' or tipo == 'SEEDS' then
            c[tipo] = c[tipo] + it:getStackSize()
        elseif tipo == 'WEAPON' and it:getSubtype() == pick then
            c.PICK = c.PICK + 1
        end
    end
    return c
end

-- apaga um mundo que o próprio mod acabou de gerar e descartou (faltava um reino). Por segurança só apaga
-- uma pasta direta de save/ que tem world.dat e NÃO tem world.sav (ou seja, nenhuma fortaleza foi salva nela)
function apagar_mundo_gerado(pasta)
    if type(pasta) ~= 'string' or pasta == '' or pasta:find('[/\\]') or pasta:find('%.%.') then return false end
    local dir = pasta_saves() .. pasta
    if not dfhack.filesystem.isdir(dir) or not dfhack.filesystem.isfile(dir .. '/world.dat')
            or dfhack.filesystem.exists(dir .. '/world.sav') then
        return false
    end
    for _, nome in ipairs(dfhack.filesystem.listdir(dir) or {}) do
        local f = dir .. '/' .. nome
        if nome ~= '.' and nome ~= '..' then
            if dfhack.filesystem.isdir(f) then return false end    -- nada de subpastas num mundo recém-gerado
            os.remove(f)
        end
    end
    return dfhack.filesystem.rmdir(dir)
end

-------------------------------------------------------------------------------
-- Guerra (v0.9): soldados saem do mapa com o equipamento e voltam depois; baixas reais.
-- Saída: a unidade fica inativa, fora da lista ativa e fora do mapa (como quem está em missão). Ela continua
-- cidadã (esquadrão, família, cargos) e o DF não a processa. Volta: lista ativa + posição no ponto de descarga.
-- Testado no DF 53.10 (2026-11-27): o jogo segue normal com a unidade fora e ela volta andando com os itens.
-- Sair "a pé" pela borda (flags de visitante) NÃO serve: o DF devolve o cidadão pelo outro lado do mapa.
-------------------------------------------------------------------------------

local HABILIDADES_COMBATE = {'AXE', 'SWORD', 'MACE', 'HAMMER', 'SPEAR', 'DAGGER', 'PIKE', 'WHIP', 'CROSSBOW', 'BOW',
                             'BLOWGUN', 'WRESTLING', 'STRIKING', 'KICKING', 'MELEE_COMBAT', 'RANGED_COMBAT'}
local PECAS_ARMADURA = {ARMOR = true, HELM = true, PANTS = true, GLOVES = true, SHOES = true, SHIELD = true}

local function na_lista_ativa(u)
    for _, a in ipairs(df.global.world.units.active) do if a == u then return true end end
    return false
end

-- peça de equipamento como dado ({tipo, sub, mat, modo, pilha, qualidade}): o soldado aparece igual no DF do
-- defensor (v0.12)
local function peca_kit(it, modo)
    local def = dfhack.items.getSubtypeDef(it:getType(), it:getSubtype())
    local mi = dfhack.matinfo.decode(it)
    if not mi then return nil end
    return {tipo = df.item_type[it:getType()], sub = def and def.id or nil, mat = mi:getToken(), modo = modo,
            pilha = it:getStackSize(), qualidade = it:getQuality()}
end

-- dados de combate de um cidadão (para guerra.forca_soldado)
local function dados_combate(u)
    local hab, hab_token = 0, nil
    for _, nome_hab in ipairs(HABILIDADES_COMBATE) do
        local s = df.job_skill[nome_hab]
        if s then
            local v = dfhack.units.getEffectiveSkill(u, s) or 0
            if v > hab then hab, hab_token = v, nome_hab end
        end
    end
    local arma, armadura = false, 0
    local kit = {}
    for _, inv in ipairs(u.inventory) do
        local tipo = df.item_type[inv.item:getType()]
        local modo = (inv.mode == df.inv_item_role_type.Weapon and (tipo == 'WEAPON' or tipo == 'SHIELD')) and 'arma'
                     or (inv.mode == df.inv_item_role_type.Worn and PECAS_ARMADURA[tipo]) and 'veste' or nil
        if modo and #kit < 10 then kit[#kit + 1] = peca_kit(inv.item, modo) end
        if tipo == 'QUIVER' then
            for _, ref in ipairs(inv.item.general_refs) do
                local dentro = df.general_ref_contains_itemst:is_instance(ref) and df.item.find(ref.item_id)
                if dentro and df.item_type[dentro:getType()] == 'AMMO' and #kit < 10 then
                    kit[#kit + 1] = peca_kit(dentro, 'municao')
                end
            end
        end
        if inv.mode == df.inv_item_role_type.Weapon and tipo == 'WEAPON' then arma = true end
        if inv.mode == df.inv_item_role_type.Worn and PECAS_ARMADURA[tipo] then
            local def = dfhack.items.getSubtypeDef(inv.item:getType(), inv.item:getSubtype())
            if not ARMADURA_COM_NIVEL[tipo] or (def and def.armorlevel > 0) then armadura = armadura + 1 end
        end
        if inv.mode == df.inv_item_role_type.Weapon and tipo == 'SHIELD' then armadura = armadura + 1 end
    end
    return {habilidade = hab, arma = arma, armadura = armadura, ferido = #u.body.wounds > 0, kit = kit,
            hab = hab_token and {token = hab_token, nivel = hab} or nil}
end

-- adultos no mapa (a fortaleza não pode ficar vazia: sem ninguém no mapa o DF para o tempo)
function adultos_no_mapa()
    local n = 0
    for _, u in ipairs(dfhack.units.getCitizens(true)) do
        if dfhack.units.isAdult(u) and not dfhack.units.isDead(u) and na_lista_ativa(u) then n = n + 1 end
    end
    return n
end

-- adultos da fortaleza que podem marchar: soldados de esquadrão primeiro
function listar_soldados()
    local lista = {}
    for _, u in ipairs(dfhack.units.getCitizens(true)) do
        if dfhack.units.isAdult(u) and not dfhack.units.isDead(u) and na_lista_ativa(u) then
            local d = dados_combate(u)
            d.id = u.id
            d.nome = dfhack.units.getReadableName(u)
            d.esquadrao = u.military.squad_id ~= -1
            lista[#lista + 1] = d
        end
    end
    table.sort(lista, function(a, b)
        if a.esquadrao ~= b.esquadrao then return a.esquadrao end
        return a.id < b.id
    end)
    return lista
end

CHAVE_PONTO_RETORNO = 'terra-media/ponto-retorno'

-- onde os soldados reaparecem: depósito/cidadão no mapa ou, se não houver ninguém, onde eles saíram
local function ponto_retorno()
    local pos = local_descarga()
    if pos then return pos end
    local p = ler_dados(CHAVE_PONTO_RETORNO, nil)
    if p and p.x then return xyz2pos(p.x, p.y, p.z) end
    for _, u in ipairs(df.global.world.units.active) do   -- último recurso: qualquer criatura no mapa
        if u.pos.x >= 0 and not dfhack.units.isDead(u) then return xyz2pos(u.pos.x, u.pos.y, u.pos.z) end
    end
end

-- tira as unidades do mapa (elas levam o que carregam). Retorna os ids que saíram
function tirar_unidades(ids)
    local sairam = {}
    local primeira = ids and ids[1] and df.unit.find(ids[1])
    if primeira and primeira.pos.x >= 0 then
        salvar_dados(CHAVE_PONTO_RETORNO, {x = primeira.pos.x, y = primeira.pos.y, z = primeira.pos.z})
    end
    for _, id in ipairs(ids or {}) do
        local u = df.unit.find(id)
        if u and not dfhack.units.isDead(u) and na_lista_ativa(u) then
            local job = u.job.current_job
            if job then pcall(dfhack.job.removeWorker, job, 0) end
            u.following = nil
            local bloco = dfhack.maps.getTileBlock(u.pos)
            if bloco then
                local oc = bloco.occupancy[u.pos.x % 16][u.pos.y % 16]
                oc.unit, oc.unit_grounded = false, false
            end
            u.flags1.inactive = true
            for i = #df.global.world.units.active - 1, 0, -1 do
                if df.global.world.units.active[i] == u then df.global.world.units.active:erase(i) end
            end
            u.pos.x, u.pos.y, u.pos.z = -30000, -30000, -30000
            sairam[#sairam + 1] = id
        end
    end
    return sairam
end

-- devolve unidades que estavam fora do mapa; morto = true: voltam como corpo (baixa real no DF)
function devolver_unidades(ids, morto, sem_itens)
    local pos = ponto_retorno()
    local n = 0
    if not pos then return 0 end
    for _, id in ipairs(ids or {}) do
        local u = df.unit.find(id)
        if u and u.flags1.inactive and not dfhack.units.isDead(u) then
            u.flags1.inactive = false
            u.flags1.move_state = true
            u.flags1.can_swap = true
            if not na_lista_ativa(u) then df.global.world.units.active:insert('#', u) end
            u.pos.x, u.pos.y, u.pos.z = pos.x, pos.y, pos.z
            u.path.dest.x = -30000
            u.path.path.x:resize(0); u.path.path.y:resize(0); u.path.path.z:resize(0)
            dfhack.units.teleport(u, pos)
            if sem_itens then
                -- v0.12: caiu na batalha dentro do DF do inimigo — o equipamento ficou lá
                local itens = {}
                for _, inv in ipairs(u.inventory) do itens[#itens + 1] = inv.item end
                for _, it in ipairs(itens) do pcall(dfhack.items.remove, it) end
            end
            if morto then u.body.blood_count = 0 end
            n = n + 1
        end
    end
    return n
end

-- baixas na defesa: morrem `n` cidadãos adultos no mapa, soldados de esquadrão primeiro. Retorna quantos
function matar_defensores(n)
    local soldados, outros = {}, {}
    for _, u in ipairs(dfhack.units.getCitizens(true)) do
        if dfhack.units.isAdult(u) and not dfhack.units.isDead(u) and na_lista_ativa(u) then
            table.insert(u.military.squad_id ~= -1 and soldados or outros, u)
        end
    end
    local k = 0
    for _, grupo in ipairs({soldados, outros}) do
        while k < n and #grupo > 0 do
            local u = table.remove(grupo, math.random(#grupo))
            u.body.blood_count = 0
            k = k + 1
        end
    end
    return k
end

-- retira comida e bebida da fortaleza para a marcha (unidades = tamanho da pilha, como no censo).
-- Bebida sai do barril (o barril fica). Retorna {alimentos, bebida} retirados de fato
local CAT_SUPRIMENTO = {FOOD = 'alimentos', MEAT = 'alimentos', FISH = 'alimentos', CHEESE = 'alimentos',
                        EGG = 'alimentos', PLANT = 'alimentos', PLANT_GROWTH = 'alimentos', DRINK = 'bebida'}
function retirar_suprimentos(quer)
    local falta = {alimentos = math.ceil(quer.alimentos or 0), bebida = math.ceil(quer.bebida or 0)}
    local tirou = {alimentos = 0, bebida = 0}
    local remover = {}
    for _, it in ipairs(df.global.world.items.other.IN_PLAY) do
        local cat = CAT_SUPRIMENTO[df.item_type[it:getType()]]
        -- bebida e parte da comida ficam em barris (o DF marca o conteúdo como in_inventory): vale o que está em
        -- recipiente; o que alguém carrega nas mãos fica
        if cat and falta[cat] > 0 and item_disponivel(it)
                and not (it.flags.in_inventory and dfhack.items.getHolderUnit(it)) then
            local q = it:getStackSize()
            if q <= falta[cat] then
                remover[#remover + 1] = it
                falta[cat], tirou[cat] = falta[cat] - q, tirou[cat] + q
            else
                it.stack_size = q - falta[cat]
                tirou[cat], falta[cat] = tirou[cat] + falta[cat], 0
            end
        end
    end
    for _, it in ipairs(remover) do dfhack.items.remove(it) end
    return tirou
end

-------------------------------------------------------------------------------
-- Povos e eventos (v0.10): humor dos cidadãos, doença, perdas, migrantes, camas e árvores derrubadas
-------------------------------------------------------------------------------

local function cidadaos_vivos()
    local l = {}
    for _, u in ipairs(dfhack.units.getCitizens(true)) do
        if not dfhack.units.isDead(u) and na_lista_ativa(u) then l[#l + 1] = u end
    end
    return l
end

-- `fracao` dos cidadãos, sorteados
local function sortear_cidadaos(fracao)
    local l = cidadaos_vivos()
    local n = math.max(0, math.min(#l, math.ceil(#l * math.max(0, math.min(1, fracao or 1)))))
    for i = #l, 2, -1 do local j = math.random(i) l[i], l[j] = l[j], l[i] end
    local s = {}
    for i = 1, n do s[i] = l[i] end
    return s
end

local function personalidade(u)
    local alma = u.status and u.status.current_soul
    return alma and alma.personality or nil
end

-- estresse médio dos cidadãos (positivo = infelizes); nil sem ninguém
function estresse_medio()
    local soma, n = 0, 0
    for _, u in ipairs(cidadaos_vivos()) do
        local p = personalidade(u)
        if p then soma, n = soma + p.stress, n + 1 end
    end
    return n > 0 and math.floor(soma / n) or nil
end

-- muda o humor de `fracao` dos cidadãos: estresse (positivo piora) e, se o DF tiver o pensamento/emoção
-- pedidos (tokens de df.unit_thought_type / df.emotion_type), um pensamento visível na ficha. Retorna quantos
function afetar_humor(estresse, pensamento, emocao, fracao)
    local th = pensamento and df.unit_thought_type[pensamento]
    local em = emocao and df.emotion_type[emocao]
    local add
    if th and em then
        local ok, m = pcall(reqscript, 'add-thought')
        add = ok and m.addEmotionToUnit or nil
    end
    local n = 0
    for _, u in ipairs(sortear_cidadaos(fracao)) do
        local p = personalidade(u)
        if p then
            if add then pcall(add, u, th, em, 0, 5, -1) end
            p.stress = math.max(-1000000, math.min(1000000, p.stress + math.floor(estresse or 0)))
            n = n + 1
        end
    end
    return n
end

-- síndrome da doença do mod (classe TM_DOENCA no RAW inorganic_terra_media.txt); nil em mundos antigos
local function sindrome_doenca()
    for _, syn in ipairs(df.global.world.raws.mat_table.syndromes.all) do
        for _, c in ipairs(syn.syn_class) do
            if c.value == 'TM_DOENCA' then return syn end
        end
    end
end

-- epidemia: `fracao` dos cidadãos adoece (síndrome de verdade; sem ela, cansaço e estresse). Retorna quantos
function adoecer(fracao)
    local syn = sindrome_doenca()
    local util = syn and require('syndrome-util')
    local n = 0
    for _, u in ipairs(sortear_cidadaos(fracao)) do
        local ok = false
        if util then ok = pcall(util.infectWithSyndrome, u, syn, util.ResetPolicy.NewInstance) end
        if not ok then
            pcall(function() u.counters2.exhaustion = math.max(u.counters2.exhaustion, 3000) end)
            local p = personalidade(u)
            if p then p.stress = p.stress + 5000 end
        end
        n = n + 1
    end
    return n
end

-- categorias que um desastre pode destruir (tipos de item do DF)
local TIPOS_PERDA = {
    alimentos = TIPOS_COMIDA,
    madeira = {WOOD = true},
    pedra = {BOULDER = true, BLOCKS = true},
}

-- desastre: destrói a fração `frac` do estoque da categoria (contado em unidades de pilha). Retorna quanto
function perder_itens(cat, frac)
    local tipos = TIPOS_PERDA[cat]
    if not tipos then return 0 end
    local itens, total = {}, 0
    for _, it in ipairs(df.global.world.items.other.IN_PLAY) do
        if tipos[df.item_type[it:getType()]] and item_disponivel(it) and not it.flags.in_building
                and not (it.flags.in_inventory and dfhack.items.getHolderUnit(it)) and not it.flags.artifact then
            itens[#itens + 1] = it
            total = total + it:getStackSize()
        end
    end
    local falta = math.floor(total * math.max(0, math.min(1, frac or 0)) + 0.5)
    local tirou, remover = 0, {}
    for i = #itens, 2, -1 do local j = math.random(i) itens[i], itens[j] = itens[j], itens[i] end
    for _, it in ipairs(itens) do
        if falta <= 0 then break end
        local q = it:getStackSize()
        if q <= falta then
            remover[#remover + 1] = it
            falta, tirou = falta - q, tirou + q
        else
            it.stack_size = q - falta
            tirou, falta = tirou + falta, 0
        end
    end
    for _, it in ipairs(remover) do dfhack.items.remove(it) end
    return tirou
end

-- migração: uma onda de migrantes da civilização do jogador (o próprio DF decide quantos)
function chamar_migrantes()
    local civ = df.historical_entity.find(df.global.plotinfo.civ_id)
    if not civ then return false end
    local ok = pcall(function()
        df.global.timed_events:insert('#', {new = true, type = df.timed_event_type.Migrants,
            season = df.global.cur_season, season_ticks = df.global.cur_season_tick, entity = civ, feature_ind = -1})
    end)
    return ok
end

-- camas prontas (moradia)
function contar_camas()
    local n = 0
    for _, b in ipairs(df.global.world.buildings.other.BED or {}) do
        if b:getBuildStage() >= b:getMaxBuildStage() then n = n + 1 end
    end
    return n
end

-- avisa `fn()` a cada árvore derrubada na fortaleza (trabalho FellTree concluído)
function ouvir_cortes(chave, fn)
    local eventful = require('plugins.eventful')
    eventful.enableEvent(eventful.eventType.JOB_COMPLETED, 10)
    eventful.onJobCompleted[chave] = function(job)
        if job.job_type == df.job_type.FellTree then pcall(fn) end
    end
end

function parar_cortes(chave)
    local ok, eventful = pcall(require, 'plugins.eventful')
    if ok then eventful.onJobCompleted[chave] = nil end
end

-------------------------------------------------------------------------------
-- Tecnologias e estruturas (v0.11)
-------------------------------------------------------------------------------

local tecnologias_mod = reqscript('internal/terra-media/tecnologias')
local censo_mod = reqscript('internal/terra-media/censo')

local function construido(b)
    local ok, pronto = pcall(function() return b:getBuildStage() >= b:getMaxBuildStage() end)
    return ok and pronto
end

-- v0.15 (ART-02, D-45): o DF junta os conjuntos de camadas de uma criatura vindos de vários mods e usa o
-- PRIMEIRO que serve; os do mod (graphics/graphics_terra_media_criaturas.txt) vêm depois dos do DF. Põe os do
-- mod na frente (sem apagar nada: só a ordem do vetor muda) e pede ao DF para redesenhar as unidades.
-- Reconhece os do mod pela paleta (images/tm_*). Idempotente; vale até o mundo ser descarregado.
-- Retorna {DWARF = n, ...} = quantos conjuntos do mod cada povo tem (vazio = jogo sem os gráficos do mod).
POVOS_GRAFICOS = {'DWARF', 'HUMAN', 'ELF', 'GOBLIN'}
function priorizar_graficos()
    local feitos = {}
    local alvo = {}
    for _, id in ipairs(POVOS_GRAFICOS) do alvo[id] = true end
    for _, cr in ipairs(df.global.world.raws.creatures.all) do
        if alvo[cr.creature_id] then
            local v = cr.graphics.graphics_layer_set
            local nossos, outros = {}, {}
            for i = 0, #v - 1 do
                local s, meu = v[i], false
                for _, p in ipairs(s.palette_page) do
                    if tostring(p.filename):find('^images/tm_') then meu = true end
                end
                table.insert(meu and nossos or outros, s)
            end
            if #nossos > 0 then
                local k = 0
                for _, s in ipairs(nossos) do v[k] = s; k = k + 1 end
                for _, s in ipairs(outros) do v[k] = s; k = k + 1 end
                feitos[cr.creature_id] = #nossos
            end
        end
    end
    if next(feitos) then
        for _, u in ipairs(df.global.world.units.all) do
            pcall(function() u.flags4.any_texture_must_be_refreshed = true end)
        end
    end
    return feitos
end

-- estruturas da fortaleza no formato de tecnologias.ESTRUTURAS ({fazenda = n, forja = n, ...}): prédios prontos
function contar_estruturas()
    local c = {}
    local function soma(k) c[k] = (c[k] or 0) + 1 end
    local BT, WT, FT = df.building_type, df.workshop_type, df.furnace_type
    local oficinas = {[WT.Craftsdwarfs] = true, [WT.Masons] = true, [WT.Carpenters] = true}
    for _, b in ipairs(df.global.world.buildings.all) do
        if construido(b) then
            pcall(function()
                local t = b:getType()
                if t == BT.FarmPlot then soma('fazenda')
                elseif t == BT.Workshop then
                    local w = b:getSubtype()
                    if w == WT.MetalsmithsForge or w == WT.MagmaForge then soma('forja')
                    elseif oficinas[w] then soma('oficina')
                    elseif w == WT.Custom then   -- v0.15 (ART-03): a oficina do povo conta como oficina
                        local raw = df.building_def.find(b:getCustomType())
                        if raw and tostring(raw.code):match('^TM_OFICINA_') then soma('oficina') end
                    end
                elseif t == BT.Furnace then
                    local f = b:getSubtype()
                    if f == FT.Smelter or f == FT.MagmaSmelter then soma('fundicao') end
                elseif t == BT.TradeDepot then soma('mercado')
                elseif t == BT.Bookcase then soma('biblioteca')
                elseif t == BT.Weaponrack or t == BT.Armorstand then soma('quartel')
                elseif t == BT.Statue then soma('templo') end
            end)
        end
    end
    local ok, n = pcall(function() return #df.global.world.event.constructions end)
    if not ok then ok, n = pcall(function() return #df.global.world.constructions end) end
    if ok and n >= tecnologias_mod.MURALHA_CONSTRUCOES then c.muralha = 1 end
    return c
end

-- artefatos que são da fortaleza (obras lendárias dos humores estranhos, artefatos de eventos)
function contar_artefatos()
    local n = 0
    for _, it in ipairs(df.global.world.items.other.IN_PLAY) do
        if it.flags.artifact and item_disponivel(it) then n = n + 1 end
    end
    return n
end

-- categoria estratégica de um item do DF (a mesma do censo)
local function categoria_item(it)
    local tipo = df.item_type[it:getType()]
    local d = {tipo = tipo}
    if ARMADURA_COM_NIVEL[tipo] then
        local def = dfhack.items.getSubtypeDef(it:getType(), it:getSubtype())
        d.nivel_armadura = def and def.armorlevel or 0
    end
    if tipo == 'BOULDER' or tipo == 'BAR' or tipo == 'COIN' then
        local mi = dfhack.matinfo.decode(it)
        if mi then
            if mi.inorganic then d.material, d.minerio = mi.inorganic.id, mi.inorganic.flags.METAL_ORE end
            d.metal = mi.material and mi.material.flags.IS_METAL or false
        end
    end
    return censo_mod.categoria_do_item(d)
end

-- paga um custo {cat = q} com itens da fortaleza (unidades = tamanho da pilha, como no censo). Confere antes:
-- se faltar algo, nada sai e volta nil, categoria. Senão retira e devolve os itens serializados (cada um com a
-- categoria do pagamento, para a sala conferir)
function retirar_por_categoria(custo, nome_utf8)
    local cand, tem = {}, {}
    for _, it in ipairs(df.global.world.items.other.IN_PLAY) do
        local f = it.flags
        if item_disponivel(it) and not f.in_building and not f.artifact and not f.in_job and not f.forbid
                and not f.owned and not (f.in_inventory and dfhack.items.getHolderUnit(it)) then
            local cat = categoria_item(it)
            if cat and custo[cat] then
                cand[cat] = cand[cat] or {}
                table.insert(cand[cat], it)
                tem[cat] = (tem[cat] or 0) + it:getStackSize()
            end
        end
    end
    for cat, q in pairs(custo) do
        if (tem[cat] or 0) < q then return nil, cat end
    end
    local itens, remover = {}, {}
    for cat, q in pairs(custo) do
        local falta = q
        for _, it in ipairs(cand[cat] or {}) do
            if falta <= 0 then break end
            local s = serializar(it)
            s.conteudo = nil
            local n = it:getStackSize()
            local tira = math.min(n, falta)
            s.valor = math.floor((s.valor or 0) * tira / math.max(1, n))
            s.pilha, s.cat_pagamento = tira, cat
            if nome_utf8 then s.nome = nome_utf8(descricao(it)) end
            if tira >= n then remover[#remover + 1] = it else it.stack_size = n - tira end
            falta = falta - tira
            itens[#itens + 1] = s
        end
    end
    for _, it in ipairs(remover) do dfhack.items.remove(it) end
    return itens
end

-- receitas da entidade do jogador (P-04): tira da lista de reações das oficinas as bloqueadas ({codigo = true}) e
-- devolve as liberadas. A lista original vem do RAW e fica guardada por mundo + entidade (a mudança vive só na
-- memória: o DF recarrega os RAWs ao abrir o save). Retorna quantas ficaram bloqueadas
function definir_receitas(bloqueadas)
    local civ = df.historical_entity.find(df.global.plotinfo.civ_id)
    if not (civ and civ.entity_raw) then return 0 end
    local raw = civ.entity_raw
    local lista = raw.workshops.permitted_reaction_id
    local guardadas = package.loaded['terra-media/receitas-base'] or {}
    package.loaded['terra-media/receitas-base'] = guardadas
    local chave = tostring(id_mundo()) .. ':' .. tostring(raw.code)
    if not guardadas[chave] then
        local b = {}
        for i = 0, #lista - 1 do b[#b + 1] = lista[i] end
        guardadas[chave] = b
    end
    local reacoes = df.global.world.raws.reactions.reactions
    local nova, n = {}, 0
    for _, id in ipairs(guardadas[chave]) do
        local r = reacoes[id]
        if r and (bloqueadas or {})[r.code] then n = n + 1 else nova[#nova + 1] = id end
    end
    lista:resize(0)
    for _, id in ipairs(nova) do lista:insert('#', id) end
    return n
end

-- reações que a entidade do jogador permite agora (para testes e para a tela)
function receitas_permitidas()
    local civ = df.historical_entity.find(df.global.plotinfo.civ_id)
    local l = {}
    if not (civ and civ.entity_raw) then return l end
    local reacoes = df.global.world.raws.reactions.reactions
    for _, id in ipairs(civ.entity_raw.workshops.permitted_reaction_id) do
        local r = reacoes[id]
        if r then l[r.code] = true end
    end
    return l
end

local HABILIDADES_GRUPO = {
    mineiros = {'MINING'},
    metalurgicos = {'SMELT', 'FORGE_WEAPON', 'FORGE_ARMOR', 'FORGE_FURNITURE', 'METALCRAFT'},
    artesaos = {'MASONRY', 'CARPENTRY', 'STONECRAFT', 'WOODCRAFT', 'WEAVING', 'CLOTHESMAKING'},
    trabalhadores = {'PLANT', 'BREWING', 'COOK', 'WOOD_CUTTING'},
}

-- treino dos especialistas (PRO-03): +niveis na melhor habilidade do grupo de cada cidadão do grupo
-- (soldados: a melhor habilidade de combate). Retorna quantos foram treinados
function treinar(grupo, niveis)
    local utils = require('utils')
    niveis = math.max(1, math.floor(niveis or 1))
    local lista = grupo == 'soldados' and HABILIDADES_COMBATE or HABILIDADES_GRUPO[grupo]
    if not lista then return 0 end
    local n = 0
    for _, u in ipairs(cidadaos_vivos()) do
        local alma = u.status and u.status.current_soul
        local c = censo_mod.classificar_unidade({profissao = df.profession[u.profession], militar = u.military.squad_id ~= -1,
            crianca = dfhack.units.isChild(u) or dfhack.units.isBaby(u),
            nobre = (dfhack.units.getNoblePositions(u) or nil) ~= nil})
        if alma and c == grupo then
            local melhor, nivel = nil, -1
            for _, nome_hab in ipairs(lista) do
                local s = df.job_skill[nome_hab]
                if s then
                    local v = dfhack.units.getNominalSkill(u, s, false) or 0
                    if v > nivel then melhor, nivel = s, v end
                end
            end
            if melhor then
                local achou = false
                for _, sk in ipairs(alma.skills) do
                    if sk.id == melhor then sk.rating = math.min(20, sk.rating + niveis) achou = true end
                end
                local ok = achou or pcall(utils.insert_sorted, alma.skills,
                                          {new = true, id = melhor, rating = math.min(20, niveis)}, 'id')
                if ok then n = n + 1 end
            end
        end
    end
    return n
end

-------------------------------------------------------------------------------
-- Guerra II (v0.12): batalha dentro do DF — invasores criados pelo mod (P-02 resolvida)
-- Receita testada no DF 53.10 / DFHack 53.10-r2: dfhack.units.create + active_invader/invader_origin/marauder +
-- agitated_wilderness_creature (sem essa flag eles andam mas não atacam) + destino de caminho até a fortaleza.
-------------------------------------------------------------------------------

local function raca_por_token(lista)
    for _, token in ipairs(lista or {}) do
        for i, c in ipairs(df.global.world.raws.creatures.all) do
            if c.creature_id == token then return i end
        end
    end
end

-- civilização do reino neste mundo (entidade TM_<REINO>), ou -1
local function civ_do_reino(reino)
    local code = 'TM_' .. tostring(reino):upper()
    for _, e in ipairs(df.global.world.entities.all) do
        if e.type == df.historical_entity_type.Civilization and e.entity_raw and e.entity_raw.code == code then
            return e.id
        end
    end
    return -1
end

local function adulto_vivo_no_mapa(u)
    return u and not dfhack.units.isDead(u) and dfhack.units.isAdult(u) and na_lista_ativa(u) and u.pos.x >= 0
end

-- cidadãos adultos vivos no mapa (ids): quem defende
function defensores_no_mapa()
    local l = {}
    for _, u in ipairs(dfhack.units.getCitizens(true)) do
        if adulto_vivo_no_mapa(u) then l[#l + 1] = u.id end
    end
    return l
end

-- quantos destes ids morreram
function contar_mortos(ids)
    local n = 0
    for _, id in ipairs(ids or {}) do
        local u = df.unit.find(id)
        if not u or dfhack.units.isDead(u) then n = n + 1 end
    end
    return n
end

-- quadrados de chão na borda do mapa de onde se chega a pé até a fortaleza (mesmo grupo de caminho de um cidadão)
local function bordas_de_entrada()
    local alvo
    for _, u in ipairs(dfhack.units.getCitizens(true)) do
        if adulto_vivo_no_mapa(u) then alvo = dfhack.maps.getWalkableGroup(u.pos) break end
    end
    local mx, my, mz = dfhack.maps.getTileSize()
    local res = {}
    local function testar(x, y)
        for z = mz - 1, 0, -1 do
            local tt = dfhack.maps.getTileType(x, y, z)
            if tt then
                local forma = df.tiletype_shape.attrs[df.tiletype.attrs[tt].shape].basic_shape
                if forma == df.tiletype_shape_basic.Floor or forma == df.tiletype_shape_basic.Ramp then
                    local p = xyz2pos(x, y, z)
                    local g = dfhack.maps.getWalkableGroup(p)
                    if g ~= 0 and (not alvo or g == alvo) then res[#res + 1] = p end
                    return
                elseif forma ~= df.tiletype_shape_basic.Open then
                    return
                end
            end
        end
    end
    for x = 1, mx - 2, 2 do testar(x, 1); testar(x, my - 2) end
    for y = 1, my - 2, 2 do testar(1, y); testar(mx - 2, y) end
    return res
end

local function partes_do_corpo(u, flag)
    local l = {}
    for i, bp in ipairs(u.body.body_plan.body_parts) do
        if bp.flags[flag] then l[#l + 1] = i end
    end
    return l
end

local PARTE_VESTE = {ARMOR = 'UPPERBODY', HELM = 'HEAD', PANTS = 'LOWERBODY', GLOVES = 'GRASP', SHOES = 'STANCE'}

local function criar_peca(u, p)
    local t = df.item_type[p.tipo]
    local sub = p.sub and dfhack.items.findSubtype(p.tipo .. ':' .. p.sub) or -1
    if p.sub and sub < 0 and p.reserva then sub = dfhack.items.findSubtype(p.tipo .. ':' .. p.reserva) or -1 end
    local mi = achar_material(p.mat) or dfhack.matinfo.find('INORGANIC:IRON')
    if not t or not mi or (p.sub and sub < 0) then return nil end
    local it = (dfhack.items.createItem(u, t, sub, mi.type, mi.index) or {})[1]
    if not it then return nil end
    if (p.pilha or 1) > 1 then it.stack_size = p.pilha end
    if (p.qualidade or 0) > 0 then pcall(function() it.quality = p.qualidade end) end
    return it
end

-- veste e arma a unidade com o kit ({tipo, sub, mat, modo})
local function equipar(u, kit)
    local maos = partes_do_corpo(u, 'GRASP')
    local mao = 1
    local aljava
    for _, p in ipairs(kit or {}) do
        local ok, it = pcall(criar_peca, u, p)
        if ok and it then
            if p.modo == 'arma' then
                dfhack.items.moveToInventory(it, u, df.inv_item_role_type.Weapon, maos[mao] or -1)
                mao = mao + 1
            elseif p.modo == 'municao' then
                if not aljava then
                    local couro = dfhack.matinfo.find('CREATURE:COW:LEATHER') or dfhack.matinfo.find('INORGANIC:IRON')
                    aljava = (dfhack.items.createItem(u, df.item_type.QUIVER, -1, couro.type, couro.index) or {})[1]
                    if aljava then
                        dfhack.items.moveToInventory(aljava, u, df.inv_item_role_type.Worn,
                                                     partes_do_corpo(u, 'UPPERBODY')[1] or -1)
                    end
                end
                if aljava then dfhack.items.moveToContainer(it, aljava) else dfhack.items.remove(it) end
            else
                local parte = partes_do_corpo(u, PARTE_VESTE[p.tipo] or 'UPPERBODY')[1] or -1
                dfhack.items.moveToInventory(it, u, df.inv_item_role_type.Worn, parte)
            end
        end
    end
end

-- cria UM invasor. s = {k, habilidade = {token, nivel}, kit, titulo (texto do DF)}. Retorna a unidade
local function criar_invasor(race, civ, pos, s)
    local castas = df.global.world.raws.creatures.all[race].caste
    local casta = (#castas > 1) and math.random(0, math.min(1, #castas - 1)) or 0
    local u = dfhack.units.create(race, casta)
    if not u then return nil end
    u.civ_id = civ
    u.flags1.active_invader = true
    u.flags1.invader_origin = true
    u.flags1.marauder = true
    u.flags4.agitated_wilderness_creature = true
    u.birth_year = df.global.cur_year - math.random(20, 40)
    if u.old_year ~= -1 then u.old_year = u.birth_year + 100 end
    u.flags2.calculated_nerves = false
    u.flags2.calculated_bodyparts = false
    u.flags3.body_part_relsize_computed = false
    u.flags3.size_modifier_computed = false
    u.flags3.weight_computed = false
    if s.titulo then u.custom_profession = s.titulo end
    df.global.world.units.active:insert('#', u)
    u.pos.x, u.pos.y, u.pos.z = pos.x, pos.y, pos.z
    dfhack.units.teleport(u, pos)
    local h = s.habilidade or {}
    local sk = h.token and df.job_skill[h.token]
    if sk and u.status.current_soul then
        local novo = df.unit_skill:new()
        novo.id = sk
        novo.rating = math.max(0, math.min(20, tonumber(h.nivel) or 0))
        require('utils').insert_sorted(u.status.current_soul.skills, novo, 'id')
    end
    equipar(u, s.kit)
    return u
end

-- cria os invasores de uma invasão (batalha_df.montar) num trecho da borda. Retorna {{k, uid}}
function criar_invasores(inv)
    local race = raca_por_token(inv.racas)
    if not race then return {} end
    local bordas = bordas_de_entrada()
    if #bordas == 0 then return {} end
    local civ = civ_do_reino(inv.reino)
    local centro = bordas[math.random(#bordas)]
    -- todos entram pelo mesmo lado (os quadrados de borda mais perto do sorteado)
    table.sort(bordas, function(a, b)
        return (math.abs(a.x - centro.x) + math.abs(a.y - centro.y)) < (math.abs(b.x - centro.x) + math.abs(b.y - centro.y))
    end)
    local res = {}
    for i, s in ipairs(inv.tropas or {}) do
        local pos = bordas[((i - 1) % math.min(#bordas, 8)) + 1]
        local ok, u = pcall(criar_invasor, race, civ, pos, s)
        if ok and u then res[#res + 1] = {k = s.k, uid = u.id}
        else dfhack.printerr('terra-media: falha ao criar invasor ' .. tostring(u)) end
    end
    return res
end

-- invasores fora de combate marcham até um cidadão (o DF assume o combate quando eles se encontram)
function guiar_invasores(uids)
    local alvos = defensores_no_mapa()
    if #alvos == 0 then return end
    for _, id in ipairs(uids or {}) do
        local u = df.unit.find(id)
        if u and not dfhack.units.isDead(u) and na_lista_ativa(u) and #u.activities == 0 then
            local c = df.unit.find(alvos[math.random(#alvos)])
            if c then dfhack.units.setPathGoal(u, xyz2pos(c.pos.x, c.pos.y, c.pos.z), df.unit_path_goal.SeekStation) end
        end
    end
end

-- situação dos invasores: {vivos = {uid...}, mortos = {uid...}}
function estado_invasores(uids)
    local vivos, mortos = {}, {}
    for _, id in ipairs(uids or {}) do
        local u = df.unit.find(id)
        if u and not dfhack.units.isDead(u) and na_lista_ativa(u) then vivos[#vivos + 1] = id
        else mortos[#mortos + 1] = id end
    end
    return {vivos = vivos, mortos = mortos}
end

-- os sobreviventes deixam o mapa (voltam para o exército). Retorna quantos saíram
function retirar_invasores(uids)
    local vivos = estado_invasores(uids).vivos
    return #tirar_unidades(vivos)
end

-- GUE-10 no DF: o inimigo destrói `n` oficinas/fornalhas construídas. Retorna quantas
function destruir_estruturas(n)
    local lista = {}
    for _, b in ipairs(df.global.world.buildings.all) do
        local tipo = b:getType()
        if (tipo == df.building_type.Workshop or tipo == df.building_type.Furnace) and construido(b) then
            lista[#lista + 1] = b
        end
    end
    local k = 0
    while k < (n or 0) and #lista > 0 do
        local b = table.remove(lista, math.random(#lista))
        if pcall(dfhack.buildings.deconstruct, b) then k = k + 1 end
    end
    return k
end
