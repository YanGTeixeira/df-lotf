-- Experimento: preencher o "preset pintado" (worldgen_parms.ps) direto na memória.
-- uso: f0-pintar   (na tela "Criar novo mundo", com tamanho de bolso 17x17)
--      f0-pintar ler  (depois de gerar: imprime a elevação do mundo gerado)
local args = {...}
local function u64_em(endereco) return df.reinterpret_cast('uint64_t', endereco) end
local function endereco(ref) local _, a = df.sizeof(ref) return a end

-- aloca um campo [x][y] de int16 e devolve o endereço do array de ponteiros
local function campo(w, h, fn)
    local cols = df.new('uint64_t', w)
    for x = 0, w - 1 do
        local col = df.new('int16_t', h)
        for y = 0, h - 1 do col:_displace(y).value = fn(x, y) end
        cols:_displace(x).value = endereco(col)
    end
    return endereco(cols)
end

if args[1] == 'ler' then
    local wd = df.global.world.world_data
    for y = 0, wd.world_height - 1 do
        local linha = {}
        for x = 0, wd.world_width - 1 do
            linha[#linha + 1] = ('%3d'):format(wd.region_map[x]:_displace(y).elevation)
        end
        print(table.concat(linha, ' '))
    end
    return
end

local function preparar(parms)
    local W, H = parms.dim_x, parms.dim_y
    local ps = df.worldgen_parms_ps:new()
    ps.width, ps.height = W, H
    -- elevação: esquerda montanha (300), direita mar (20); faixa do topo (y<3) planície 150 para ver orientação
    u64_em(endereco(ps.data:_field(0))).value = campo(W, H, function(x, y)
        if y < 3 then return 150 end
        return x < W // 2 and 300 or 20
    end)
    u64_em(endereco(parms:_field('ps'))).value = endereco(ps)
    return W, H
end

local s = dfhack.gui.getViewscreenByType(df.viewscreen_new_regionst, 0) or qerror('abra Criar novo mundo')
local W, H = preparar(df.global.world.worldgen.worldgen_parms)
for i, p in ipairs(s.worldgen_presets) do preparar(p) end
print('ps preenchido', W, H, df.global.world.worldgen.worldgen_parms.ps)
