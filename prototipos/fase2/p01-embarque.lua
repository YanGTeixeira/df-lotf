-- P-01 (protótipo descartável): embarque sem o jogador tocar nas telas do DF.
-- Sequência validada em 2026-11-27 (DF 53.10, janela 256x67 células), passo a passo pelo dfhack-run.
-- O teclado simulado é IGNORADO nas telas novas do DF; o que funciona é posicionar o mouse lógico do DF
-- (gps.mouse_x/y em células + precise_mouse_x/y em pixels) e simular '_MOUSE_L'.
--
-- Uso (no console do DFHack, uma etapa por vez, esperando a tela mudar):
--   lua -f p01-embarque.lua           -- executa a próxima etapa conforme a tela atual

local gui = require('gui')

local function clicar(x, y)
    local g = df.global.gps
    g.mouse_x, g.mouse_y = x, y
    g.precise_mouse_x, g.precise_mouse_y = x * 10 + 5, y * 16 + 8   -- ~10x16 px por célula nesta janela
    gui.simulateInput(dfhack.gui.getDFViewscreen(true), '_MOUSE_L')
end

-- quadrado de região livre (sem site) — o mod usará embarque.lua (afinidade do reino) para escolher
local function quadrado_livre()
    local w = df.global.world.world_data
    local ocupado = {}
    for _, s in ipairs(w.sites) do ocupado[s.pos.x .. ',' .. s.pos.y] = true end
    for x = 1, w.world_width - 2 do
        for y = 1, w.world_height - 2 do
            if not ocupado[x .. ',' .. y] then return x, y end
        end
    end
end

local v = dfhack.gui.getDFViewscreen(true)
local dimx, dimy = df.global.gps.dimx, df.global.gps.dimy
local cx = dimx // 2

if df.viewscreen_titlest:is_instance(v) then
    if v.mode == 0 then
        -- menu principal: 2ª linha = "Iniciar jogo em mundo existente" (linhas a cada 3 células desde y≈34)
        clicar(cx - 1, 37)
    elseif v.mode == 1 then
        -- lista de mundos sem fortaleza (v.region_choice); 1ª linha em y≈34
        clicar(cx - 2, 34)
    end
elseif df.viewscreen_choose_game_typest:is_instance(v) then
    clicar(cx - 1, 23)                    -- "Fortaleza" (v.gametypes[0] == DWARF_MAIN)
elseif df.viewscreen_choose_start_sitest:is_instance(v) then
    if not v.choosing_embark then
        local x, y = quadrado_livre()
        local l = v.location
        l.region_pos.x, l.region_pos.y = x, y
        v.region_cent_x, v.region_cent_y = x, y
        v.zoomed_in = true
        v.zoom_cent_x, v.zoom_cent_y = x * 16 + 8, y * 16 + 8
        clicar(dimx - 46, dimy - 3)       -- botão "Embarcar" (canto inferior direito)
    else
        -- 1º clique: posiciona o retângulo sob o mouse (centro do mapa ampliado);
        -- depois disso aparecem os avisos com "Confirmar" no canto superior esquerdo
        -- (o DF guarda embark_pos_min/max em coordenadas ABSOLUTAS: 16*região + local)
        clicar(7, 6)
    end
elseif df.viewscreen_setupdwarfgamest:is_instance(v) then
    clicar(12, 17)                        -- "Jogar agora!" ("Preparar com cuidado" = perfil do reino, v0.9)
else
    print('tela não tratada: ' .. tostring(v._type))
end
