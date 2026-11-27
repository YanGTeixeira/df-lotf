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

-- pacote completo de dados brutos para o censo
function coletar()
    return {
        data = data_atual(),
        tick = tick_absoluto(),
        fortaleza = info_fortaleza(),
        unidades = coletar_unidades(),
        itens = coletar_itens(),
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
function criar_pasta(caminho) return dfhack.filesystem.mkdir_recursive(caminho) end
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

-- tipos de item que podem ir numa caravana (sem comida/bebida em recipientes, por enquanto)
TIPOS_COMERCIO = {
    BAR = true, BLOCKS = true, WOOD = true, BOULDER = true, ROUGH = true, SMALLGEM = true,
    CLOTH = true, THREAD = true, SKIN_TANNED = true,
    WEAPON = true, ARMOR = true, HELM = true, SHOES = true, GLOVES = true, PANTS = true, SHIELD = true,
    AMMO = true, TOOL = true, FIGURINE = true, AMULET = true, RING = true, CROWN = true, BRACELET = true,
    EARRING = true, SCEPTER = true, GOBLET = true, INSTRUMENT = true, TOY = true, TOTEM = true,
    BARREL = true, BIN = true, BUCKET = true, BOX = true, BAG = true, FLASK = true, CAGE = true,
}

local function item_comerciavel(it)
    local f = it.flags
    if f.artifact or f.in_job or f.owned or f.in_inventory or f.forbid or f.dump or f.melt then return false end
    if not item_disponivel(it) then return false end
    if not TIPOS_COMERCIO[df.item_type[it:getType()]] then return false end
    if #dfhack.items.getContainedItems(it) > 0 then return false end   -- recipiente com coisas dentro
    return true
end

-- identificação do item igual em todos os computadores (tokens, não índices)
local function serializar(it)
    local t = it:getType()
    local tipo = df.item_type[t]
    local def = dfhack.items.getSubtypeDef(t, it:getSubtype())
    local mi = dfhack.matinfo.decode(it)
    local material = mi and mi:getToken() or '?'
    local subtipo = def and def.id or nil
    return {
        chave = tipo .. ':' .. (subtipo or '') .. ':' .. material,
        tipo = tipo, subtipo = subtipo, material = material,
        pilha = it:getStackSize(), qualidade = it:getQuality(),
        valor = dfhack.items.getValue(it),
    }
end

local function descricao(it)
    return dfhack.items.getReadableDescription(it)   -- já na fonte do DF
end

-- grupos de mercadorias disponíveis: {{chave, nome (fonte do DF), quantidade, valor}} (mais valiosos primeiro)
function listar_mercadorias()
    local grupos, lista = {}, {}
    for _, it in ipairs(df.global.world.items.other.IN_PLAY) do
        if item_comerciavel(it) then
            local s = serializar(it)
            local g = grupos[s.chave]
            if not g then
                g = {chave = s.chave, nome = descricao(it), quantidade = 0, valor = 0}
                grupos[s.chave] = g
                lista[#lista + 1] = g
            end
            g.quantidade = g.quantidade + 1
            g.valor = g.valor + s.valor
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

-- cria na fortaleza os itens de uma caravana; retorna quantos foram criados
function criar_itens(itens)
    local u = dfhack.units.getCitizens(true)[1]
    if not u then return 0 end
    local pos = local_descarga()
    local n = 0
    for _, s in ipairs(itens) do
        local ok = pcall(function()
            local t = df.item_type[s.tipo]
            local sub = s.subtipo and dfhack.items.findSubtype(s.tipo .. ':' .. s.subtipo) or -1
            local mi = dfhack.matinfo.find(s.material)
            if not t or not mi then return end
            for _, novo in ipairs(dfhack.items.createItem(u, t, sub, mi.type, mi.index) or {}) do
                if s.pilha and s.pilha > 1 then novo.stack_size = s.pilha end
                if s.qualidade and s.qualidade > 0 then pcall(function() novo.quality = s.qualidade end) end
                if pos then dfhack.items.moveToGround(novo, pos) end
                n = n + 1
            end
        end)
        if not ok then dfhack.printerr('terra-media: falha ao criar item ' .. tostring(s.chave)) end
    end
    return n
end
