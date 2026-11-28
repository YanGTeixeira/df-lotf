-- Verifica o layout das telas do mod nas grades das resoluções-alvo e nos dois idiomas (INT-02, INT-08)
--@ module = true
--[====[
terra-media/verificar-telas
===========================
Abre cada tela do mod (as da fortaleza só com um mapa carregado), refaz o layout nas grades de 1366x768,
1920x1080 e 2560x1080 (com e sem a escala da interface), em PT e EN, e lista texto cortado, widgets fora da tela
ou do lugar e botões sobrepostos. Uso: ``terra-media/verificar-telas [tela]``.
]====]

local layout = reqscript('internal/terra-media/layout')
local idioma = reqscript('internal/terra-media/idioma')

TELAS_TITULO = {'terra-media/sala', 'terra-media/nova-partida', 'terra-media/placar', 'terra-media/traducao-df',
                'terra-media/conexao'}
TELAS_FORTALEZA = {'terra-media/painel', 'terra-media/mapa', 'terra-media/diplomacia', 'terra-media/exercito',
                   {'terra-media/tratados', 'mordor'}, 'terra-media/povo', 'terra-media/tecnologias',
                   'terra-media/tesouros'}

-- estados extras de algumas telas: {nome, função(tela)} — a tela já está aberta
VARIANTES = {
    ['terra-media/placar'] = function()
        local out = {}
        for _, a in ipairs(reqscript('terra-media/placar').ABAS) do
            out[#out + 1] = {'aba ' .. a.id, function(tela)
                local j = tela.subviews[1]
                j.aba = a.id
                j:atualizar()
            end}
        end
        return out
    end,
    ['terra-media/exercito'] = function()
        local out = {}
        for _, o in ipairs(reqscript('internal/terra-media/guerra').OBJETIVOS) do
            out[#out + 1] = {'objetivo ' .. o, function(tela)
                local j = tela.subviews[1]
                local antes = j:modo_alvo()
                j.objetivo = o
                if antes ~= j:modo_alvo() then j.alvo = j:inimigos()[1] j.destino = j:regioes_alvo()[1] end
                j:atualizar()
            end}
        end
        return out
    end,
}

-- telas que só abrem de dentro de outra: {nome, função que mostra a tela}
EXTRAS_FORTALEZA = {
    {'terra-media/exercito:relatorios', function() reqscript('terra-media/exercito').TelaRelatorios{}:show() end},
    {'terra-media/diplomacia:caravana', function()
        reqscript('terra-media/diplomacia').TelaCarga{destino = 'mordor', modo = 'caravana'}:show() end},
    {'terra-media/diplomacia:troca', function()
        reqscript('terra-media/diplomacia').TelaCarga{destino = 'mordor', modo = 'troca'}:show() end},
}

function telas()
    local out = {}
    for _, s in ipairs(TELAS_TITULO) do out[#out + 1] = s end
    if dfhack.isMapLoaded() then
        for _, s in ipairs(TELAS_FORTALEZA) do out[#out + 1] = s end
        for _, s in ipairs(EXTRAS_FORTALEZA) do out[#out + 1] = s end
    end
    return out
end

-- {tela=, idioma=, grade=, problemas={...}} para cada combinação com problema; e quantas foram conferidas
function verificar_todas(filtro)
    local antes = idioma.atual()
    local achados, conferidas = {}, 0
    local ok_geral, erro = pcall(function()
        for _, id in ipairs(idioma.IDIOMAS) do
            idioma.definir(id, true)
            for _, s in ipairs(telas()) do
                local abrir
                if type(s) == 'table' and type(s[2]) == 'function' then
                    s, abrir = s[1], s[2]
                else
                    local arg
                    if type(s) == 'table' then s, arg = s[1], s[2] end
                    local nome = s
                    abrir = function() dfhack.run_script(nome, arg) end
                end
                if not filtro or s:find(filtro, 1, true) then
                    local tela, e = layout.capturar(abrir)
                    local function anotar(grade, p)
                        if #p > 0 then achados[#achados + 1] = {tela = s, idioma = id, grade = grade, problemas = p} end
                    end
                    if tela then
                        for _, g in ipairs(layout.GRADES) do
                            conferidas = conferidas + 1
                            anotar(g.id, layout.verificar(tela, g.w, g.h))
                        end
                        -- estados: cada item das listas e as variantes da tela, na grade mínima
                        local m = layout.MINIMA
                        anotar('listas', layout.verificar_listas(tela, m.w, m.h))
                        local variantes = VARIANTES[s] and VARIANTES[s]() or {}
                        for _, var in ipairs(variantes) do
                            conferidas = conferidas + 1
                            local ok, erro = pcall(var[2], tela)
                            if ok then
                                anotar(var[1], layout.verificar(tela, m.w, m.h))
                                anotar(var[1] .. ' listas', layout.verificar_listas(tela, m.w, m.h))
                            else
                                anotar(var[1], {{tipo = 'erro', caminho = '', detalhe = tostring(erro)}})
                            end
                        end
                        tela:dismiss()
                    elseif e and tostring(e):find('attempt to', 1, true) then
                        achados[#achados + 1] = {tela = s, idioma = id, grade = '-',
                            problemas = {{tipo = 'erro', caminho = '', detalhe = tostring(e)}}}
                    end
                    -- dismiss só tira a tela no próximo quadro: dispensa as do mod ainda vivas na pilha
                    local v = dfhack.gui.getCurViewscreen(true)
                    while v do
                        local f = dfhack.gui.getFocusStrings(v)[1] or ''
                        if not f:find('^dfhack/lua') then break end
                        if not dfhack.screen.isDismissed(v) then dfhack.screen.dismiss(v) end
                        v = v.parent
                    end
                end
            end
            -- overlays (barra de atalhos, botão do título, indicador da sala)
            local overlays = {{'terra-media/sala', {'titulo', 'indicador', 'embarque'}}}
            if dfhack.isMapLoaded() then overlays[#overlays + 1] = {'terra-media/painel', {'botao'}} end
            for _, o in ipairs(overlays) do
                if not filtro or o[1]:find(filtro, 1, true) then
                    local ok, mod = pcall(reqscript, o[1])
                    for _, nome in ipairs(o[2]) do
                        local cls = ok and mod.OVERLAY_WIDGETS and mod.OVERLAY_WIDGETS[nome]
                        if cls then
                            conferidas = conferidas + 1
                            local ok2, w = pcall(cls, {name = 'teste.' .. nome})
                            local p = ok2 and layout.verificar_widget(w)
                                or {{tipo = 'erro', caminho = '', detalhe = tostring(w)}}
                            if #p > 0 then
                                achados[#achados + 1] = {tela = o[1] .. ':' .. nome, idioma = id, grade = 'overlay',
                                                         problemas = p}
                            end
                        end
                    end
                end
            end
        end
    end)
    idioma.definir(antes, true)
    if not ok_geral then error(erro) end
    -- a tela volta ao tamanho real da janela
    return achados, conferidas
end

if dfhack_flags and dfhack_flags.module then return end

local achados, n = verificar_todas(({...})[1])
for _, a in ipairs(achados) do
    print(('%s [%s] %s:'):format(a.tela, a.idioma, a.grade))
    print('  ' .. layout.resumo(a.problemas):gsub('\n', '\n  '))
end
print(('%d combinações conferidas, %d com problema'):format(n, #achados))
